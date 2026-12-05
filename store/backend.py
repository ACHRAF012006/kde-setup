"""Setup Store back end: no Qt here, so it also works as a CLI.

Every branch of the store repository (except main) is one item. The part
before the first "/" is its category: app/, ks/, fx/, theme/, wall/, ...
Each branch holds a store.json, an install.sh and optionally an uninstall.sh.
"""
from __future__ import annotations

import json
import os
import shutil
import subprocess
import time
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from typing import Callable

DEFAULT_REPO = "ACHRAF012006/kde-setup"

CATEGORIES = {
    "app": ("Apps", "applications-all"),
    "ks": ("KWin Scripts", "preferences-system-windows-actions"),
    "fx": ("Effects", "preferences-desktop-effects"),
    "theme": ("Themes", "preferences-desktop-theme-global"),
    "widget": ("Widgets", "plasma"),
    "wall": ("Wallpapers", "preferences-desktop-wallpaper"),
    "setup": ("Setups", "preferences-desktop"),
}
OTHER = ("Other", "package-x-generic")

CONFIG_FILE = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config")) / "setup-store.json"
DATA_DIR = Path(os.environ.get("XDG_DATA_HOME", Path.home() / ".local/share")) / "setup-store"
CACHE_DIR = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "setup-store"
STATE_FILE = DATA_DIR / "installed.json"

Log = Callable[[str], None]


class StoreError(Exception):
    pass


def repo_slug() -> str:
    env = os.environ.get("SETUP_STORE_REPO")
    if env:
        return env
    try:
        return json.loads(CONFIG_FILE.read_text())["repo"]
    except (OSError, ValueError, KeyError):
        return DEFAULT_REPO


def repo_url(slug: str | None = None) -> str:
    return f"https://github.com/{slug or repo_slug()}.git"


def raw_url(sha: str, path: str, slug: str | None = None) -> str:
    return f"https://raw.githubusercontent.com/{slug or repo_slug()}/{sha}/{path}"


def category_of(branch: str) -> tuple[str, str, str]:
    """-> (key, label, icon)"""
    key = branch.split("/", 1)[0] if "/" in branch else ""
    label, icon = CATEGORIES.get(key, OTHER)
    return (key if key in CATEGORIES else "other"), label, icon


# ------------------------------------------------------------------ state
def load_state() -> dict:
    try:
        return json.loads(STATE_FILE.read_text())
    except (OSError, ValueError):
        return {}


def save_state(state: dict) -> None:
    DATA_DIR.mkdir(parents=True, exist_ok=True)
    tmp = STATE_FILE.with_suffix(".tmp")
    tmp.write_text(json.dumps(state, indent=2))
    tmp.replace(STATE_FILE)


# ------------------------------------------------------------------ remote
def remote_branches() -> dict[str, str]:
    """branch -> commit sha, using git ls-remote (no API, no rate limit)."""
    try:
        out = subprocess.run(
            ["git", "ls-remote", "--heads", repo_url()],
            capture_output=True, text=True, timeout=30, check=True,
            env={**os.environ, "GIT_TERMINAL_PROMPT": "0"},
        ).stdout
    except subprocess.CalledProcessError as e:
        raise StoreError(f"Could not reach {repo_url()}: {e.stderr.strip()}") from e
    except subprocess.TimeoutExpired as e:
        raise StoreError(f"Timed out reaching {repo_url()}") from e
    branches = {}
    for line in out.splitlines():
        sha, ref = line.split("\t", 1)
        name = ref.removeprefix("refs/heads/")
        if name != "main" and "/" in name:
            branches[name] = sha
    return branches


def fetch_text(url: str, timeout: int = 20) -> str:
    req = urllib.request.Request(url, headers={"User-Agent": "setup-store"})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.read().decode("utf-8", "replace")


def manifest(branch: str, sha: str) -> dict:
    cache = CACHE_DIR / "manifests" / f"{sha}.json"
    try:
        return json.loads(cache.read_text())
    except (OSError, ValueError):
        pass
    try:
        data = json.loads(fetch_text(raw_url(sha, "store.json")))
    except Exception:  # unreachable or broken manifest: still list the branch, retry next time
        return {}
    cache.parent.mkdir(parents=True, exist_ok=True)
    cache.write_text(json.dumps(data))
    return data


def catalog() -> list[dict]:
    """All items in the store, merged with local install state."""
    branches = remote_branches()
    state = load_state()
    with ThreadPoolExecutor(max_workers=8) as pool:
        manifests = dict(zip(branches, pool.map(lambda b: manifest(b, branches[b]), branches)))

    items = []
    for branch, sha in sorted(branches.items()):
        m = manifests[branch]
        key, label, cat_icon = category_of(branch)
        icon = m.get("icon") or cat_icon
        if "." in icon:  # a file shipped in the branch
            icon = raw_url(sha, icon)
        screenshot = m.get("screenshot", "")
        inst = state.get(branch)
        items.append({
            "branch": branch,
            "sha": sha,
            "name": m.get("name") or branch.split("/", 1)[1].replace("-", " ").title(),
            "description": m.get("description", ""),
            "icon": icon,
            "screenshot": raw_url(sha, screenshot) if screenshot else "",
            "version": str(m.get("version", "")),
            "author": m.get("author", ""),
            "license": m.get("license", ""),
            "homepage": m.get("homepage", ""),
            "requires": list(m.get("requires", [])),
            "pacman": list(m.get("packages", {}).get("pacman", [])),
            "aur": list(m.get("packages", {}).get("aur", [])),
            "category": key,
            "categoryLabel": label,
            "installed": inst is not None,
            "updateAvailable": inst is not None and inst.get("sha") != sha,
        })
    # items installed locally whose branch was deleted from the repo
    for branch, inst in state.items():
        if branch not in branches:
            key, label, cat_icon = category_of(branch)
            items.append({
                "branch": branch, "sha": inst.get("sha", ""), "name": inst.get("name", branch),
                "description": "This item was removed from the store.", "icon": cat_icon,
                "screenshot": "", "version": inst.get("version", ""), "author": "", "license": "",
                "homepage": "", "requires": [], "pacman": [], "aur": [], "category": key,
                "categoryLabel": label, "installed": True, "updateAvailable": False,
            })
    return items


# ------------------------------------------------------------------ install
def _run(cmd: list[str], log: Log, cwd: Path | None = None, env: dict | None = None) -> None:
    log("$ " + " ".join(cmd))
    proc = subprocess.Popen(cmd, cwd=cwd, env=env, stdout=subprocess.PIPE,
                            stderr=subprocess.STDOUT, text=True, bufsize=1)
    assert proc.stdout
    for line in proc.stdout:
        log(line.rstrip("\n"))
    if proc.wait() != 0:
        raise StoreError(f"Command failed ({proc.returncode}): {' '.join(cmd)}")


def _missing(pkgs: list[str]) -> list[str]:
    return [p for p in pkgs if subprocess.run(["pacman", "-Q", p], capture_output=True).returncode != 0]


def install_packages(pacman: list[str], aur: list[str], log: Log, gui: bool) -> None:
    if not shutil.which("pacman"):
        if pacman or aur:
            log(f"!! Not an Arch-based system. Install these yourself: {' '.join(pacman + aur)}")
        return
    root = ["pkexec"] if gui else ["sudo"]
    need = _missing(pacman)
    if need:
        _run(root + ["pacman", "-S", "--needed", "--noconfirm", *need], log)
    need = _missing(aur)
    if need:
        helper = shutil.which("paru") or shutil.which("yay")
        if not helper:
            raise StoreError(f"Needs AUR packages ({' '.join(need)}) but no AUR helper (paru or yay) is installed.")
        cmd = [helper, "-S", "--needed", "--noconfirm"]
        if gui:
            cmd += ["--sudo", shutil.which("pkexec") or "pkexec"]
        cmd += ["--skipreview"] if helper.endswith("paru") else ["--answerdiff", "None", "--answerclean", "None"]
        _run(cmd + need, log)


def item_dir(branch: str) -> Path:
    return CACHE_DIR / "items" / branch.replace("/", "__")


def fetch_branch(branch: str, log: Log) -> Path:
    dest = item_dir(branch)
    if dest.exists():
        shutil.rmtree(dest)
    dest.parent.mkdir(parents=True, exist_ok=True)
    _run(["git", "clone", "--quiet", "--depth", "1", "--branch", branch, repo_url(), str(dest)], log)
    return dest


def install(branch: str, log: Log, gui: bool = False, _seen: set | None = None) -> None:
    """Install (or update) an item and, first, everything it requires."""
    seen = _seen if _seen is not None else set()
    if branch in seen:
        return
    seen.add(branch)

    src = fetch_branch(branch, log)
    m = json.loads((src / "store.json").read_text()) if (src / "store.json").exists() else {}
    state = load_state()

    for dep in m.get("requires", []):
        if dep not in state:
            log(f"── {branch} needs {dep}")
            install(dep, log, gui, seen)

    pkgs = m.get("packages", {})
    install_packages(list(pkgs.get("pacman", [])), list(pkgs.get("aur", [])), log, gui)

    script = src / "install.sh"
    if not script.exists():
        raise StoreError(f"{branch} has no install.sh")
    log(f"── Installing {m.get('name', branch)}")
    _run(["bash", str(script)], log, cwd=src, env={**os.environ, "STORE_ITEM_DIR": str(src)})

    sha = subprocess.run(["git", "-C", str(src), "rev-parse", "HEAD"],
                         capture_output=True, text=True).stdout.strip()
    state = load_state()
    state[branch] = {"sha": sha, "name": m.get("name", branch), "version": str(m.get("version", "")),
                     "installed": int(time.time())}
    save_state(state)
    log(f"✓ {m.get('name', branch)} installed")


def uninstall(branch: str, log: Log) -> None:
    state = load_state()
    if branch not in state:
        raise StoreError(f"{branch} is not installed")
    src = item_dir(branch)
    if not (src / ".git").exists():
        try:
            src = fetch_branch(branch, log)
        except StoreError:
            log("!! The item is gone from the store; removing it from the installed list only.")
            src = None
    if src and (src / "uninstall.sh").exists():
        log(f"── Uninstalling {state[branch].get('name', branch)}")
        _run(["bash", str(src / "uninstall.sh")], log, cwd=src, env={**os.environ, "STORE_ITEM_DIR": str(src)})
    else:
        log("This item has no uninstall script: its files stay, the store just forgets it.")
    state.pop(branch, None)
    save_state(state)
    if src and src.exists():
        shutil.rmtree(src, ignore_errors=True)
    log("✓ Uninstalled")


def install_script(branch: str, sha: str) -> str:
    try:
        return fetch_text(raw_url(sha, "install.sh"))
    except Exception as e:
        return f"# Could not load install.sh: {e}"

"""Setup Store back end: no Qt here, so it also works as a CLI.

Items live in the repository as folders:  items/<category>/<name>/
  store.json   name, description, icon, version, author, license, requires, packages
  install.sh   run as the user from the item folder
  uninstall.sh optional

Items come from `main` and from community branches `user/<github-login>`.
Item ids: "ks/winsnap" for main, "@login/ks/thing" for a community branch.
"""
from __future__ import annotations

import hashlib
import json
import os
import re
import shutil
import subprocess
import tarfile
import tempfile
import threading
import time
from configparser import ConfigParser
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

HOME = Path.home()
CONFIG_FILE = Path(os.environ.get("XDG_CONFIG_HOME") or HOME / ".config") / "setup-store.json"
DATA_DIR = Path(os.environ.get("XDG_DATA_HOME") or HOME / ".local/share") / "setup-store"
CACHE_DIR = Path(os.environ.get("XDG_CACHE_HOME") or HOME / ".cache") / "setup-store"
STATE_FILE = DATA_DIR / "installed.json"
CUSTOM_DIR = DATA_DIR / "custom"        # each item's Appearance choices: <item>.json
LOCAL_REPO = os.environ.get("SETUP_STORE_LOCAL_REPO", "")
if LOCAL_REPO:
    LOCAL_REPO = str(Path(LOCAL_REPO).expanduser().resolve())
    catalog_key = hashlib.sha256(LOCAL_REPO.encode()).hexdigest()[:16]
    MIRROR = CACHE_DIR / f"local-{catalog_key}.git"
else:
    MIRROR = CACHE_DIR / "mirror.git"
WORK = DATA_DIR / "work"               # normal clone, for publishing

Log = Callable[[str], None]


class StoreError(Exception):
    pass


# ------------------------------------------------------------------ helpers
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


def category_of(cat: str) -> tuple[str, str]:
    return CATEGORIES.get(cat, OTHER)


def _git(*args: str, cwd: Path | None = None, check: bool = True, log: Log | None = None,
         timeout: float | None = None) -> str:
    env = {**os.environ, "GIT_TERMINAL_PROMPT": "0"}
    if log:
        log("$ git " + " ".join(args))
    p = subprocess.run(["git", *args], cwd=cwd, capture_output=True, text=True, env=env, timeout=timeout)
    if log and (p.stdout.strip() or p.stderr.strip()):
        for line in (p.stdout + p.stderr).strip().splitlines():
            log(line)
    if check and p.returncode != 0:
        raise StoreError(f"git {args[0]} failed: {p.stderr.strip() or p.stdout.strip()}")
    return p.stdout


def _run(cmd: list[str], log: Log, cwd: Path | None = None, env: dict | None = None) -> None:
    log("$ " + " ".join(cmd))
    proc = subprocess.Popen(cmd, cwd=cwd, env=env, stdout=subprocess.PIPE,
                            stderr=subprocess.STDOUT, text=True, bufsize=1)
    assert proc.stdout
    for line in proc.stdout:
        log(line.rstrip("\n"))
    if proc.wait() != 0:
        raise StoreError(f"Command failed ({proc.returncode}): {' '.join(cmd)}")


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


# ------------------------------------------------------------------ the app itself
APP_DIR = Path(__file__).resolve().parent.parent   # the git clone get.sh made


def _app_git(*args: str, check: bool = True) -> str:
    return _git(*args, cwd=APP_DIR, check=check)


def app_version() -> str:
    return _app_git("rev-parse", "--short", "HEAD", check=False).strip()


def app_update_status() -> dict:
    """Fetch the newest app from the store's main branch. -> {available, current, latest, message}"""
    if not (APP_DIR / ".git").exists():
        return {"available": False, "current": "", "latest": "",
                "message": "This copy of Setup Store wasn't installed with git, so it can't update itself."}
    _app_git("fetch", "--quiet", "--depth", "1", repo_url(), "main")
    current = _app_git("rev-parse", "HEAD").strip()
    latest = _app_git("rev-parse", "FETCH_HEAD").strip()
    subject = _app_git("log", "-1", "--format=%s", "FETCH_HEAD", check=False).strip()
    available = current != latest
    return {"available": available, "current": current[:7], "latest": latest[:7],
            "message": f"New version {latest[:7]}: {subject}" if available else "Setup Store is up to date."}


def self_update(log: Log) -> bool:
    """Update the app to the newest main. -> True if something changed (restart needed)."""
    status = app_update_status()
    if not status["available"]:
        log(status["message"])
        return False
    if _app_git("status", "--porcelain", "--untracked-files=no").strip():
        raise StoreError(f"{APP_DIR} has local changes, so it won't be updated. Commit or discard them first.")
    log(f"── Updating Setup Store {status['current']} → {status['latest']}")
    _app_git("merge", "--quiet", "--ff-only", "FETCH_HEAD", check=False)
    if _app_git("rev-parse", "HEAD").strip()[:7] != status["latest"]:
        # get.sh makes a shallow clone, where git can't always prove a fast-forward:
        # move straight to the new commit (the tree is clean, so nothing is lost).
        # A full clone (someone's working copy) is never reset.
        if _app_git("rev-parse", "--is-shallow-repository").strip() != "true":
            raise StoreError(f"{APP_DIR} can't be fast-forwarded to main. Update it with git yourself.")
        _app_git("reset", "--quiet", "--hard", "FETCH_HEAD")
    log(f"✓ Setup Store updated to {status['latest']}")
    return True


# ------------------------------------------------------------------ catalog
_mirror_lock = threading.Lock()   # the app refreshes the list while a job may be installing


def sync_mirror() -> None:
    """Bring the local bare mirror up to date with main and user/* branches."""
    with _mirror_lock:
        _sync_mirror()


def _sync_mirror() -> None:
    if not (MIRROR / "HEAD").exists():
        MIRROR.parent.mkdir(parents=True, exist_ok=True)
        shutil.rmtree(MIRROR, ignore_errors=True)
        _git("init", "--quiet", "--bare", str(MIRROR))
    _git("--git-dir", str(MIRROR), "fetch", "--quiet", "--prune", "--depth", "1", LOCAL_REPO or repo_url(),
         "+refs/heads/main:refs/heads/main", "+refs/heads/user/*:refs/heads/user/*", timeout=6)


def _refs() -> list[tuple[str, str]]:
    """[(ref, source)]: source is "" for main, the login for user/<login>."""
    out = _git("--git-dir", str(MIRROR), "for-each-ref", "--format=%(refname:short)", "refs/heads")
    refs = []
    for ref in out.split():
        if ref == "main":
            refs.append((ref, ""))
        elif ref.startswith("user/"):
            refs.append((ref, ref.split("/", 1)[1]))
    return refs


def _item_id(source: str, path: str) -> str:
    return f"@{source}/{path}" if source else path


def _parse_id(item_id: str) -> tuple[str, str]:
    """-> (ref, item path)"""
    if item_id.startswith("@"):
        login, path = item_id[1:].split("/", 1)
        return f"user/{login}", path
    return "main", item_id


def _extract_asset(ref: str, path: str, tree: str) -> str | None:
    asset_id = hashlib.sha256(path.encode()).hexdigest()[:16]
    dest = CACHE_DIR / "assets" / tree / f"{asset_id}-{Path(path).name}"
    if not dest.exists():
        result = subprocess.run(["git", "--git-dir", str(MIRROR), "show", f"{ref}:{path}"], capture_output=True)
        if result.returncode:
            return None
        dest.parent.mkdir(parents=True, exist_ok=True)
        with tempfile.NamedTemporaryFile(dir=dest.parent, delete=False) as output:
            output.write(result.stdout)
        Path(output.name).replace(dest)
    return dest.as_uri()


def _preview_images(ref: str, path: str, tree: str, manifest: dict) -> list[dict]:
    previews = manifest.get("previews")
    previews = previews[:6] if isinstance(previews, list) else []
    if manifest.get("screenshot"):
        previews = [*previews, {"path": manifest["screenshot"], "label": "Screenshot"}]
    images = []
    seen = set()
    for entry in previews:
        if not isinstance(entry, dict) or not isinstance(entry.get("path"), str):
            continue
        asset = Path(entry["path"])
        if (asset.is_absolute() or ".." in asset.parts or asset in seen
                or asset.suffix.lower() not in {".jpg", ".jpeg", ".png", ".webp"}):
            continue
        url = _extract_asset(ref, f"items/{path}/{asset.as_posix()}", tree)
        if url:
            images.append({"url": url, "label": str(entry.get("label", "Preview"))[:80]})
            seen.add(asset)
    return images


def _layout_previews(manifest: dict) -> list[dict]:
    entries = manifest.get("layoutPreviews")
    if not isinstance(entries, list):
        return []
    result = []
    for entry in entries[:8]:
        if not isinstance(entry, dict) or not isinstance(entry.get("screens"), list):
            continue
        screens = []
        for screen in entry["screens"][:4]:
            if not isinstance(screen, dict) or screen.get("edge") not in ("top", "bottom"):
                continue
            widgets = screen.get("widgets")
            height = screen.get("height")
            screens.append({"label": str(screen.get("label", ""))[:50], "edge": screen["edge"],
                            "floating": screen.get("floating") is True,
                            "height": min(96, max(16, height)) if type(height) is int else 38,
                            "widgets": [str(widget)[:32] for widget in widgets[:8]] if isinstance(widgets, list) else []})
        if screens:
            result.append({"label": str(entry.get("label", "Layout"))[:60],
                           "value": str(entry.get("value", ""))[:60],
                           "description": str(entry.get("description", ""))[:240],
                           "screens": screens})
    return result


def catalog() -> list[dict]:
    offline = False
    try:
        sync_mirror()
    except (StoreError, subprocess.TimeoutExpired):
        offline = True
    state = load_state()
    items, seen = [], set()
    for ref, source in _refs():
        listing = _git("--git-dir", str(MIRROR), "ls-tree", "-r", "--name-only", ref, "items/", check=False)
        for f in listing.splitlines():
            parts = f.split("/")
            if len(parts) != 4 or parts[3] != "store.json":
                continue
            path = f"{parts[1]}/{parts[2]}"
            iid = _item_id(source, path)
            tree = _git("--git-dir", str(MIRROR), "rev-parse", f"{ref}:items/{path}").strip()
            try:
                m = json.loads(_git("--git-dir", str(MIRROR), "show", f"{ref}:{f}"))
            except (ValueError, StoreError):
                m = {}
            label, cat_icon = category_of(parts[1])
            icon = m.get("icon") or cat_icon
            if "." in icon:  # a file in the item folder
                icon = _extract_asset(ref, f"items/{path}/{icon}", tree) or cat_icon
            previews = _preview_images(ref, path, tree, m)
            layouts = _layout_previews(m)
            inst = state.get(iid)
            seen.add(iid)
            items.append({
                "id": iid,
                "path": path,
                "source": source,
                "name": m.get("name") or parts[2].replace("-", " ").title(),
                "description": m.get("description", ""),
                "icon": icon,
                "screenshot": previews[0]["url"] if previews else "",
                "previews": previews,
                "layoutPreviews": layouts,
                "version": str(m.get("version", "")),
                "author": m.get("author") or source,
                "license": m.get("license", ""),
                "homepage": m.get("homepage", ""),
                # Appearance options (see custom_values / apply_custom); needs configure.sh in the item
                "customize": list(m.get("customize", [])),
                "customizeNote": m.get("customizeNote", ""),
                "requires": [_item_id(source, r) for r in m.get("requires", [])],
                "hardware": [h for h in m.get("hardware", []) if h in HARDWARE],
                "pacman": list(m.get("packages", {}).get("pacman", [])),
                "aur": list(m.get("packages", {}).get("aur", [])),
                "category": parts[1] if parts[1] in CATEGORIES else "other",
                "categoryLabel": label,
                "community": bool(source),
                "installed": inst is not None,
                # installs from the old one-branch-per-item store have no tree id: treat as current
                "updateAvailable": inst is not None and "tree" in inst and inst["tree"] != tree,
            })
    for iid, inst in state.items():
        if iid not in seen:
            ref, path = _parse_id(iid)
            cat = path.split("/")[0]
            label, cat_icon = category_of(cat)
            items.append({
                "id": iid, "path": path, "source": ref.removeprefix("user/") if iid.startswith("@") else "",
                "removed": True, "name": inst.get("name", iid),
                "description": ("Installed locally. Catalog unavailable." if offline else "This item was removed from the store."),
                "icon": cat_icon,
                "screenshot": "", "previews": [], "layoutPreviews": [], "version": inst.get("version", ""), "author": "", "license": "",
                "homepage": "", "customize": [], "customizeNote": "", "requires": [], "hardware": [], "pacman": [], "aur": [],
                "category": cat if cat in CATEGORIES else "other", "categoryLabel": label,
                "community": iid.startswith("@"), "installed": True, "updateAvailable": False,
            })
    return items


# ------------------------------------------------------------------ hardware
# Items declare capability keys in the store.json "hardware" list.
HARDWARE = {
    "laptop": "Laptop only",
    "wifi": "Needs Wi-Fi",
    "bluetooth": "Needs Bluetooth",
    "touchpad": "Needs a touchpad",
    "hotspot": "Needs Wi-Fi access point support",
}


def detect_hardware() -> dict:
    """Detect the hardware capabilities used by store manifests."""
    sys_ = Path("/sys/class")
    def read(p: Path) -> str:
        try:
            return p.read_text().strip()
        except OSError:
            return ""
    # a laptop: a system battery (not a mouse's), or a portable chassis type
    laptop = any(read(b / "type") == "Battery" and read(b / "scope") != "Device"
                 for b in (sys_ / "power_supply").glob("*"))
    laptop = laptop or read(Path("/sys/class/dmi/id/chassis_type")) in {"8", "9", "10", "11", "14", "30", "31", "32"}
    wifi = any((n / "wireless").exists() or (n / "phy80211").exists() for n in (sys_ / "net").glob("*"))
    bluetooth = any((sys_ / "bluetooth").glob("hci*"))
    touchpad = any(
        "E:ID_INPUT_TOUCHPAD=1" in read(path).splitlines()
        for path in Path("/run/udev/data").glob("c13:*")
    )
    hotspot = False
    if wifi and shutil.which("nmcli"):
        result = subprocess.run(["nmcli", "--terse", "--fields", "WIFI-PROPERTIES.AP", "device", "show"],
                                capture_output=True, text=True, env={**os.environ, "LC_ALL": "C"})
        hotspot = "WIFI-PROPERTIES.AP:yes" in result.stdout.splitlines()
    if wifi and not hotspot and shutil.which("iw"):
        result = subprocess.run(["iw", "list"], capture_output=True, text=True)
        hotspot = any(line.strip() == "* AP" for line in result.stdout.splitlines())
    return {"laptop": laptop, "wifi": wifi, "bluetooth": bluetooth,
            "touchpad": touchpad, "hotspot": hotspot}


def fits(item: dict, hw: dict) -> bool:
    return all(hw.get(h, True) for h in item.get("hardware", []))


# ------------------------------------------------------------------ install
def _missing(pkgs: list[str]) -> list[str]:
    return [p for p in pkgs if subprocess.run(["pacman", "-Q", p], capture_output=True).returncode != 0]


def install_packages(pacman: list[str], aur: list[str], log: Log, gui: bool) -> None:
    if not shutil.which("pacman"):
        if pacman or aur:
            log(f"!! Not an Arch-based system. Install these yourself: {' '.join(pacman + aur)}")
        return
    need = _missing(pacman)
    if need:
        _run((["pkexec"] if gui else ["sudo"]) + ["pacman", "-S", "--needed", "--noconfirm", *need], log)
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


def _item_cache(item_id: str) -> Path:
    return CACHE_DIR / "items" / item_id.replace("@", "_").replace("/", "__")


def _export(item_id: str) -> tuple[Path, str]:
    """Extract an item folder from the mirror. -> (folder, tree id)"""
    ref, path = _parse_id(item_id)
    tree = _git("--git-dir", str(MIRROR), "rev-parse", f"{ref}:items/{path}", check=False).strip()
    if not tree:
        raise StoreError(f"{item_id} is not in the store")
    dest = _item_cache(item_id)
    shutil.rmtree(dest, ignore_errors=True)
    dest.mkdir(parents=True)
    with tempfile.TemporaryFile() as tmp:
        subprocess.run(["git", "--git-dir", str(MIRROR), "archive", f"{ref}:items/{path}"], stdout=tmp, check=True)
        tmp.seek(0)
        with tarfile.open(fileobj=tmp) as tar:
            tar.extractall(dest, filter="data")
    return dest, tree


def install(item_id: str, log: Log, gui: bool = False, _seen: set | None = None, *, force: bool = False,
            _hw: dict | None = None, _restart_request: Path | None = None) -> None:
    """Install (or update) an item and, first, everything it requires."""
    top = _seen is None
    seen = set() if top else _seen
    if item_id in seen:
        return
    if _hw is None:
        _hw = detect_hardware()
    if top:
        sync_mirror()

    src, tree = _export(item_id)
    m = json.loads((src / "store.json").read_text()) if (src / "store.json").exists() else {}
    source = item_id[1:].split("/", 1)[0] if item_id.startswith("@") else ""

    missing = [HARDWARE[h] for h in m.get("hardware", []) if h in HARDWARE and not _hw.get(h)]
    if missing and not force:
        raise StoreError(f"{item_id} is unsupported on this system: {', '.join(missing)}")
    seen.add(item_id)
    try:
        _install_export(item_id, src, tree, m, source, seen, _hw, log, gui, _restart_request)
    except Exception:
        seen.discard(item_id)
        raise


def _install_export(item_id, src, tree, m, source, seen, hw, log, gui, restart_request):
    for dep in m.get("requires", []):
        dep_id = _item_id(source, dep)
        if dep_id not in load_state():
            log(f"── {item_id} needs {dep_id}")
            install(dep_id, log, gui, seen, _hw=hw, _restart_request=restart_request)

    pkgs = m.get("packages", {})
    install_packages(list(pkgs.get("pacman", [])), list(pkgs.get("aur", [])), log, gui)

    if not (src / "install.sh").exists():
        raise StoreError(f"{item_id} has no install.sh")
    log(f"── Installing {m.get('name', item_id)}")
    env = {**os.environ, "STORE_ITEM_DIR": str(src)}
    if restart_request is not None:
        env["STORE_PLASMA_RESTART_REQUEST"] = str(restart_request)
    custom = _custom_file(item_id)
    if custom.exists():
        env["STORE_CUSTOM_FILE"] = str(custom)     # the item's saved Appearance choices, kept across updates
    _run(["bash", str(src / "install.sh")], log, cwd=src, env=env)

    state = load_state()
    # The main and community copies share files and uninstall backups.
    # Transfer ownership only after success, keeping the original uninstall backups.
    for path in ("ks/on-demand-desktops", "widget/workspace-counter", "fx/seamless-slide"):
        pair = {path, "@mili-fid/" + path}
        if item_id in pair:
            previous = (pair - {item_id}).pop()
            if state.pop(previous, None) is not None:
                log(f"Switched {m['name']} from {previous} to {item_id}")
    state[item_id] = {"tree": tree, "name": m.get("name", item_id), "version": str(m.get("version", "")),
                      "installed": int(time.time())}
    save_state(state)
    log(f"✓ {m.get('name', item_id)} installed")


# ---------------------------------------------------------------- Appearance (per-item options)
# An item lists its options in store.json under "customize":
#   [{"key": "background", "label": "Wallpaper", "type": "image" | "color" | "choice" | "slider" | "bool" | "text",
#     "default": ..., "choices": [{"value": .., "label": ..}] (choice), "min"/"max"/"step" (slider), "help": ".."}]
# and applies them with configure.sh <values.json> (also given to install.sh as $STORE_CUSTOM_FILE).

def _custom_file(item_id: str) -> Path:
    return CUSTOM_DIR / (item_id.replace("@", "_").replace("/", "__") + ".json")


def custom_values(item_id: str) -> dict:
    """The saved choices for an item ({} when none)."""
    try:
        return json.loads(_custom_file(item_id).read_text())
    except (OSError, ValueError):
        return {}


def apply_custom(item_id: str, values: dict, log: Log) -> None:
    """Save an item's Appearance choices and run its configure.sh with them."""
    try:
        sync_mirror()
    except (StoreError, subprocess.TimeoutExpired):
        if item_id not in load_state():
            raise
    src, _ = _export(item_id)
    if not (src / "configure.sh").exists():
        raise StoreError(f"{item_id} can't be customised")
    f = _custom_file(item_id)
    f.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(mode="w", dir=f.parent, delete=False) as output:
        json.dump(values, output, indent=2)
    draft = Path(output.name)
    try:
        log("── Applying your choices")
        _run(["bash", str(src / "configure.sh"), str(draft)], log, cwd=src,
             env={**os.environ, "STORE_ITEM_DIR": str(src), "STORE_CUSTOM_FILE": str(draft)})
        draft.replace(f)
    finally:
        draft.unlink(missing_ok=True)
    log("✓ Done")


def install_all(item_ids: list[str], log: Log, gui: bool = False) -> None:
    """Install (or update) several items one after another; one failure doesn't stop the rest."""
    sync_mirror()
    seen: set = set()
    failed: list[str] = []
    hw = detect_hardware()
    with tempfile.TemporaryDirectory(prefix="setup-store-batch-") as batch:
        restart_request = Path(batch) / "restart-plasma"
        for n, item_id in enumerate(item_ids, 1):
            log(f"━━ [{n}/{len(item_ids)}] {item_id}")
            try:
                install(item_id, log, gui, seen, _hw=hw, _restart_request=restart_request)
            except Exception as e:
                log(f"✗ {item_id}: {e}")
                failed.append(item_id)
        if restart_request.exists():
            log("── Reloading Plasma once for the tray changes")
            try:
                _run(["systemctl", "--user", "restart", "plasma-plasmashell.service"], log)
            except StoreError as error:
                log(f"!! Plasma reload failed: {error}")
                if not failed:
                    raise StoreError("The items installed, but Plasma could not reload.") from error

    if failed:
        raise StoreError(f"{len(failed)} of {len(item_ids)} failed: {', '.join(failed)}")
    log(f"✓ All {len(item_ids)} done")


WIFI_FIX_PATH = "app/fix-laptop-wifi-5ghz"


def reapply_wifi(item_id: str, log: Log) -> None:
    """Restart the installed Wi-Fi service and request a new scan without GitHub."""
    if _parse_id(item_id)[1] != WIFI_FIX_PATH or item_id not in load_state():
        raise StoreError("The 5 GHz Wi-Fi Fix is not installed.")
    log("── Reapplying the saved Wi-Fi country")
    _run(["pkexec", "/usr/bin/systemctl", "restart", "wifi-regdom.service"], log)
    if shutil.which("nmcli"):
        scan = subprocess.run(["nmcli", "--wait", "10", "device", "wifi", "rescan"],
                              capture_output=True, text=True)
        if scan.returncode:
            log("Wi-Fi scan unavailable. Turn Wi-Fi on to look for your hotspot.")
    log("✓ Wi-Fi country reapplied")


def uninstall(item_id: str, log: Log) -> None:
    state = load_state()
    if item_id not in state:
        raise StoreError(f"{item_id} is not installed")
    src: Path | None = _item_cache(item_id)
    if not (src / "store.json").exists():
        try:
            sync_mirror()
            src, _ = _export(item_id)
        except (StoreError, subprocess.CalledProcessError):
            log("!! The item is gone from the store; removing it from the installed list only.")
            src = None
    if src and (src / "uninstall.sh").exists():
        log(f"── Uninstalling {state[item_id].get('name', item_id)}")
        _run(["bash", str(src / "uninstall.sh")], log, cwd=src, env={**os.environ, "STORE_ITEM_DIR": str(src)})
    else:
        log("This item has no uninstall script: its files stay, the store just forgets it.")
    state.pop(item_id, None)
    save_state(state)
    log("✓ Uninstalled")


def install_script(item_id: str) -> str:
    ref, path = _parse_id(item_id)
    try:
        return _git("--git-dir", str(MIRROR), "show", f"{ref}:items/{path}/install.sh")
    except StoreError as e:
        return f"# Could not load install.sh: {e}"


# ================================================================== publishing
# What can be published, where it lives on this PC, and how to install it.
KINDS = {
    "kwin-script": {"label": "KWin script", "category": "ks", "dir": ".local/share/kwin/scripts"},
    "kwin-effect": {"label": "KWin effect", "category": "fx", "dir": ".local/share/kwin/effects"},
    "widget": {"label": "Widget (plasmoid)", "category": "widget", "dir": ".local/share/plasma/plasmoids"},
    "global-theme": {"label": "Global theme", "category": "theme", "dir": ".local/share/plasma/look-and-feel"},
    "splash": {"label": "Splash screen", "category": "theme", "dir": ".local/share/plasma/look-and-feel"},
    "plasma-theme": {"label": "Plasma theme", "category": "theme", "dir": ".local/share/plasma/desktoptheme"},
    "color-scheme": {"label": "Colour scheme", "category": "theme", "dir": ".local/share/color-schemes"},
    "icon-theme": {"label": "Icon theme", "category": "theme", "dir": ".local/share/icons"},
    "cursor-theme": {"label": "Cursor theme", "category": "theme", "dir": ".local/share/icons"},
    "wallpaper": {"label": "Wallpaper", "category": "wall", "dir": ".local/share/wallpapers"},
}


def _meta_name(folder: Path) -> str:
    try:
        return json.loads((folder / "metadata.json").read_text())["KPlugin"]["Name"]
    except (OSError, ValueError, KeyError):
        pass
    for f in ("index.theme", "metadata.desktop"):
        cp = ConfigParser(interpolation=None, strict=False)
        try:
            cp.read(folder / f)
            for sec in ("Icon Theme", "Desktop Entry"):
                if cp.has_option(sec, "Name"):
                    return cp.get(sec, "Name")
        except Exception:
            pass
    return folder.name


def _plugin_id(folder: Path) -> str:
    try:
        return json.loads((folder / "metadata.json").read_text())["KPlugin"]["Id"]
    except (OSError, ValueError, KeyError):
        return folder.name


def current_wallpapers() -> list[Path]:
    """The wallpaper of each desktop/screen, in order, without duplicates."""
    cfg = HOME / ".config/plasma-org.kde.plasma.desktop-appletsrc"
    out: list[Path] = []
    try:
        for line in cfg.read_text().splitlines():
            if line.startswith("Image="):
                p = Path(line[6:].removeprefix("file://").rstrip("/"))
                if p.exists() and p not in out:
                    out.append(p)
    except OSError:
        pass
    return out


def local_sources(kind: str) -> list[dict]:
    """Things of this kind on this PC that can be published: [{label, path, name}]"""
    k = KINDS.get(kind)
    if not k:
        return []
    base = HOME / k["dir"]
    out = []
    if kind == "color-scheme":
        return [{"label": f.stem, "path": str(f), "name": f.stem} for f in sorted(base.glob("*.colors"))]
    if kind == "wallpaper":
        for cur in current_wallpapers():
            n = _meta_name(cur) if cur.is_dir() else cur.stem
            out.append({"label": f"On your desktop: {n}", "path": str(cur), "name": n})
    if base.is_dir():
        for d in sorted(p for p in base.iterdir() if p.is_dir()):
            is_cursor = (d / "cursors").is_dir()
            if kind == "icon-theme" and (is_cursor or not (d / "index.theme").exists()):
                continue
            if kind == "cursor-theme" and not is_cursor:
                continue
            has_splash = (d / "contents/splash").is_dir()
            if kind == "splash" and not has_splash:
                continue
            if kind == "global-theme" and has_splash and not (d / "contents/defaults").exists():
                continue   # a splash screen on its own, not a global theme
            n = _meta_name(d)
            if not any(o["path"] == str(d) for o in out):
                out.append({"label": n, "path": str(d), "name": n})
    return out


def _slug(text: str) -> str:
    return re.sub(r"[^a-z0-9]+", "-", text.lower()).strip("-") or "item"


def _scripts(kind: str, payload: str, plugin_id: str) -> tuple[str, str]:
    """install.sh / uninstall.sh for a kind. `payload` is the file/folder name inside the item."""
    head = '#!/usr/bin/env bash\nset -euo pipefail\ncd "$(dirname "$0")"\n'
    d = KINDS[kind]["dir"]
    dest = f'"$HOME/{d}/{payload}"'
    copy = f'mkdir -p "$HOME/{d}"\nrm -rf {dest}\ncp -r "{payload}" {dest}\n'
    rm = head + f"rm -rf {dest}\n"
    if kind == "kwin-script":
        return (head + copy + f"kwriteconfig6 --file kwinrc --group Plugins --key {plugin_id}Enabled true\n"
                "qdbus6 org.kde.KWin /KWin reconfigure 2>/dev/null || true\n",
                head + f"kwriteconfig6 --file kwinrc --group Plugins --key {plugin_id}Enabled false\n"
                "qdbus6 org.kde.KWin /KWin reconfigure 2>/dev/null || true\n"
                f"rm -rf {dest}\nkwriteconfig6 --file kwinrc --group Plugins --key {plugin_id}Enabled --delete\n")
    if kind == "kwin-effect":
        unload = f"qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.unloadEffect {plugin_id} >/dev/null 2>&1 || true\n"
        return (head + unload + copy + f"kwriteconfig6 --file kwinrc --group Plugins --key {plugin_id}Enabled true\n"
                f"qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.loadEffect {plugin_id} >/dev/null 2>&1 || true\n",
                head + unload + f"kwriteconfig6 --file kwinrc --group Plugins --key {plugin_id}Enabled --delete\n"
                f"rm -rf {dest}\n")
    if kind == "widget":
        return head + copy + 'echo "Installed. Right-click your desktop or panel > Add Widgets to use it."\n', rm
    if kind == "global-theme":
        return head + copy + f"plasma-apply-lookandfeel -a {plugin_id}\n", rm
    if kind == "splash":
        ks = "kwriteconfig6 --file ksplashrc --group KSplash --key"
        return (head + copy + f"{ks} Engine KSplashQML\n{ks} Theme {plugin_id}\n"
                'echo "Splash screen set. You will see it at your next login."\n',
                head + f'if [ "$(kreadconfig6 --file ksplashrc --group KSplash --key Theme)" = "{plugin_id}" ]; then\n'
                f"  {ks} Theme org.kde.breeze.desktop\nfi\nrm -rf {dest}\n")
    if kind == "plasma-theme":
        return head + copy + f"plasma-apply-desktoptheme {plugin_id}\n", rm
    if kind == "color-scheme":
        return head + copy + f'plasma-apply-colorscheme "{Path(payload).stem}"\n', rm
    if kind == "icon-theme":
        return head + copy + f'/usr/lib/plasma-changeicons "{payload}"\n', rm
    if kind == "cursor-theme":
        return head + copy + f'plasma-apply-cursortheme "{payload}"\n', rm
    if kind == "wallpaper":
        return head + copy + f"plasma-apply-wallpaperimage {dest}\n", rm
    raise StoreError(f"Unknown kind {kind}")


def github_status() -> dict:
    """Who is signed in to GitHub and where publishing would go."""
    slug = repo_slug()
    if not shutil.which("gh"):
        return {"ready": False, "login": "", "mode": "", "message": "The GitHub CLI (gh) is not installed."}
    p = subprocess.run(["gh", "api", "user", "--jq", ".login"], capture_output=True, text=True)
    login = p.stdout.strip()
    if p.returncode != 0 or not login:
        return {"ready": False, "login": "", "mode": "", "message": "Not signed in to GitHub."}
    p = subprocess.run(["gh", "api", f"repos/{slug}", "--jq", ".permissions.push"], capture_output=True, text=True)
    can_push = p.stdout.strip() == "true"
    if can_push:
        return {"ready": True, "login": login, "mode": "branch",
                "message": f"Signed in as {login}. Publishing goes to your branch user/{login}."}
    return {"ready": False, "login": login, "mode": "",
            "message": f"Signed in as {login}. Ask the owner of {slug} for write access to publish."}


def publish(kind: str, source_path: str, name: str, description: str, version: str, log: Log) -> str:
    """Package something from this PC as a store item and push it. Returns the item id."""
    gh = github_status()
    if not gh["ready"]:
        raise StoreError(gh["message"])
    login, slug = gh["login"], repo_slug()
    if kind not in KINDS:
        raise StoreError(f"Unknown kind {kind}")
    src = Path(source_path)
    if not src.exists():
        raise StoreError(f"{src} does not exist")
    if not name.strip():
        raise StoreError("Give it a name.")
    cat = KINDS[kind]["category"]
    item_name = _slug(name)
    payload = src.name
    plugin = _plugin_id(src) if src.is_dir() else src.stem

    # working clone
    _run(["gh", "auth", "setup-git"], log)
    if not (WORK / ".git").exists():
        shutil.rmtree(WORK, ignore_errors=True)
        WORK.parent.mkdir(parents=True, exist_ok=True)
        _git("clone", "--quiet", "--filter=blob:none", repo_url(slug), str(WORK), log=log)
    _git("remote", "set-url", "origin", repo_url(slug), cwd=WORK)
    _git("fetch", "--quiet", "origin", cwd=WORK, log=log)

    branch = f"user/{login}"
    has_branch = bool(_git("ls-remote", "--heads", "origin", branch, cwd=WORK).strip())
    base = f"origin/{branch}" if has_branch else "origin/main"
    if not has_branch:
        # a new community branch starts empty and holds only its owner's items
        _git("checkout", "--quiet", "--force", "--detach", "origin/main", cwd=WORK)
        _git("branch", "-D", branch, cwd=WORK, check=False)
        _git("checkout", "--quiet", "--orphan", branch, cwd=WORK, log=log)
        _git("rm", "-rq", "--cached", ".", cwd=WORK, check=False)
        for p in WORK.iterdir():
            if p.name != ".git":
                shutil.rmtree(p) if p.is_dir() else p.unlink()
    else:
        _git("checkout", "--quiet", "--force", "-B", branch, base, cwd=WORK, log=log)

    dest = WORK / "items" / cat / item_name
    existing = {}
    if (dest / "store.json").exists():
        try:
            existing = json.loads((dest / "store.json").read_text())
        except ValueError:
            pass
    shutil.rmtree(dest, ignore_errors=True)
    dest.mkdir(parents=True)
    if src.is_dir():
        shutil.copytree(src, dest / payload, symlinks=True)
    else:
        shutil.copy2(src, dest / payload)
    inst, uninst = _scripts(kind, payload, plugin)
    for fname, body in (("install.sh", inst), ("uninstall.sh", uninst)):
        (dest / fname).write_text(body)
        os.chmod(dest / fname, 0o755)
    manifest = {**existing, "name": name.strip(), "description": description.strip(),
                "version": version.strip() or existing.get("version", "1.0"),
                "author": existing.get("author", login)}
    if kind == "splash" and (src / "contents/previews/splash.png").exists():
        manifest["icon"] = f"{payload}/contents/previews/splash.png"
    if kind == "wallpaper":
        if src.is_dir() and (src / "contents/screenshot.png").exists():
            manifest["icon"] = f"{payload}/contents/screenshot.png"
        elif src.is_file():
            manifest["icon"] = payload
    manifest.setdefault("icon", CATEGORIES[cat][1])
    (dest / "store.json").write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n")

    item_path = f"{cat}/{item_name}"
    item_id = f"@{login}/{item_path}"
    _git("add", "-A", ".", cwd=WORK)
    if not _git("status", "--porcelain", cwd=WORK).strip():
        log("Nothing changed: the store already has this exact version.")
        return item_id
    verb = "Update" if existing else "Add"
    title = f"{verb} {item_path}: {name.strip()}"
    _git("-c", f"user.name={login}", "-c", f"user.email={login}@users.noreply.github.com",
         "commit", "--quiet", "-m", title, cwd=WORK, log=log)

    _git("push", "origin", f"HEAD:refs/heads/{branch}", cwd=WORK, log=log)
    log(f"✓ Published to {branch}. Everyone sees it on their next refresh.")
    return item_id

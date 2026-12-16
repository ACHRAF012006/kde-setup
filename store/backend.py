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

from . import marketplace, planner
from .transaction import atomic_write
from .marketplace import HARDWARE, ITEM_ID, StoreError

DEFAULT_REPO = "ACHRAF012006/kde-setup"

CATEGORIES = {
    "app": ("Apps", "applications-all"),
    "ks": ("KWin Scripts", "preferences-system-windows-actions"),
    "fx": ("Effects", "preferences-desktop-effects"),
    "theme": ("Themes", "preferences-desktop-theme-global"),
    "widget": ("Widgets", "plasma"),
    "wall": ("Wallpapers", "preferences-desktop-wallpaper"),
    "setup": ("Setups", "preferences-desktop"),
    "plasma": ("Plasma styles", "preferences-desktop-plasma"),
    "global": ("Global themes", "preferences-desktop-theme-global"),
    "style": ("Application styles", "preferences-desktop-theme"),
    "colors": ("Color schemes", "preferences-desktop-color"),
    "icons": ("Icon themes", "preferences-desktop-icons"),
    "cursor": ("Cursor themes", "preferences-desktop-cursors"),
    "decoration": ("Window decorations", "preferences-system-windows"),
    "layout": ("Desktop layouts", "configure-toolbars"),
    "integration": ("Integrations", "preferences-system"),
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
                            stderr=subprocess.STDOUT, text=True, errors="replace", bufsize=1)
    assert proc.stdout
    with proc.stdout:
        for line in proc.stdout:
            log(line.rstrip("\n"))
    if proc.wait() != 0:
        raise StoreError(f"Command failed ({proc.returncode}): {' '.join(cmd)}")


# ------------------------------------------------------------------ state
def load_state() -> dict:
    try:
        state = json.loads(STATE_FILE.read_text())
    except FileNotFoundError:
        return {}
    except (OSError, ValueError) as exc:
        raise StoreError(f"Could not read {STATE_FILE}. Restore a valid installed list before continuing.") from exc
    def valid_record(record):
        if not isinstance(record, dict):
            return False
        for key in ("dependencies", "optionalDependencies", "conflicts"):
            values = record.get(key, [])
            if not isinstance(values, list) or not all(isinstance(v, str) and ITEM_ID.fullmatch(v) for v in values):
                return False
        specs = record.get("constraints", {})
        return isinstance(specs, dict) and all(isinstance(v, str) for v in specs.values())
    if not isinstance(state, dict) or not all(valid_record(record) for record in state.values()):
        raise StoreError(f"Invalid installed item records in {STATE_FILE}")
    return state


def save_state(state: dict) -> None:
    atomic_write(STATE_FILE, json.dumps(state, indent=2).encode())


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
    if _app_git("status", "--porcelain").strip():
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
    if _mirror_ref("main") != "main":
        checkout = Path(LOCAL_REPO)
        if (checkout / ".git").exists():
            # Local clones do not usually check out the publisher branches.
            _git("--git-dir", str(MIRROR), "fetch", "--quiet", "--prune", "--depth", "1", LOCAL_REPO,
                 "+refs/heads/user/*:refs/heads/user/*",
                 "+refs/remotes/origin/user/*:refs/remotes/origin/user/*", timeout=30)
        _snapshot_checkout()
    else:
        _git("--git-dir", str(MIRROR), "fetch", "--quiet", "--prune", "--depth", "1", LOCAL_REPO or repo_url(),
             "+refs/heads/main:refs/heads/main", "+refs/heads/user/*:refs/heads/user/*", timeout=30)


def _refs() -> list[tuple[str, str]]:
    """[(ref, source)]: source is "" for main, the login for user/<login>."""
    working = _mirror_ref("main") != "main"
    out = _git("--git-dir", str(MIRROR), "for-each-ref", "--format=%(refname:short)", "refs/heads",
               *(["refs/remotes/origin/user"] if working else []))
    refs = [("main", "")] if working else []
    available = out.split()
    for ref in available:
        if ref == "main" and not working:
            refs.append((ref, ""))
        elif ref.startswith("user/"):
            refs.append((ref, ref.split("/", 1)[1]))
        elif ref.startswith("origin/user/") and ref.removeprefix("origin/") not in available:
            refs.append((ref, ref.split("/", 2)[2]))
    return refs


def _item_id(source: str, path: str) -> str:
    return f"@{source}/{path}" if source else path


def _parse_id(item_id: str) -> tuple[str, str]:
    """-> (ref, item path)"""
    if not ITEM_ID.fullmatch(item_id):
        raise StoreError(f"Invalid item ID {item_id!r}")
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
            images.append({"url": url, "label": str(entry.get("label", "Preview"))[:80],
                           "thumbnail": str(entry.get("thumbnail", "crop"))})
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


def _mirror_ref(ref: str) -> str:
    if ref == "main" and LOCAL_REPO and (Path(LOCAL_REPO) / "items").is_dir():
        return "refs/setup-store/preview"
    if LOCAL_REPO and ref.startswith("user/"):
        local = _git("--git-dir", str(MIRROR), "rev-parse", "--verify", "refs/heads/" + ref, check=False)
        if not local:
            return "refs/remotes/origin/" + ref
    return ref


def _snapshot_checkout() -> None:
    """Write an uncommitted tree only to our private cache. Never touch the user's Git index."""
    with tempfile.TemporaryDirectory(dir=CACHE_DIR) as tmp:
        env = {**os.environ, "GIT_INDEX_FILE": str(Path(tmp) / "index")}
        def git(*args):
            p = subprocess.run(["git", "--git-dir", str(MIRROR), "--work-tree", LOCAL_REPO, *args],
                               cwd=LOCAL_REPO, env=env, text=True, capture_output=True)
            if p.returncode:
                raise StoreError(f"Local catalog snapshot failed: {p.stderr.strip()}")
            return p.stdout.strip()
        git("add", "-A", "--", "items")
        git("update-ref", "refs/setup-store/preview", git("write-tree"))


def catalog(*, refresh=True, hw=None, system=None) -> list[dict]:
    offline = False
    if refresh:
        try:
            sync_mirror()
        except (StoreError, subprocess.TimeoutExpired) as error:
            if LOCAL_REPO or not _refs():
                if not load_state():
                    raise StoreError(f"Could not load the catalog: {error}") from error
            offline = True
    state = load_state()
    items, seen = [], set()
    for ref, source in _refs():
        # Read by immutable tree id, even if another process refreshes the mirror.
        snapshot = _git("--git-dir", str(MIRROR), "rev-parse", "--verify", _mirror_ref(ref), check=False).strip()
        if not snapshot:
            continue
        listing = _git("--git-dir", str(MIRROR), "ls-tree", "-rz", "--name-only", snapshot, "items/")
        files = set(listing.split("\0"))
        for f in sorted(files):
            parts = f.split("/")
            if len(parts) != 4 or parts[3] != "store.json":
                continue
            path = f"{parts[1]}/{parts[2]}"
            iid = _item_id(source, path)
            if not ITEM_ID.fullmatch(iid):
                continue
            tree = _git("--git-dir", str(MIRROR), "rev-parse", f"{snapshot}:items/{path}").strip()
            invalid = ""
            try:
                m = json.loads(_git("--git-dir", str(MIRROR), "show", f"{snapshot}:{f}"))
                fields = marketplace.metadata(m, iid)
                if fields["managed"]:
                    prefix = f"items/{path}/"
                    marketplace.check_item_files(m["managed"], {f[len(prefix):] for f in files if f.startswith(prefix)})
                if not fields["managed"] and not fields["isPack"] and f"items/{path}/install.sh" not in files:
                    invalid = "No install.sh or installation recipe."
            except (ValueError, StoreError) as error:
                invalid = f"Invalid store.json: {error}"
                m, fields = {}, marketplace.metadata({}, iid)
            label, cat_icon = category_of(parts[1])
            icon = str(m.get("icon") or cat_icon)
            if "." in icon:
                if not Path(icon).is_absolute() and ".." not in Path(icon).parts:
                    icon = _extract_asset(snapshot, f"items/{path}/{icon}", tree) or cat_icon
                else:
                    icon = cat_icon
            previews = _preview_images(snapshot, path, tree, m)
            inst = state.get(iid)
            # Very early records saved the branch commit ("sha"), not an
            # item tree. Comparing that commit to a tree would update every
            # item on each refresh. Use its version or an installer migration.
            changed = False
            if inst is not None:
                if inst.get("tree"):
                    changed = inst["tree"] != tree
                else:
                    changed = bool(inst.get("version") and m.get("version")
                                   and str(inst["version"]) != str(m["version"]))
                    changed |= fields["managed"] and not inst.get("managed")
                    changed |= fields["isPack"] and inst.get("kind") != "theme-pack"
            seen.add(iid)
            items.append({
                **fields, "id": iid, "path": path, "source": source, "tree": tree, "invalid": invalid,
                "name": str(m.get("name") or parts[2].replace("-", " ").title()),
                "description": str(m.get("description", "")), "icon": icon,
                "screenshot": previews[0]["url"] if previews else "",
                "previews": previews, "layoutPreviews": _layout_previews(m),
                "version": str(m.get("version", "")), "author": str(m.get("author") or source),
                "license": str(m.get("license", "")), "homepage": str(m.get("homepage", "")),
                "customize": m.get("customize") if isinstance(m.get("customize"), list) else [],
                "customizeNote": str(m.get("customizeNote", "")),
                "category": parts[1] if parts[1] in CATEGORIES else "other",
                "categoryLabel": "Complete Themes" if fields["isPack"] else label,
                "community": bool(source), "installed": inst is not None,
                "offline": offline, "removed": False,
                "updateAvailable": changed,
            })
    # Use only the original images. Preview references are never installation edges.
    photos = {item["id"]: list(item["previews"]) for item in items}
    for item in items:
        if item["isPack"] or item["previewComponents"]:
            for dep in item["previewComponents"] or item["requires"] + item["optional"]:
                for preview in photos.get(dep, []):
                    if len(item["previews"]) < 16 and preview not in item["previews"]:
                        item["previews"].append(preview)
            if item["previews"]:
                item["screenshot"] = item["previews"][0]["url"]
    for iid, inst in state.items():
        if iid in seen:
            continue
        path = iid.split("/", 1)[-1] if iid.startswith("@") else iid
        cat = path.split("/")[0]
        label, cat_icon = category_of(cat)
        pack = inst.get("kind") == "theme-pack"
        items.append({
            **marketplace.metadata({}, iid),
            "id": iid, "path": path, "source": iid[1:].split("/", 1)[0] if iid.startswith("@") else "",
            "removed": True, "offline": offline, "name": str(inst.get("name", iid)), "tree": inst.get("tree", ""),
            "description": ("Installed locally. Catalog unavailable." if offline else "This item was removed from the store."),
            "icon": cat_icon, "screenshot": "", "previews": [], "layoutPreviews": [],
            "version": str(inst.get("version", "")), "author": "", "license": "",
            "homepage": "", "customize": [], "customizeNote": "", "requires": inst.get("dependencies", []),
            "category": cat if cat in CATEGORIES else "other", "categoryLabel": "Complete Themes" if pack else label,
            "kind": inst.get("kind", "component"), "isPack": pack, "managed": inst.get("managed", False),
            "confirmation": inst.get("confirmation", ""), "community": iid.startswith("@"),
            "installed": True, "updateAvailable": False,
        })
    marketplace.enrich(items, state, hw if hw is not None else detect_hardware(), system or marketplace.detect_system())
    return items


# ------------------------------------------------------------------ hardware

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
    return item.get("compatible", True) and all(hw.get(h, False) for h in item.get("hardware", []))


# ------------------------------------------------------------------ install
def preview(ids, selections=None, operation="install", *, items=None) -> dict:
    return planner.build(catalog() if items is None else items, load_state(), ids, selections, operation)


def _missing(pkgs: list[str]) -> list[str]:
    return planner.missing(pkgs)


def install_packages(pacman: list[str], aur: list[str], log: Log, gui: bool) -> None:
    if any(not marketplace.PACKAGE.fullmatch(name) for name in pacman + aur):
        raise StoreError("Invalid package name")
    if not shutil.which("pacman"):
        if pacman or aur:
            raise StoreError(f"pacman unavailable. Required packages: {' '.join(pacman + aur)}")
        return
    need = _missing(pacman)
    if need:
        _run((["pkexec"] if gui else ["sudo"]) + ["/usr/bin/pacman", "-S", "--needed", "--noconfirm", "--", *need], log)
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


def _export(item_id: str, *, tree=None, dest=None) -> tuple[Path, str]:
    """Export by immutable tree hash to avoid a moving branch during an installation."""
    ref, path = _parse_id(item_id)
    if not tree:
        tree = _git("--git-dir", str(MIRROR), "rev-parse", "--verify",
                    f"{_mirror_ref(ref)}:items/{path}", check=False).strip()
    if not re.fullmatch(r"[a-f0-9]{40,64}", tree):
        raise StoreError(f"{item_id} is not in the store")
    if dest is None:
        dest = _item_cache(item_id)
        shutil.rmtree(dest, ignore_errors=True)
    dest.mkdir(parents=True)
    with tempfile.TemporaryFile() as tmp:
        subprocess.run(["git", "--git-dir", str(MIRROR), "archive", tree], stdout=tmp, check=True)
        tmp.seek(0)
        with tarfile.open(fileobj=tmp) as tar:
            tar.extractall(dest, filter="data")
    return dest, tree


def execute_plan(plan: dict, log: Log, gui=False, confirmed=False, restart_request=None, *,
                 refresh=True, replace_conflicts=False) -> None:
    from .engine import execute
    execute(plan, log, gui, confirmed, restart_request, refresh=refresh, replace_conflicts=replace_conflicts)


def install(item_id: str, log: Log, gui: bool = False, *, force=False, optional=None,
            confirmed=False, reinstall=False, replace_conflicts=False) -> None:
    selections = {item_id: optional} if optional is not None else {}
    action = "force" if force else "reinstall" if reinstall else "install"
    execute_plan(preview([item_id], selections, action), log, gui, confirmed, replace_conflicts=replace_conflicts)


# ---------------------------------------------------------------- Appearance (per-item options)
# An item lists its options in store.json under "customize":
#   [{"key": "background", "label": "Wallpaper", "type": "image" | "color" | "choice" | "slider" | "bool" | "text",
#     "default": ..., "choices": [{"value": .., "label": ..}] (choice), "min"/"max"/"step" (slider), "help": ".."}]
# and applies them with configure.sh <values.json> (also given to install.sh as $STORE_CUSTOM_FILE).

def _custom_file(item_id: str) -> Path:
    if item_id == "integration/clean-desktop":
        item_id = "setup/achref"  # Carry Full Setup's existing motion choice forward.
    return CUSTOM_DIR / (item_id.replace("@", "_").replace("/", "__") + ".json")


def custom_values(item_id: str) -> dict:
    """The saved choices for an item ({} when none)."""
    try:
        return json.loads(_custom_file(item_id).read_text())
    except (OSError, ValueError):
        return {}


def apply_custom(item_id: str, values: dict, log: Log) -> None:
    """Save an item's Appearance choices and run its configure.sh with them."""
    if item_id == "setup/achref" and load_state().get("integration/clean-desktop", {}).get("managed"):
        item_id = "integration/clean-desktop"
    if load_state().get(item_id, {}).get("managed"):
        from .engine import configure
        configure(item_id, values, log)
        return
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
    """Independent legacy batch installs still continue after failures and share one tray reload."""
    from .engine import _restart
    failed = []
    # One network refresh for the entire batch. Re-read the local trees, installed
    # records and compatibility before each change to avoid stale decisions.
    if any(item["offline"] for item in catalog()):
        log("The catalog is offline. Using locally cached items.")
    with tempfile.TemporaryDirectory(prefix="setup-store-batch-") as batch:
        request = Path(batch) / "restart-plasma"
        for key in dict.fromkeys(item_ids):
            try:
                plan = preview([key], operation="bulk", items=catalog(refresh=False))
                execute_plan(plan, log, gui, restart_request=request, refresh=False)
            except Exception as error:
                log(f"✗ {key}: {error}")
                failed.append(key)
        _restart(request, log)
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


def uninstall(item_id: str, log: Log, *, confirmed=False) -> None:
    execute_plan(preview([item_id], operation="remove"), log, confirmed=confirmed)


def install_script(item_id: str) -> str:
    ref, path = _parse_id(item_id)
    def show(name):
        return _git("--git-dir", str(MIRROR), "show", f"{_mirror_ref(ref)}:items/{path}/{name}")
    try:
        manifest = show("store.json")
        meta = json.loads(manifest)
        if meta.get("kind") == "theme-pack":
            return manifest
        if meta.get("managed"):
            recipe = meta["managed"]
            scripts = [recipe.get(k) for k in ("prepare", "apply", "layout")]
            scripts += [source[5:] for source in recipe.get("files", {})
                        if source.startswith("item/") and source.endswith((".sh", ".py", ".js"))]
            return manifest + "".join(f"\n# {name}\n{show(name)}" for name in dict.fromkeys(scripts) if name)
        return show("install.sh")
    except (ValueError, StoreError) as error:
        return f"# Could not load installation details: {error}"


# ================================================================== publishing
# What can be published, where it lives on this PC, and how to install it.
KINDS = {
    "theme-pack": {"label": "Complete theme", "category": "setup"},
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
    cfg = CONFIG_FILE.parent / "plasma-org.kde.plasma.desktop-appletsrc"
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
    if not k or "dir" not in k:
        return []
    base = DATA_DIR.parent / Path(k["dir"]).relative_to(".local/share")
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
    """Preserve the original publisher API and branch layout."""
    from .publishing import submit
    return submit(kind, source_path, name, description, version, log)


def publish_theme(name, description, version, required, optional, preview_path, log):
    from .publishing import submit
    return submit("theme-pack", "", name, description, version, log,
                  required=required, optional=optional, preview=preview_path)


def _scripts(kind: str, payload: str, plugin_id: str) -> tuple[str, str]:
    """Compatibility entry point for the original publisher scripts."""
    from .publishing import scripts
    return scripts(kind, payload, plugin_id)

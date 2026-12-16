"""Prepare and validate a release before opening the publisher's working clone."""
from __future__ import annotations

import json
import os
import re
import shlex
import shutil
import tempfile
from dataclasses import dataclass, field
from pathlib import Path

from . import backend
from .marketplace import ITEM_ID, StoreError, metadata, resolve
from .transaction import replace


@dataclass
class Draft:
    key: str
    manifest: dict
    previous: str = ""
    files: dict[str, Path] = field(default_factory=dict)
    scripts: dict[str, str] = field(default_factory=dict)

    def write(self, dest: Path):
        dest.mkdir(parents=True, exist_ok=True)
        for payload, source in self.files.items():
            if source.is_dir():
                shutil.copytree(source, dest / payload, symlinks=True, ignore=shutil.ignore_patterns(".git"))
            else:
                shutil.copy2(source, dest / payload)
        for name, body in self.scripts.items():
            (dest / name).write_text(body)
            (dest / name).chmod(0o755)
        (dest / "store.json").write_text(json.dumps(self.manifest, indent=2, ensure_ascii=False) + "\n")


def _edge(value: str):
    """GUI and CLI select canonical catalog IDs. Bare IDs there denote main."""
    match = re.fullmatch(r"([^<>=!\s]+)\s*([<>=!].*)?", value)
    if not match:
        raise StoreError(f"Invalid component {value}")
    key, spec = match.groups()
    key = key.removeprefix("main/")
    if not ITEM_ID.fullmatch(key):
        raise StoreError(f"Invalid component ID {key}")
    ref = key if key.startswith("@") else "main/" + key
    return {"id": ref, "version": spec} if spec else ref


def _theme(draft, required, optional, preview):
    manifest = draft.manifest
    manifest.update(kind="theme-pack", requires=[_edge(v) for v in required],
                    optional=[_edge(v) for v in optional], manual=True)
    manifest.setdefault("icon", "preferences-desktop-theme-global")
    manifest.pop("previewComponents", None)
    if preview:
        path = Path(preview).expanduser()
        suffix = path.suffix.lower()
        if not path.is_file() or suffix not in {".png", ".jpg", ".jpeg", ".webp"}:
            raise StoreError("Choose a PNG, JPEG or WebP preview.")
        with path.open("rb") as file:
            header = file.read(12)
        if not (header.startswith((b"\x89PNG\r\n\x1a\n", b"\xff\xd8\xff")) or header[8:] == b"WEBP"):
            raise StoreError("This preview does not contain a supported image.")
        filename = "preview" + suffix
        draft.files[filename] = path
        manifest["previews"] = [{"path": filename, "label": manifest["name"]}]
        manifest.pop("screenshot", None)


def _actions(kind, name, plugin):
    q = shlex.quote
    if kind.startswith("kwin-"):
        if not re.fullmatch(r"[\w][\w.+-]*", plugin):
            raise StoreError("Invalid KWin plugin ID")
        config = f"kwriteconfig6 --file kwinrc --group Plugins --key {plugin}Enabled"
        refresh = "qdbus6 org.kde.KWin /KWin reconfigure >/dev/null 2>&1 || true\n"
        if kind == "kwin-effect":
            call = "qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects."
            activate = f"{call}loadEffect {plugin} >/dev/null 2>&1 || true\n"
            deactivate = f"{call}unloadEffect {plugin} >/dev/null 2>&1 || true\n"
        else:
            activate = deactivate = refresh
        return f"{config} true\n" + activate, f"{config} --delete\n" + deactivate, ["kwinrc"]
    if kind == "widget":
        return 'echo "Use Add Widgets on your desktop or panel."\n', "", []
    if kind == "splash":
        config = "kwriteconfig6 --file ksplashrc --group KSplash --key"
        return (f"{config} Engine KSplashQML\n{config} Theme {q(plugin)}\n",
                f'if [[ "$(kreadconfig6 --file ksplashrc --group KSplash --key Theme)" == {q(plugin)} ]]; then\n'
                f'    {config} Theme org.kde.breeze.desktop\nfi\n', ["ksplashrc"])
    configs = ["kdeglobals", "plasmarc", "kwinrc", "kcminputrc", "ksplashrc", "kcmfonts"]
    commands = {
        "global-theme": (f"plasma-apply-lookandfeel -a {q(plugin)}",
                         configs + ["kdedefaults/" + f for f in configs + ["package"]]),
        "plasma-theme": (f"plasma-apply-desktoptheme {q(plugin)}", ["plasmarc"]),
        "color-scheme": (f"plasma-apply-colorscheme {q(Path(name).stem)}", ["kdeglobals"]),
        "icon-theme": (f"/usr/lib/plasma-changeicons {q(name)}", ["kdeglobals"]),
        "cursor-theme": (f"plasma-apply-cursortheme {q(name)}", ["kcminputrc"]),
        "wallpaper": ('plasma-apply-wallpaperimage "$dest"', []),
    }
    if kind not in commands:
        raise StoreError(f"Unknown kind {kind}")
    command, watch = commands[kind]
    return command + "\n", "", watch


def _paths(kind, name):
    if (not name or Path(name).name != name or name.startswith((".", "-")) or "\n" in name
            or name in {"store.json", "install.sh", "uninstall.sh", "apply.sh"}):
        raise StoreError("Choose a regular file or folder with a safe name.")
    folder = Path(backend.KINDS[kind]["dir"]).relative_to(".local/share")
    return folder, ('#!/usr/bin/env bash\nset -euo pipefail\ncd "$(dirname "$0")"\n'
                    f'dest="${{XDG_DATA_HOME:-$HOME/.local/share}}/{folder}/"{shlex.quote(name)}\n')


def scripts(kind, payload, plugin):
    """Fallbacks for older Setup Store clients. Leave differing files alone."""
    _, head = _paths(kind, payload)
    activate, deactivate, _ = _actions(kind, payload, plugin)
    body = head + f"payload={shlex.quote(payload)}\n" + """if [[ -e "$dest" || -L "$dest" ]]; then
    if [[ -L "$dest" ]] || ! diff --no-dereference -qr -- "$payload" "$dest" >/dev/null; then
        echo "Move the existing or modified files aside first: $dest" >&2
        exit 1
    fi
fi
"""
    install = body + """mkdir -p "$(dirname "$dest")"
if [[ ! -e "$dest" ]]; then cp -a -- "$payload" "$dest"; fi
"""
    return install + activate, body + deactivate + 'rm -rf -- "$dest"\n'


def _validate_source(src):
    """Only relative links to files that travel with the component can be published."""
    if src.is_file():
        return
    if not src.is_dir():
        raise StoreError(f"Choose a regular file or directory: {src}")
    root = src.resolve()
    for directory, folders, files in os.walk(root):
        if ".git" in folders:
            folders.remove(".git")
        for name in folders + files:
            path = Path(directory) / name
            if path.is_symlink():
                try:
                    target = path.resolve(strict=True).relative_to(root)
                except (OSError, RuntimeError, ValueError) as exc:
                    raise StoreError(f"Broken or external link in this component: {path}") from exc
                if path.readlink().is_absolute() or ".git" in target.parts:
                    raise StoreError(f"Use a relative link within this component: {path}")
            elif not path.is_file() and not path.is_dir():
                raise StoreError(f"Cannot publish a special file: {path}")


def _component(draft, kind, source_path):
    src = Path(source_path).expanduser()
    if not source_path or not src.exists() or src.is_symlink():
        raise StoreError("Choose an existing file or directory.")
    if (kind not in ("wallpaper", "color-scheme") and not src.is_dir()
            or kind == "color-scheme" and (not src.is_file() or src.suffix != ".colors")):
        raise StoreError(f"Invalid source for {kind}")
    _validate_source(src)
    name = src.name
    plugin = backend._plugin_id(src) if src.is_dir() else src.stem
    if not isinstance(plugin, str) or not plugin or plugin.startswith("-") or "\n" in plugin:
        raise StoreError("Invalid plugin ID")
    folder, head = _paths(kind, name)
    draft.files[name] = src
    install, uninstall = scripts(kind, name, plugin)
    draft.scripts.update({"install.sh": install, "uninstall.sh": uninstall})
    apply, _, watch = _actions(kind, name, plugin)
    manifest = draft.manifest
    recipe = {"files": {"item/" + name: f"data/{folder}/{name}"}}
    if kind == "widget":
        recipe["widgets"] = [plugin]
    elif kind == "wallpaper":
        recipe["wallpaper"] = f"data/{folder}/{name}"
    else:
        recipe.update(apply="apply.sh", watch=watch)
        draft.scripts["apply.sh"] = head + apply
    manifest["managed"] = recipe
    manifest.setdefault("icon", backend.CATEGORIES[backend.KINDS[kind]["category"]][1])
    if kind == "splash" and (src / "contents/previews/splash.png").is_file():
        manifest["icon"] = name + "/contents/previews/splash.png"
    if kind == "wallpaper":
        image = name + "/contents/screenshot.png" if src.is_dir() else name
        if src.is_file() or (src / "contents/screenshot.png").is_file():
            manifest.update(icon=image, previews=[{"path": image, "label": manifest["name"]}])


def prepare(login, items, kind, source_path, name, description, version, *, required=(), optional=(), preview=""):
    if kind not in backend.KINDS:
        raise StoreError(f"Unknown kind {kind}")
    if not name.strip() or "\n" in name or not re.fullmatch(r"[A-Za-z0-9-]+", login):
        raise StoreError("Choose a name and a valid publisher.")
    index = {i["id"]: i for i in items}
    category = backend.KINDS[kind]["category"]
    key = f"@{login}/{category}/{backend._slug(name)}"
    existing = index.get(key)
    previous, manifest = "", {}
    if existing and not existing["removed"]:
        if existing.get("invalid") or existing["isPack"] != (kind == "theme-pack"):
            raise StoreError("An incompatible item already has this ID. Choose another name.")
        previous = existing["tree"]
        manifest = json.loads(backend._git("--git-dir", str(backend.MIRROR), "show", previous + ":store.json"))
    manifest.update(name=name.strip(), description=description.strip(),
                    version=version.strip() or manifest.get("version", "1.0"),
                    author=manifest.get("author", login))
    draft = Draft(key, manifest, previous)
    if kind == "theme-pack":
        _theme(draft, required, optional, preview)
    else:
        _component(draft, kind, source_path)
    meta = metadata(manifest, key)
    index[key] = {**meta, "version": str(manifest["version"])}
    resolve(index, [key], {}, {}, check_system=False, check_installed=False, publishing=True)
    return draft


def submit(kind, source_path, name, description, version, log, **options):
    gh = backend.github_status()
    if not gh["ready"]:
        raise StoreError(gh["message"])
    items = backend.catalog()
    if any(item["offline"] for item in items):
        raise StoreError("Reconnect and refresh the catalog before publishing.")
    draft = prepare(gh["login"], items, kind, source_path, name, description, version, **options)
    with tempfile.TemporaryDirectory(prefix="setup-store-release-") as temp:
        staging = Path(temp) / "item"
        draft.write(staging)
        _upload(draft, staging, gh["login"], log)
    return draft.key


def _upload(draft, staging, login, log):
    """Only the selected item can be staged. A concurrent release must be reviewed again."""
    work = backend.WORK
    git = backend._git
    def run(*args, **kwargs):
        return git(*args, cwd=work, **kwargs)
    if (work / ".git").exists() and run("status", "--porcelain").strip():
        raise StoreError(f"Save local changes in the publisher working copy before publishing: {work}")
    backend._run(["gh", "auth", "setup-git"], log)
    if not (work / ".git").exists():
        work.parent.mkdir(parents=True, exist_ok=True)
        git("clone", "--quiet", "--filter=blob:none", backend.repo_url(), str(work), log=log)
    run("remote", "set-url", "origin", backend.repo_url())
    run("fetch", "--quiet", "--prune", "origin", log=log)
    branch = f"user/{login}"
    if run("ls-remote", "--heads", "origin", branch).strip():
        run("checkout", "--quiet", "-B", branch, f"origin/{branch}", log=log)
    else:
        run("checkout", "--quiet", "--detach", "origin/main")
        run("branch", "-D", branch, check=False)
        run("switch", "--quiet", "--orphan", branch, log=log)

    item_path = draft.key.split("/", 1)[1]
    relative = "items/" + item_path
    dest = work / relative
    if dest.resolve() != work.resolve() / relative:
        raise StoreError("Refusing to publish over a symlink.")
    previous = run("rev-parse", "--verify", f"HEAD:{relative}", check=False).strip()
    if previous != draft.previous:
        raise StoreError("This item changed while publishing. Refresh and review it again.")
    if previous and not draft.files and draft.manifest.get("kind") == "theme-pack":
        # Updating a bundle without choosing another image keeps its existing previews.
        shutil.copytree(dest, staging, dirs_exist_ok=True, symlinks=True,
                        ignore=lambda path, names: ["store.json"] if Path(path) == dest else [])
    replace(dest, staging)
    run("add", "-A", "--", relative)
    if not run("status", "--porcelain", "--", relative).strip():
        log("Nothing changed. This exact version is already published.")
        return
    verb = "Update" if previous else "Add"
    title = f"{verb} {item_path}: {draft.manifest['name']}"
    run("-c", f"user.name={login}", "-c", f"user.email={login}@users.noreply.github.com",
        "commit", "--quiet", "-m", title, "--", relative, log=log)
    run("push", "origin", f"HEAD:refs/heads/{branch}", log=log)
    log(f"✓ Published to {branch}. Everyone sees it on their next refresh.")

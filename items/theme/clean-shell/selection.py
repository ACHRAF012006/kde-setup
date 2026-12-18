"""Switch only the Clean Shell roles the user selected, preserving prior choices."""
import json
import os
from pathlib import Path
import subprocess
import sys
from tempfile import NamedTemporaryFile

STYLE = "org.achref.cleanshell"
STATE = Path(os.getenv("XDG_STATE_HOME") or Path.home() / ".local/state") / "setup-store/clean-shell.json"
DATA = Path(os.getenv("XDG_DATA_HOME") or Path.home() / ".local/share")
KEYS = {
    "style": ("plasmarc", "Theme", "name"),
    "switcher": ("kwinrc", "TabBox", "LayoutName"),
    "alternative": ("kwinrc", "TabBoxAlternative", "LayoutName"),
}


def run(*args):
    return subprocess.run(args, check=True, text=True, stdout=subprocess.PIPE, timeout=15).stdout.strip()


def key_args(role):
    file, group, key = KEYS[role]
    return ["--file", file, "--group", group, "--key", key]


def current():
    return {role: run("kreadconfig6", *key_args(role)) for role in KEYS}


def available(role, name):
    if not name or Path(name).name != name or name.startswith(("-", ".")):
        return False
    folder = "plasma/desktoptheme" if role == "style" else "kwin/tabbox"
    dirs = (os.getenv("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":")
    return any((Path(base) / folder / name).is_dir() for base in [DATA, *dirs] if base)


def select(values):
    changed = False
    for role, value in values.items():
        if role == "style":
            run("plasma-apply-desktoptheme", value or "default")
            if value:
                continue
        else:
            changed = True
        run("kwriteconfig6", "--notify", *key_args(role), value or "--delete")
    if changed:
        run("qdbus6", "org.kde.KWin", "/KWin", "reconfigure")


def configure(options):
    before = current()
    fallback = STATE.with_name("clean-desktop.json")
    source = STATE if STATE.exists() else fallback
    saved = json.loads(source.read_text()) if source.exists() else {}
    changes = {}
    for role, enabled in options.items():
        if role not in KEYS or type(enabled) is not bool:
            raise ValueError("Invalid Clean Shell option")
        if enabled == (before[role] == STYLE):
            continue
        if enabled:
            if not available(role, STYLE):
                raise ValueError("Install Clean Shell before enabling it.")
            saved[role] = before[role]
            changes[role] = STYLE
        else:
            old = saved.get(role, "")
            changes[role] = old if old != STYLE and available(role, old) else ""
    if not changes:
        return
    STATE.parent.mkdir(parents=True, exist_ok=True)
    with NamedTemporaryFile("w", dir=STATE.parent, delete=False) as out:
        json.dump({role: saved.get(role, "") for role in KEYS}, out)
    Path(out.name).replace(STATE)
    try:
        select(changes)
        after = current()
        if any((after[k] == STYLE) != enabled for k, enabled in options.items()):
            raise RuntimeError("Plasma did not accept the selection. Clean Shell was kept.")
    except Exception:
        select({role: before[role] for role in changes})
        raise


if __name__ == "__main__":
    try:
        configure(json.loads(Path(sys.argv[1]).read_text()))
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as exc:
        sys.exit(str(exc))

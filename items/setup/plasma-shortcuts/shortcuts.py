"""Apply six Plasma shortcuts through the current user's KGlobalAccel service."""
import json
import os
from pathlib import Path
import sys

import dbus

home = Path.home()
state = Path(os.getenv("XDG_STATE_HOME", home / ".local/state")) / "kde-setup/plasma-shortcuts/before.json"
link = Path(os.getenv("XDG_DATA_HOME", home / ".local/share")) / "kglobalaccel/firefox.desktop"
firefox = Path("/usr/share/applications/firefox.desktop")
actions = [
    ["plasmashell", "next activity", "plasmashell", "Walk through activities"],
    ["plasmashell", "manage activities", "plasmashell", "Show Activity Switcher"],
    ["kwin", "Overview", "KWin", "Toggle Overview"],
    ["org.kde.konsole.desktop", "_launch", "Konsole", "Konsole"],
    ["kwin", "Window Close", "KWin", "Close Window"],
    ["firefox.desktop", "new-window", "Firefox", "New Window"],
]
# Qt::MetaModifier, Qt::AltModifier and the logical letter key.
primary = [0x10000000 | ord(letter) for letter in "AQW"]
secondary = [key | 0x08000000 for key in primary]


def bindings(before):
    result = []
    for i, keys in enumerate(before):
        old, new = (primary[i], secondary[i]) if i < 3 else (None, primary[i-3])
        result.append(sorted({k for k in keys if k != old} | {new}))
    return result


def read(bus):
    return [sorted(map(int, bus.shortcut(action))) for action in actions]


def apply(bus, target):
    current = read(bus)
    if current == target:
        return
    for i, keys in enumerate(target):
        for key in set(keys) - set(current[i]):
            for entry in bus.getGlobalShortcutsByKey(key):
                owner = [entry[2], entry[0]]
                if not any(a[:2] == owner and key in current[j] and key not in target[j]
                           for j, a in enumerate(actions)):
                    raise RuntimeError(f"Shortcut conflict with {owner}")
    # Release keys before reassigning them. Reverse the order when restoring.
    def write(rows):
        now = read(bus)
        common = [[k for k in keys if k in rows[i]] for i, keys in enumerate(now)]
        for stage in (common, rows):
            for i, keys in enumerate(stage):
                if keys != now[i]:
                    bus.setForeignShortcut(actions[i], dbus.Array(keys, signature="i"))
                    now[i] = keys
        if read(bus) != rows:
            raise RuntimeError("Plasma did not accept all shortcuts")

    try:
        write(target)
    except Exception:
        write(current)
        raise


def main(mode):
    if mode == "uninstall" and not state.exists():
        return
    bus = dbus.Interface(dbus.SessionBus().get_object("org.kde.kglobalaccel", "/kglobalaccel"),
                         "org.kde.KGlobalAccel")
    if mode == "check":
        for action, keys in zip(actions, read(bus)):
            print(action[1], [hex(key) for key in keys])
        if read(bus) != bindings(read(bus)):
            raise SystemExit("Some bindings are missing")
        return
    if mode == "install":
        if not firefox.exists() or "Desktop Action new-window" not in firefox.read_text():
            raise SystemExit("Install Firefox with its new-window desktop action first")
        if not Path("/usr/share/applications/org.kde.konsole.desktop").exists():
            raise SystemExit("Install Konsole first")
        if os.path.lexists(link) and link.resolve() != firefox:
            raise SystemExit(f"Existing Firefox launcher differs at {link}")
    fresh = not state.exists()
    if state.exists():
        saved = json.loads(state.read_text())
        if read(bus) not in (saved["keys"], bindings(saved["keys"])):
            raise SystemExit(f"Bindings changed since installation. Review {state} before continuing.")
    else:
        saved = {"keys": read(bus), "created_link": not os.path.lexists(link)}
        state.parent.mkdir(parents=True, exist_ok=True)
        with state.open("x") as out:
            json.dump(saved, out, indent=2)
    if mode == "install":
        if not os.path.lexists(link):
            link.parent.mkdir(parents=True, exist_ok=True)
            link.symlink_to(firefox)
        try:
            bus.doRegister(actions[-1])
            apply(bus, bindings(saved["keys"]))
        except Exception:
            if fresh and read(bus) == saved["keys"]:
                cleanup(saved)
            raise
    else:
        apply(bus, saved["keys"])
        cleanup(saved)


def cleanup(saved):
    if saved["created_link"] and link.is_symlink() and link.readlink() == firefox:
        link.unlink()
    state.unlink()


if __name__ == "__main__":
    if sys.argv[1:] not in (["install"], ["uninstall"], ["check"]):
        raise SystemExit("Use install, uninstall or check")
    main(sys.argv[1])

"""Keep shortcuts reversible across repeated installs and local customization."""
import json
from pathlib import Path
import sys

import dbus

actions = {0x10000054: ("FiveToggle", {"Edit Tiles"}),
           0x12000046: ("FiveFloat", set())}
for index, direction in enumerate(("Left", "Up", "Right", "Down")):
    key = 0x11000012 + index
    tile = {"Up": "Top", "Down": "Bottom"}.get(direction, direction)
    actions[key] = ("FiveFocus" + direction, {
        "Window Quick Tile " + tile, "KZones: Move active window " + direction.lower()})
    screen = {"Left": "Previous", "Right": "Next"}.get(direction)
    actions[key + 0x02000000] = ("FiveSwap" + direction,
        {"Window to " + screen + " Screen"} if screen else set())


def apply(bus, path, install):
    state = json.loads(path.read_text()) if path.exists() else {"saved": {}, "owned": []}
    saved = state["saved"]
    if install:
        # Check the complete set before changing any assignment.
        for key, (name, expected) in actions.items():
            owners = bus.getGlobalShortcutsByKey(key)
            current = [str(e[0]) for e in owners]
            for e in owners:
                owner, label, component, display = map(str, e[:4])
                if component != "kwin" or owner not in expected | {name}:
                    raise SystemExit(f"Shortcut already used by {component}: {label}")
                if owner != name and owner not in saved:
                    action = [component, owner, display, label]
                    saved[owner] = [action, list(map(int, bus.shortcut(action))), key]
            if name not in current and name not in state["owned"]:
                state["owned"].append(name)
        path.write_text(json.dumps(state))
    else:
        for name in state["owned"]:
            bus.unregister("kwin", name)
    for action, before, key in saved.values():
        after = [k for k in before if k != key]
        current = list(map(int, bus.shortcut(action)))
        if current == (before if install else after):
            bus.setForeignShortcut(action, dbus.Array(after if install else before, signature="i"))
    if not install:
        path.unlink(missing_ok=True)


if __name__ == "__main__":
    service = dbus.SessionBus().get_object("org.kde.kglobalaccel", "/kglobalaccel")
    apply(dbus.Interface(service, "org.kde.KGlobalAccel"),
          Path(sys.argv[2]) / "shortcuts.json", sys.argv[1] == "install")

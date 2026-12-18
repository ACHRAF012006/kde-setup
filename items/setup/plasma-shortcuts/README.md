# Plasma Shortcuts

Use this item on Plasma 6 with Konsole, Firefox and Python's dbus module (Arch package `python-dbus`). Win means Meta. The letters follow the active layout, including French AZERTY.

| Key | Action | Plasma component and action ID |
|---|---|---|
| Win+A | Open Konsole | `org.kde.konsole.desktop` → `_launch` |
| Win+Q | Ask the active window to close | `kwin` → `Window Close` |
| Win+W | Open a new Firefox window | `firefox.desktop` → `new-window` |
| Win+Alt+A | Cycle to the next Activity | `plasmashell` → `next activity` |
| Win+Alt+Q | Show the Activity switcher | `plasmashell` → `manage activities` |
| Win+Alt+W | Toggle Overview | `kwin` → `Overview` |

## Install and verify

Install in Setup Store or run `./install.sh` in your Plasma session as your desktop user. The installer moves the three previous actions first and preserves other bindings, including Alt+F4 and Ctrl+Alt+T when present. It checks for unrelated owners before changing keys. If a conflict is reported, review that action in System Settings → Keyboard → Shortcuts.

Firefox must provide the new-window action in `/usr/share/applications/firefox.desktop`. The installer links it into the user's kglobalaccel directory if missing. It registers the action and updates six bindings through KGlobalAccel on the session bus. Plasma persists them in `~/.config/kglobalshortcutsrc`.

Run `python3 shortcuts.py check` to read the live assignments. Press Win+W with Firefox already open and look for a second window. Open Konsole with Win+A and use Win+Q on the empty test window. Try Overview and the Activity switcher. Cycling requires more than one Activity to show a change. Virtual desktops are independent.

## Undo and maintenance

Uninstall through the Store or run `./uninstall.sh`. The first install records the six previous key lists and launcher ownership in `~/.local/state/kde-setup/plasma-shortcuts/before.json` (respects XDG_STATE_HOME). Uninstall restores those lists and removes only a link the item created. If someone edited the six actions afterward, compare the saved lists with the live check before restoring manually. A reinstall on an already customized desktop records that existing setup as its baseline.

Run `python3 -B test_shortcuts.py` for offline tests with a simulated registry. For a new distribution check the desktop filenames and action IDs before changing the mapping.

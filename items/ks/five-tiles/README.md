# Five Tiles

Requires Plasma 6, Python 3, python-dbus and the KDE 6 command-line tools. The script arranges resizable windows below the panel on each desktop and display. Desktop creation works independently of On-demand Desktops.

| Windows | Layout |
|---|---|
| 1 | Fill the work area |
| 2 | Equal halves |
| 3 | First window in the wide center column |
| 4 | Equal quarters |
| 5 | Center window with two stacked tiles on either side |
| 6 | Start another desktop |

Drag a tiled window onto another tile to swap. Minimized windows release space. Dialogs and windows that cannot fit may float. Overflow desktops can remain after you close their windows.

| Shortcut | Action |
|---|---|
| Win + arrow | Focus a neighboring tile |
| Win + Shift + arrow | Swap neighboring tiles |
| Win + Shift + F | Toggle floating for the active window |
| Win + T | Pause or resume tiling for the session |

Installation replaces default quick tiling, KZones direction keys, tile editor and monitor movement bindings where they overlap. Other conflicts stop installation. Pause tiling before using manual layouts. Removal restores saved bindings if still unchanged. Log in again if KWin has cached the previous version.

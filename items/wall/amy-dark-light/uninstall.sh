#!/usr/bin/env bash
set -uo pipefail
dest="$HOME/.local/share/wallpapers/Amy-Dark and Light-Wallpaper"
# if it's on the desktop, switch to Plasma's default first so the desktop isn't left blank
current=$(qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript \
    'var d = desktops()[0]; d.currentConfigGroup = ["Wallpaper", "org.kde.image", "General"]; print(d.readConfig("Image"));' 2>/dev/null || true)
if [[ "$current" == *"Amy-Dark and Light-Wallpaper"* && -d /usr/share/wallpapers/Next ]]; then
    plasma-apply-wallpaperimage /usr/share/wallpapers/Next >/dev/null 2>&1 || true
fi
rm -rf "$dest"

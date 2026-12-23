#!/usr/bin/env bash
set -euo pipefail
dest="${XDG_DATA_HOME:-$HOME/.local/share}/plasma/wallpapers/org.milifid.loopingvideo"
if qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript 'print(desktops().some(d => d.wallpaperPlugin === "org.milifid.loopingvideo"))' | grep -qx true; then
    echo "Choose a different desktop wallpaper before removing Looping Video." >&2
    exit 1
fi
rm -f -- "$dest/metadata.json" "$dest/contents/config/main.xml" "$dest/contents/ui/"{main,config}.qml
rmdir -- "$dest/contents/"{ui,config} "$dest/contents" "$dest" 2>/dev/null || true

#!/usr/bin/env bash
# Prints the picture on your desktop (the largest one of a wallpaper package), or nothing.
img=$(qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript \
    'var d = desktops()[0]; d.currentConfigGroup = ["Wallpaper", "org.kde.image", "General"]; print(d.readConfig("Image"));' 2>/dev/null || true)
img="${img#file://}"; img="${img%/}"
if [[ -n "$img" && -d "$img" ]]; then
    ls -S "$img"/contents/images_dark/* "$img"/contents/images/* 2>/dev/null | head -1 || true
elif [[ -n "$img" && -f "$img" ]]; then
    echo "$img"
fi

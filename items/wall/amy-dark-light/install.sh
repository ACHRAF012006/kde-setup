#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
dest="$HOME/.local/share/wallpapers/Amy-Dark and Light-Wallpaper"
rm -rf "$dest"; mkdir -p "$(dirname "$dest")"; cp -r wallpaper "$dest"
plasma-apply-wallpaperimage "$dest"

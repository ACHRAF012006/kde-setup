#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
dest="${XDG_DATA_HOME:-$HOME/.local/share}/plasma/wallpapers/org.milifid.loopingvideo"
mkdir -p "$dest"
cp -R plugin/. "$dest/"
echo "Open Desktop and Wallpaper settings, select Looping Video and choose your MP4."

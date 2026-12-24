#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
python3 -B package.py install
echo "Choose Sunbeam Live under Desktop and Wallpaper → Wallpaper type."

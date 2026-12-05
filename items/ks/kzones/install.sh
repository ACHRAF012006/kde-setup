#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
dest="$HOME/.local/share/kwin/scripts/kzones"
rm -rf "$dest"; mkdir -p "$(dirname "$dest")"; cp -r kzones "$dest"
kwriteconfig6 --file kwinrc --group Plugins --key kzonesEnabled true
qdbus6 org.kde.KWin /KWin reconfigure 2>/dev/null || true

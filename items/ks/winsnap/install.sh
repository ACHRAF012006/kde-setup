#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
dest="$HOME/.local/share/kwin/scripts/winsnap"
rm -rf "$dest"; mkdir -p "$(dirname "$dest")"; cp -r winsnap "$dest"
kwriteconfig6 --file kwinrc --group Plugins --key winsnapEnabled true
qdbus6 org.kde.KWin /KWin reconfigure 2>/dev/null || true
echo "Snap Layouts installed. Settings: System Settings > Window Management > KWin Scripts."

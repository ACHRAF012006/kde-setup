#!/usr/bin/env bash
set -euo pipefail
kwriteconfig6 --file kwinrc --group Plugins --key kzonesEnabled false
qdbus6 org.kde.KWin /KWin reconfigure 2>/dev/null || true
rm -rf "$HOME/.local/share/kwin/scripts/kzones"
kwriteconfig6 --file kwinrc --group Plugins --key kzonesEnabled --delete

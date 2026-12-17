#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
dest="$HOME/.local/share/kwin/scripts/kzones"
rm -rf "$dest"; mkdir -p "$(dirname "$dest")"; cp -r kzones "$dest"
if [[ -f "${STORE_CUSTOM_FILE:-}" ]]; then
    bash configure.sh "$STORE_CUSTOM_FILE"
fi
kwriteconfig6 --file kwinrc --group Plugins --key kzonesEnabled true
qdbus6 org.kde.KWin /KWin reconfigure 2>/dev/null || true

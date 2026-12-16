#!/usr/bin/env bash
set -euo pipefail
motion=balanced
if [[ -f "${STORE_CUSTOM_FILE:-}" ]]; then
    motion=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("motion","balanced"))' "$STORE_CUSTOM_FILE")
fi
case "$motion" in
    balanced) factor=0.75; expressive=true ;;
    calm) factor=0.25; expressive=false ;;
    *) echo "Choose balanced or calm." >&2; exit 2 ;;
esac
kwriteconfig6 --file kdeglobals --group KDE --key AnimationDurationFactor "$factor"
kwriteconfig6 --file kwinrc --group Plugins --key wobblywindowsEnabled "$expressive"
kwriteconfig6 --file kwinrc --group Plugins --key magiclampEnabled "$expressive"
kwriteconfig6 --file kwinrc --group Plugins --key squashEnabled false
"$HOME/.local/bin/setup-store-clean-sync"
qdbus6 org.kde.KWin /KWin reconfigure >/dev/null 2>&1 || true

#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
dest="$HOME/.local/share/kwin/effects/snapwobble"
qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.unloadEffect snapwobble >/dev/null 2>&1 || true
rm -rf "$dest"; mkdir -p "$(dirname "$dest")"; cp -r snapwobble "$dest"
kwriteconfig6 --file kwinrc --group Plugins --key snapwobbleEnabled true
qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.loadEffect snapwobble >/dev/null 2>&1 || true
echo "Snap Transition installed."

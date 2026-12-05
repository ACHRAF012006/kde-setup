#!/usr/bin/env bash
set -euo pipefail
qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.unloadEffect snapwobble >/dev/null 2>&1 || true
kwriteconfig6 --file kwinrc --group Plugins --key snapwobbleEnabled --delete
rm -rf "$HOME/.local/share/kwin/effects/snapwobble"

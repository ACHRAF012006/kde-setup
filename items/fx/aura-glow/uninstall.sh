#!/usr/bin/env bash
set -euo pipefail
id=kwin6_effect_aura_glow
qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.unloadEffect $id >/dev/null 2>&1 || true
kwriteconfig6 --file kwinrc --group Plugins --key ${id}Enabled --delete
rm -rf "$HOME/.local/share/kwin/effects/$id"
# back to KDE's default open/close animation
kwriteconfig6 --file kwinrc --group Plugins --key scaleEnabled --delete
qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.loadEffect scale >/dev/null 2>&1 || true
echo "Aura Glow removed."

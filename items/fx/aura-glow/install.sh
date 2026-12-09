#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
id=kwin6_effect_aura_glow
dest="$HOME/.local/share/kwin/effects/$id"
qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.unloadEffect $id >/dev/null 2>&1 || true
rm -rf "$dest"; mkdir -p "$(dirname "$dest")"; cp -r $id "$dest"
# only one open/close animation at a time
for p in scale glide fade; do
  kwriteconfig6 --file kwinrc --group Plugins --key "${p}Enabled" false
  qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.unloadEffect $p >/dev/null 2>&1 || true
done
kwriteconfig6 --file kwinrc --group Plugins --key ${id}Enabled true
qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.loadEffect $id >/dev/null 2>&1 || true
echo "Aura Glow installed: open a window to see it."

#!/usr/bin/env bash
set -euo pipefail
bash "$(dirname "$0")/restart-dashboard.sh" stop
bash "$(dirname "$0")/quiet-volume.sh" uninstall
qdbus6 org.kde.KWin /Scripting unloadScript achref-notch-fullscreen >/dev/null 2>&1 || true
qdbus6 org.kde.KWin /Scripting unloadScript achref-notch-shortcut >/dev/null 2>&1 || true
rm -f "$HOME/.config/autostart/achref-dashboard.desktop"
rm -rf "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/achref-dashboard"

# Plasma's on-screen display back
rule=achref-hide-plasma-osd
kwriteconfig6 --file kwinrulesrc --group "$rule" --delete-group 2>/dev/null || \
    sed -i "/^\[$rule\]/,/^\[/{/^\[$rule\]/d;/^\[/!d}" "$HOME/.config/kwinrulesrc"
rules=$(kreadconfig6 --file kwinrulesrc --group General --key rules | tr ',' '\n' | grep -vx "$rule" | paste -sd, -)
kwriteconfig6 --file kwinrulesrc --group General --key rules "$rules"
kwriteconfig6 --file kwinrulesrc --group General --key count "$(tr ',' '\n' <<<"$rules" | grep -c . || true)"
qdbus6 org.kde.KWin /KWin reconfigure >/dev/null 2>&1 || true

echo "Top Dashboard removed."

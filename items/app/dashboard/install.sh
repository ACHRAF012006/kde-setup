#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
dest="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/achref-dashboard"
mkdir -p "$dest"
# keep the user's own config.json (weather city) on updates
[[ -f "$dest/config.json" ]] && cp "$dest/config.json" /tmp/achref-dashboard-config.$$
rm -f "$dest"/*.qml
cp achref-dashboard/* "$dest/"
[[ -f /tmp/achref-dashboard-config.$$ ]] && mv /tmp/achref-dashboard-config.$$ "$dest/config.json"

mkdir -p "$HOME/.config/autostart"
cat > "$HOME/.config/autostart/achref-dashboard.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Top Notch Dashboard
Comment=Hover the notch at the top centre of the screen
Exec=qs -c achref-dashboard
Icon=view-app-grid-symbolic
X-KDE-autostart-phase=2
DESKTOP

# the notch shows volume / Bluetooth / Wi-Fi pop-ups: turn off Plasma's so there aren't two
kwriteconfig6 --file plasmarc --group OSD --key Enabled false

# (re)start it now
qs -c achref-dashboard kill >/dev/null 2>&1 || true
setsid -f qs -c achref-dashboard >/dev/null 2>&1 < /dev/null
echo "Top Notch Dashboard is running: hover the notch at the top centre of your screen."
echo "Keyboard shortcut (optional): System Settings > Keyboard > Shortcuts > Add New > Command:"
echo "  qs -c achref-dashboard ipc call dashboard toggle"

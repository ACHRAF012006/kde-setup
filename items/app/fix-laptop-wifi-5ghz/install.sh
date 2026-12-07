#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
install -Dm755 fix-laptop-wifi-5ghz.sh "$HOME/.local/bin/fix-laptop-wifi-5ghz"
mkdir -p "$HOME/.local/share/applications"
cat > "$HOME/.local/share/applications/fix-laptop-wifi-5ghz.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Fix Laptop Wi-Fi 5 GHz
Comment=Show blocked 5 GHz Wi-Fi channels and change the Wi-Fi country
Exec=env FIX_WIFI_PAUSE=1 $HOME/.local/bin/fix-laptop-wifi-5ghz
Icon=network-wireless
Terminal=true
Categories=System;Network;
DESKTOP
update-desktop-database "$HOME/.local/share/applications" 2>/dev/null || true
echo "Installed. Open 'Fix Laptop Wi-Fi 5 GHz' from the app menu, or run: fix-laptop-wifi-5ghz"

#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
id=org.achrefa.hotspot
if kpackagetool6 -t Plasma/Applet -l 2>/dev/null | grep -qx "$id"; then
  kpackagetool6 -t Plasma/Applet -u package
else
  kpackagetool6 -t Plasma/Applet -i package
fi
echo "Wi-Fi Hotspot installed."
echo "1. Restart the panel (systemctl --user restart plasma-plasmashell) or log out and in."
echo "2. Right-click the tray arrow > Configure System Tray > Entries > Wi-Fi Hotspot > Always shown."
echo "3. Click the icon, then Finish Setup (asks for your password once), and choose a name and password."

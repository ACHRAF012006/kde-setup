#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
source tray-host/tray-item.sh

install_plasmoid plasmoid/org.achref.brightness.tray
bash tray-host/install-page.sh add brightness page
tray_swap "org.kde.plasma.brightness=org.achref.brightness.tray"
echo "Brightness installed: click the brightness icon in the system tray (on a desktop it may be in the hidden part)."

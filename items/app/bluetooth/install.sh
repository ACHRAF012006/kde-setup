#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
source tray-host/tray-item.sh

install_plasmoid plasmoid/org.achref.bluetooth.tray
bash tray-host/install-page.sh add bluetooth page
tray_swap "org.kde.plasma.bluetooth=org.achref.bluetooth.tray"
echo "Bluetooth installed: click the Bluetooth icon in the system tray (it hides when there is no adapter)."

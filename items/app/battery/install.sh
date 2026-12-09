#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
source tray-host/tray-item.sh

install_plasmoid plasmoid/org.achref.battery.tray
bash tray-host/install-page.sh add battery page
tray_swap "org.kde.plasma.battery=org.achref.battery.tray"
echo "Battery installed: click the battery icon in the system tray (on a desktop it may be in the hidden part)."

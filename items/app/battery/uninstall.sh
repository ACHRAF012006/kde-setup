#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
source tray-host/tray-item.sh

bash tray-host/install-page.sh remove battery
tray_swap "org.achref.battery.tray=org.kde.plasma.battery"
remove_plasmoid org.achref.battery.tray
echo "Battery removed: Plasma's own icon is back in the tray."

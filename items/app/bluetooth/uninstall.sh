#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
source tray-host/tray-item.sh

bash tray-host/install-page.sh remove bluetooth
tray_swap "org.achref.bluetooth.tray=org.kde.plasma.bluetooth"
remove_plasmoid org.achref.bluetooth.tray
echo "Bluetooth removed: Plasma's own icon is back in the tray."

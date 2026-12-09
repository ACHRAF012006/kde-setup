#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
source tray-host/tray-item.sh

bash tray-host/install-page.sh remove brightness
tray_swap "org.achref.brightness.tray=org.kde.plasma.brightness"
remove_plasmoid org.achref.brightness.tray
echo "Brightness removed: Plasma's own icon is back in the tray."

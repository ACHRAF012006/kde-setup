#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
source tray-host/tray-item.sh

bash tray-host/install-page.sh remove network
tray_swap "org.achref.networkpanel.tray=org.kde.plasma.networkmanagement"
remove_plasmoid org.achref.networkpanel.tray
drop_old_config achref-network
echo "Network removed: Plasma's own icon is back in the tray."

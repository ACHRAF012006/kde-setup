#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
source tray-host/tray-item.sh

install_plasmoid plasmoid/org.achref.networkpanel.tray
# from older versions: its own panel program, and the icon that came with the dashboard
drop_old_config achref-network
remove_plasmoid org.achref.dashboard.network
bash tray-host/install-page.sh add network page
tray_swap "org.kde.plasma.networkmanagement=org.achref.networkpanel.tray" "org.achref.dashboard.network=org.achref.networkpanel.tray"
echo "Network installed: click its icon in the system tray."

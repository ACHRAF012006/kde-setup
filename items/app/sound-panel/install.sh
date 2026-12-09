#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
source tray-host/tray-item.sh

install_plasmoid plasmoid/org.achref.soundpanel.tray
# from older versions: its own panel program, and the icon that came with the dashboard
drop_old_config achref-sound
remove_plasmoid org.achref.dashboard.volume
bash tray-host/install-page.sh add sound page
tray_swap "org.kde.plasma.volume=org.achref.soundpanel.tray" "org.achref.dashboard.volume=org.achref.soundpanel.tray"
echo "Sound Mixer installed: click its icon in the system tray."

#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
source tray-host/tray-item.sh

install_plasmoid plasmoid/org.achref.mediaplayer.tray
bash tray-host/install-page.sh add media_player page
tray_swap "org.kde.plasma.mediacontroller=org.achref.mediaplayer.tray"

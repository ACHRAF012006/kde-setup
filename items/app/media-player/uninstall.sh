#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
source tray-host/tray-item.sh

bash tray-host/install-page.sh remove media_player
tray_swap "org.achref.mediaplayer.tray=org.kde.plasma.mediacontroller"
remove_plasmoid org.achref.mediaplayer.tray

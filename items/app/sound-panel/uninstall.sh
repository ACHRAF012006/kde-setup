#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
source tray-host/tray-item.sh

bash tray-host/install-page.sh remove sound
tray_swap "org.achref.soundpanel.tray=org.kde.plasma.volume"
remove_plasmoid org.achref.soundpanel.tray
drop_old_config achref-sound
echo "Sound Mixer removed: Plasma's own icon is back in the tray."

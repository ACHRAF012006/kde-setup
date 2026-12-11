#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
source tray-host/tray-item.sh

install_plasmoid plasmoid/org.achref.focus-timer.tray
bash tray-host/install-page.sh add focus_timer page
echo "Focus Timer installed. Enable it in Plasma's System Tray settings if it is hidden."

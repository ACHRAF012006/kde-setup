#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
source tray-host/tray-item.sh

bash tray-host/install-page.sh remove focus_timer
remove_plasmoid org.achref.focus-timer.tray
echo "Focus Timer removed."

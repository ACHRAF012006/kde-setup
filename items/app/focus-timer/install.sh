#!/usr/bin/env bash
set -euo pipefail
config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
lifecycle="$config_home/quickshell/achref-dashboard/restart-dashboard.sh"
if [[ ! -f "$lifecycle" ]]; then
    echo "Update Notch to version 1.14.1 or later before installing Timer." >&2
    exit 1
fi
mkdir -p "$config_home/kde-setup"
touch "$config_home/kde-setup/focus-timer.enabled"
bash "$lifecycle" refresh-timer
echo "Timer installed. Hover over the notch and open Timer."

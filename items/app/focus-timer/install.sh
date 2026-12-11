#!/usr/bin/env bash
set -euo pipefail
config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
if [[ ! -f "$config_home/quickshell/achref-dashboard/FocusTimer.qml" ]]; then
    echo "Update Notch to version 1.12 or later before installing Focus Timer." >&2
    exit 1
fi
mkdir -p "$config_home/kde-setup"
touch "$config_home/kde-setup/focus-timer.enabled"
qs -c achref-dashboard kill >/dev/null 2>&1 || true
setsid -f qs -c achref-dashboard >/dev/null 2>&1 < /dev/null
echo "Focus Timer installed. Hover over the notch and open Focus."

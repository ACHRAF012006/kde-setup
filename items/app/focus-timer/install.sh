#!/usr/bin/env bash
set -euo pipefail
config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
if ! grep -q "function refreshAvailability" "$config_home/quickshell/achref-dashboard/FocusTimer.qml" 2>/dev/null; then
    echo "Update Notch to version 1.13 or later before installing Timer." >&2
    exit 1
fi
mkdir -p "$config_home/kde-setup"
touch "$config_home/kde-setup/focus-timer.enabled"
if ! qs -c achref-dashboard ipc call timer refresh >/dev/null 2>&1; then
    qs -d -n -c achref-dashboard
fi
echo "Timer installed. Hover over the notch and open Timer."

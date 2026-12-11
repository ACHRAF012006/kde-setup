#!/usr/bin/env bash
set -euo pipefail
config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
qs -c achref-dashboard kill >/dev/null 2>&1 || true
for file in focus-timer.enabled focus-timer.json; do
    path="$config_home/kde-setup/$file"
    if [[ -f "$path" ]]; then unlink "$path"; fi
done
if [[ -f "$config_home/quickshell/achref-dashboard/shell.qml" ]]; then
    setsid -f qs -c achref-dashboard >/dev/null 2>&1 < /dev/null
fi
echo "Focus Timer removed from the Notch."

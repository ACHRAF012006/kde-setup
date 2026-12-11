#!/usr/bin/env bash
set -euo pipefail
config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
for file in focus-timer.enabled focus-timer.json; do
    path="$config_home/kde-setup/$file"
    if [[ -f "$path" ]]; then unlink "$path"; fi
done
qs -c achref-dashboard ipc call timer refresh >/dev/null 2>&1 || true
echo "Timer removed from the Notch."

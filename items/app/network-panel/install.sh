#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
source tray-host/tray-item.sh

# The Store handles these dependencies before invoking this script.
if command -v pacman >/dev/null; then
    missing=()
    for package in prison qt6-multimedia; do
        pacman -Q "$package" >/dev/null 2>&1 || missing+=("$package")
    done
    if (( ${#missing[@]} )); then
        if [[ -n "${WAYLAND_DISPLAY:-}${DISPLAY:-}" ]]; then
            pkexec pacman -S --needed "${missing[@]}"
        else
            sudo pacman -S --needed "${missing[@]}"
        fi
    fi
fi

install_plasmoid plasmoid/org.achref.networkpanel.tray
# from older versions: its own panel program, and the icon that came with the dashboard
drop_old_config achref-network
remove_plasmoid org.achref.dashboard.network
bash tray-host/install-page.sh add network page
tray_swap "org.kde.plasma.networkmanagement=org.achref.networkpanel.tray" "org.achref.dashboard.network=org.achref.networkpanel.tray"
echo "Network installed: click its icon in the system tray."

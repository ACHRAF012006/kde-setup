#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ -f /etc/systemd/system/wifi-regdom.service || -f /etc/modprobe.d/wifi-regdom.conf ]]; then
    root=pkexec
    [[ -z "${WAYLAND_DISPLAY:-}${DISPLAY:-}" ]] && root=sudo
    echo "Putting the Wi-Fi country back to the default (asks for your password)…"
    "$root" bash "$PWD/root-apply.sh" --reset || true
fi
rm -f "$HOME/.local/bin/fix-laptop-wifi-5ghz" "$HOME/.local/share/applications/fix-laptop-wifi-5ghz.desktop"
rm -rf "$HOME/.local/share/fix-laptop-wifi-5ghz"
update-desktop-database "$HOME/.local/share/applications" 2>/dev/null || true
echo "Removed."

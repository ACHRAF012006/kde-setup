#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
rm -rf "$HOME/.local/share/plasma/shells/org.achref.notchlock"
rm -f "$HOME/.config/systemd/user/plasma-kwin_wayland.service.d/achref-notchlock.conf"
rmdir "$HOME/.config/systemd/user/plasma-kwin_wayland.service.d" 2>/dev/null || true
systemctl --user daemon-reload || true
root=pkexec
[[ -z "${WAYLAND_DISPLAY:-}${DISPLAY:-}" ]] && root=sudo
"$root" bash "$PWD/root-remove.sh"
echo "Removed. Plasma's own login and lock screens are back from the next boot."

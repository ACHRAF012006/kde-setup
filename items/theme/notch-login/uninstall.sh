#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
root=pkexec
[[ -z "${WAYLAND_DISPLAY:-}${DISPLAY:-}" ]] && root=sudo
"$root" bash "$PWD/root-remove.sh"
lockdir="$HOME/.local/share/plasma/shells/org.achref.notchlock"
dropin="$HOME/.config/systemd/user/plasma-kwin_wayland.service.d"
backup_parent="${XDG_STATE_HOME:-$HOME/.local/state}/setup-store/notch-login"
mkdir -p "$backup_parent"
backup="$(mktemp -d "$backup_parent/removed.XXXXXX")"
[[ ! -d "$lockdir" ]] || mv -T "$lockdir" "$backup/org.achref.notchlock"
[[ ! -f "$dropin/achref-notchlock.conf" ]] || mv -T "$dropin/achref-notchlock.conf" "$backup/achref-notchlock.conf"
systemctl --user daemon-reload || true
echo "Removed lock screen files saved in $backup."
echo "Removed. Plasma's own login and lock screens are back from the next boot."

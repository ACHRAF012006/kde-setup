#!/usr/bin/env bash
# Opt-in workaround for plasma-plasmashell.service hitting its 40 s stop timeout.
# This affects shell restarts too. Leave startup timeouts and other apps alone.
set -euo pipefail
dir="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/plasma-plasmashell.service.d"
file="$dir/90-setup-store-logout.conf"
content=$'[Service]\nTimeoutStopSec=10s'
if [[ -e $file && $(cat "$file") != "$content" ]]; then
    echo "Preserving modified file $file" >&2
    exit 1
fi
case "${1:-}" in
    install)
        mkdir -p "$dir"
        printf '%s\n' "$content" > "$file"
        ;;
    uninstall) rm -f "$file" ;;
    *) echo "Usage: $0 install|uninstall" >&2; exit 2 ;;
esac
systemctl --user daemon-reload
systemctl --user show plasma-plasmashell.service -p TimeoutStopUSec

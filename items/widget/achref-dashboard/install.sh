#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
dest="$HOME/.config/quickshell/achref-dashboard"
mkdir -p "$dest" "$HOME/.config/autostart"
# keep the user's own settings (weather location) across updates
cp -r achref-dashboard/. "$dest/"
[[ -f "$dest/config.json" ]] || printf '{\n  "weatherLocation": ""\n}\n' > "$dest/config.json"
cp achref-dashboard.desktop "$HOME/.config/autostart/"
# the notch shows volume / Bluetooth / Wi-Fi pop-ups: turn off Plasma's so there aren't two
kwriteconfig6 --file plasmarc --group OSD --key Enabled false
# start it (or let it hot-reload if it's already running)
pgrep -f "qs -c achref-dashboard" >/dev/null || (setsid qs -c achref-dashboard >/dev/null 2>&1 &)
echo "Done. Hover the notch at the top centre of your screen."

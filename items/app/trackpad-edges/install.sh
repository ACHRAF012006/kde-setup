#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ -n ${STORE_CUSTOM_FILE:-} ]]; then
    bash configure.sh "$STORE_CUSTOM_FILE" --no-restart
fi
dest="$HOME/.local/share/trackpad-edges"
mkdir -p "$dest" "$HOME/.config/systemd/user"
install -m 755 trackpad-edges.py "$dest/trackpad-edges.py"
install -m 644 setup-system.sh uninstall-system.sh "$dest/"
install -m 644 trackpad-edges.service "$HOME/.config/systemd/user/trackpad-edges.service"
systemctl --user daemon-reload
systemctl --user enable trackpad-edges.service >/dev/null 2>&1
systemctl --user restart trackpad-edges.service
echo "Trackpad Edges installed and running."
echo "  Right edge, slide up/down: volume.  Left edge: brightness.  Bottom edge, slide sideways: scrub media."
echo "  Three-finger tap: turn the edge gestures off or on."
echo "The first time, a notification asks you to Finish setup (one password prompt) so it can read the touchpad."
echo "Settings: ~/.config/trackpad-edges.json (see the top of $dest/trackpad-edges.py)."

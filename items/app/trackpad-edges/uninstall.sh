#!/usr/bin/env bash
set -euo pipefail
systemctl --user disable --now trackpad-edges.service >/dev/null 2>&1 || true
rm -f "$HOME/.config/systemd/user/trackpad-edges.service"
systemctl --user daemon-reload
if [[ -f /etc/udev/rules.d/70-trackpad-edges.rules ]]; then
  echo "To also remove the touchpad permission rule, run:"
  echo "  sudo bash $HOME/.local/share/trackpad-edges/uninstall-system.sh"
  echo "and then delete $HOME/.local/share/trackpad-edges"
else
  rm -rf "$HOME/.local/share/trackpad-edges"
fi
echo "Trackpad Edges removed."

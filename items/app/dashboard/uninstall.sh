#!/usr/bin/env bash
set -euo pipefail
qs -c achref-dashboard kill >/dev/null 2>&1 || true
rm -f "$HOME/.config/autostart/achref-dashboard.desktop"
rm -rf "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/achref-dashboard"
echo "Top Dashboard removed."

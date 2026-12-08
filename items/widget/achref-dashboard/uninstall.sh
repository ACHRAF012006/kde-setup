#!/usr/bin/env bash
set -euo pipefail
pkill -f "qs -c achref-dashboard" 2>/dev/null || true
rm -rf "$HOME/.config/quickshell/achref-dashboard"
rm -f "$HOME/.config/autostart/achref-dashboard.desktop"
kwriteconfig6 --file plasmarc --group OSD --key Enabled true

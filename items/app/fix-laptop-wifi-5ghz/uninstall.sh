#!/usr/bin/env bash
set -euo pipefail
rm -f "$HOME/.local/bin/fix-laptop-wifi-5ghz" "$HOME/.local/share/applications/fix-laptop-wifi-5ghz.desktop"
update-desktop-database "$HOME/.local/share/applications" 2>/dev/null || true
echo "Removed. Your Wi-Fi country setting is unchanged; run the script with --reset first if you want to undo it."

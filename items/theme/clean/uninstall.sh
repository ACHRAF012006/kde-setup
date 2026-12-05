#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
plasma-apply-lookandfeel -a org.kde.breezedark.desktop || true
kwriteconfig6 --file kdeglobals --group KDE --key DefaultDarkLookAndFeel --delete
kwriteconfig6 --file kdeglobals --group KDE --key DefaultLightLookAndFeel --delete
rm -rf "$HOME/.local/share/plasma/look-and-feel/org.achref.cleandark.desktop" "$HOME/.local/share/plasma/look-and-feel/org.achref.cleanlight.desktop"
for f in color-schemes/*.colors; do rm -f "$HOME/.local/share/color-schemes/$(basename "$f")"; done

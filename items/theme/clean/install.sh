#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p "$HOME/.local/share/plasma/look-and-feel" "$HOME/.local/share/color-schemes"
cp -r look-and-feel/* "$HOME/.local/share/plasma/look-and-feel/"
cp color-schemes/*.colors "$HOME/.local/share/color-schemes/"
kwriteconfig6 --file kdeglobals --group KDE --key DefaultDarkLookAndFeel org.achref.cleandark.desktop
kwriteconfig6 --file kdeglobals --group KDE --key DefaultLightLookAndFeel org.achref.cleanlight.desktop
plasma-apply-lookandfeel -a org.achref.cleandark.desktop
echo "Applied Clean Dark. Log out and back in so every app picks it up."

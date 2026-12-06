#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
if [ "$(kreadconfig6 --file ksplashrc --group KSplash --key Theme)" = "Alterra" ]; then
  kwriteconfig6 --file ksplashrc --group KSplash --key Theme org.kde.breeze.desktop
fi
rm -rf "$HOME/.local/share/plasma/look-and-feel/Alterra"

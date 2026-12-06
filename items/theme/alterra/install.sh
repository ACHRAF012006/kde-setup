#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p "$HOME/.local/share/plasma/look-and-feel"
rm -rf "$HOME/.local/share/plasma/look-and-feel/Alterra"
cp -r "Alterra" "$HOME/.local/share/plasma/look-and-feel/Alterra"
kwriteconfig6 --file ksplashrc --group KSplash --key Engine KSplashQML
kwriteconfig6 --file ksplashrc --group KSplash --key Theme Alterra
echo "Splash screen set. You will see it at your next login."

#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p "$HOME/.local/share/plasma/look-and-feel"
rm -rf "$HOME/.local/share/plasma/look-and-feel/KDE-Story-Blue-Splash-6"
cp -r "KDE-Story-Blue-Splash-6" "$HOME/.local/share/plasma/look-and-feel/KDE-Story-Blue-Splash-6"
kwriteconfig6 --file ksplashrc --group KSplash --key Engine KSplashQML
kwriteconfig6 --file ksplashrc --group KSplash --key Theme KDE-Story-Blue-Splash-6
echo "Splash screen set. You will see it at your next login."

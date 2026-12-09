#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
kw() { kwriteconfig6 "$@"; }
cp darklyrc "$HOME/.config/darklyrc"
kw --file kdeglobals --group General --key fixed "JetBrainsMono Nerd Font,10,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"
kw --file kdeglobals --group General --key XftAntialias true
kw --file kdeglobals --group General --key XftHintStyle hintslight
kw --file kdeglobals --group General --key XftSubPixel rgb
kw --file kdeglobals --group KDE --key AnimationDurationFactor 0.75
for p in blur wobblywindows magiclamp; do kw --file kwinrc --group Plugins --key "${p}Enabled" true; done
kw --file kwinrc --group Plugins --key squashEnabled false   # Magic Lamp minimise instead
kw --file kwinrc --group Effect-blur --key BlurStrength 9
kw --file kwinrc --group Effect-blur --key NoiseStrength 1
kw --file kwinrc --group Effect-blur --key Saturation 204
kw --file kwinrc --group Windows --key SnapOnlyWhenOverlapping true
# Snap Layouts: maximize-button position for the Darkly decoration
kw --file kwinrc --group Script-winsnap --key buttonWidth 24
kw --file kwinrc --group Script-winsnap --key buttonOffset 5
qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript \
    'panels().forEach(function(p){ p.floating = true; p.height = 38; })' >/dev/null 2>&1 || true
qdbus6 org.kde.KWin /KWin reconfigure 2>/dev/null || true
echo "Done. Log out and back in so every app picks up the new look."
echo "Want my exact panels too? Install \"achref's panels\"."

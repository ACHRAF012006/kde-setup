#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p "$HOME/.local/share/plasma/look-and-feel" "$HOME/.local/share/color-schemes"
cp -r look-and-feel/* "$HOME/.local/share/plasma/look-and-feel/"
cp color-schemes/*.colors "$HOME/.local/share/color-schemes/"
kwriteconfig6 --file kdeglobals --group KDE --key DefaultDarkLookAndFeel org.achref.cleandark.desktop
kwriteconfig6 --file kdeglobals --group KDE --key DefaultLightLookAndFeel org.achref.cleanlight.desktop
# An upgrade must keep the active day/night variant, even if the saved Store
# choice predates a switch in Plasma or Clean Desktop.
current=$(kreadconfig6 --file kdeglobals --group KDE --key LookAndFeelPackage)
if [[ -n "${STORE_UPDATING:-}" && "$current" == org.achref.clean*.desktop ]]; then
    bash configure.sh
elif [[ -f "${STORE_CUSTOM_FILE:-}" ]]; then
    bash configure.sh "$STORE_CUSTOM_FILE"
else
    bash configure.sh
fi
echo "Clean Theme applied. Some applications read the scheme at the next login."

#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

# your desktop wallpaper becomes the login background
wall=""
img=$(qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript \
    'var d = desktops()[0]; d.currentConfigGroup = ["Wallpaper", "org.kde.image", "General"]; print(d.readConfig("Image"));' 2>/dev/null || true)
img="${img#file://}"; img="${img%/}"
if [[ -n "$img" && -d "$img" ]]; then
    wall=$(ls -S "$img"/contents/images_dark/* "$img"/contents/images/* 2>/dev/null | head -1 || true)
elif [[ -n "$img" && -f "$img" ]]; then
    wall="$img"
fi

face=""
for f in "$HOME/.face.icon" "$HOME/.face"; do [[ -f "$f" ]] && { face="$f"; break; }; done
cursor=$(kreadconfig6 --file kcminputrc --group Mouse --key cursorTheme 2>/dev/null || true)

echo "Installing the login screen (asks for your password)…"
root=pkexec
[[ -z "${WAYLAND_DISPLAY:-}${DISPLAY:-}" ]] && root=sudo
"$root" bash "$PWD/root-setup.sh" "$PWD/achref-notch" "$wall" "$USER" "$face" "$cursor"

echo "Done. The new login screen appears the next time you start the computer."
if command -v fprintd-verify >/dev/null 2>&1; then
    echo "Fingerprint login is on: leave the password empty, press Enter and touch the reader."
    echo "(A fingerprint login can't unlock KWallet; sign in with your password when you need it.)"
fi
echo "If it ever fails to show, press Ctrl+Alt+F3, sign in, and run:"
echo "  sudo systemctl disable sddm && sudo systemctl enable -f plasmalogin && sudo reboot"

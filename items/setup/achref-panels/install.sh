#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
backup="$HOME/.config/setup-store-panels-backup-$(date +%Y%m%d-%H%M%S)"; mkdir -p "$backup"
cp -a "$HOME/.config/plasma-org.kde.plasma.desktop-appletsrc" "$HOME/.config/plasmashellrc" "$backup/" 2>/dev/null || true
# the layout file also holds a desktop wallpaper that isn't shipped: keep yours
wall=$(qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript \
    'var d = desktops()[0]; d.currentConfigGroup = ["Wallpaper", "org.kde.image", "General"]; print(d.readConfig("Image"));' 2>/dev/null || true)
wall="${wall#file://}"
systemctl --user stop plasma-plasmashell.service
for c in plasma-org.kde.plasma.desktop-appletsrc plasmashellrc; do
    sed "s|/home/achref/|$HOME/|g" "$c" > "$HOME/.config/$c"
done
systemctl --user start plasma-plasmashell.service
if [[ -n "$wall" && -e "$wall" ]]; then
    plasma-apply-wallpaperimage "$wall" >/dev/null 2>&1 || true
fi
echo "Panels restored. Your previous layout was saved in $backup"

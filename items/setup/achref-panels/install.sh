#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
backup="$HOME/.config/setup-store-panels-backup-$(date +%Y%m%d-%H%M%S)"; mkdir -p "$backup"
cp -a "$HOME/.config/plasma-org.kde.plasma.desktop-appletsrc" "$HOME/.config/plasmashellrc" "$backup/" 2>/dev/null || true
systemctl --user stop plasma-plasmashell.service
for c in plasma-org.kde.plasma.desktop-appletsrc plasmashellrc; do
    sed "s|/home/achref|$HOME|g" "$c" > "$HOME/.config/$c"
done
systemctl --user start plasma-plasmashell.service
echo "Panels restored. Your previous layout was saved in $backup"

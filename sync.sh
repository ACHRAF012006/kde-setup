#!/usr/bin/env bash
# Copy the current machine's customizations back into this repo, then show what changed.
# Commit and push yourself afterwards:  git add -A && git commit -m "Update" && git push
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# everything under home/ mirrors a path in $HOME
(cd "$REPO/home" && find . -type f) | while read -r f; do
    [[ -e "$HOME/$f" ]] && cp -a "$HOME/$f" "$REPO/home/$f"
done

# pick up new files in the folders I customize
cp -a "$HOME/.local/share/kwin/scripts/winsnap/." "$REPO/home/.local/share/kwin/scripts/winsnap/"
cp -a "$HOME/.local/share/kwin/effects/snapwobble/." "$REPO/home/.local/share/kwin/effects/snapwobble/"
cp -a "$HOME"/.local/share/color-schemes/*.colors "$REPO/home/.local/share/color-schemes/" 2>/dev/null || true

# panel layout
for c in plasma-org.kde.plasma.desktop-appletsrc plasmashellrc; do
    cp -a "$HOME/.config/$c" "$REPO/layout/$c"
done

cd "$REPO" && git status --short

#!/usr/bin/env bash
set -euo pipefail
rm -f "$HOME/.config/fish/conf.d/kde-setup-terminal.fish"
if [ -f "$HOME/.config/starship.toml.before-terminal-setup" ]; then
    mv "$HOME/.config/starship.toml.before-terminal-setup" "$HOME/.config/starship.toml"
elif grep -qs 'kde-setup "Terminal setup"' "$HOME/.config/starship.toml"; then
    rm -f "$HOME/.config/starship.toml"
fi
conf="$HOME/.config/alacritty/alacritty.toml"
[ -f "$conf.before-terminal-setup" ] && mv "$conf.before-terminal-setup" "$conf"
echo "Removed. Your shell stays fish; switch back with chsh if you want."

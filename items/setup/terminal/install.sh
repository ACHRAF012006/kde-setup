#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

# fish: our own conf.d file, so ~/.config/fish/config.fish is never touched
mkdir -p "$HOME/.config/fish/conf.d"
cp terminal.fish "$HOME/.config/fish/conf.d/kde-setup-terminal.fish"

# Starship: keep an existing config as a backup
if [ -f "$HOME/.config/starship.toml" ] && ! grep -q 'kde-setup "Terminal setup"' "$HOME/.config/starship.toml"; then
    cp "$HOME/.config/starship.toml" "$HOME/.config/starship.toml.before-terminal-setup"
fi
cp starship.toml "$HOME/.config/starship.toml"

# Alacritty: Nerd Font and fish as the shell, editing the existing config in place
conf="$HOME/.config/alacritty/alacritty.toml"
mkdir -p "$(dirname "$conf")"
[ -f "$conf" ] || printf '[general]\nlive_config_reload = true\n' > "$conf"
[ -f "$conf.before-terminal-setup" ] || cp "$conf" "$conf.before-terminal-setup"
if grep -q '^\[font\]' "$conf"; then
    sed -i -E '/^\[font\]/,/^\[/ s/family = "[^"]*"/family = "JetBrainsMono Nerd Font"/' "$conf"
    grep -q 'JetBrainsMono Nerd Font' "$conf" || sed -i '/^\[font\]/a normal = { family = "JetBrainsMono Nerd Font", style = "Regular" }' "$conf"
else
    printf '\n[font]\nnormal = { family = "JetBrainsMono Nerd Font", style = "Regular" }\nsize = 12.0\n' >> "$conf"
fi
if ! grep -q '^\[terminal\]' "$conf"; then
    printf '\n[terminal]\nshell = { program = "/usr/bin/fish", args = ["--login"] }\n' >> "$conf"
fi

# Make fish the login shell for every terminal (asks for your password)
if [ "$(getent passwd "$USER" | cut -d: -f7)" != "/usr/bin/fish" ]; then
    echo "To use fish in every terminal, run: chsh -s /usr/bin/fish  (then log out and back in)"
fi
echo "Done. Open a new terminal to see it."

#!/usr/bin/env bash
# Seed the watched preferences file without replacing a user's existing settings.
set -euo pipefail
directory="${XDG_CONFIG_HOME:-$HOME/.config}/kde-setup"
file="$directory/desktop-appearance.json"
mkdir -p "$directory"
if [[ ! -e "$file" ]]; then
    (set -o noclobber; printf '{}\n' > "$file") 2>/dev/null || [[ -f "$file" ]]
fi

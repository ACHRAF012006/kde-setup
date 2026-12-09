#!/usr/bin/env bash
# Setup Store "Appearance…": applies your choices to the lock screen and the login screen.
#   configure.sh <values.json>
set -euo pipefail
cd "$(dirname "$0")"
values="$1"
wall="$(bash desktop-wallpaper.sh)"

lock="$HOME/.local/share/plasma/shells/org.achref.notchlock/contents/lockscreen"
if [[ -d "$lock" ]]; then
    bash apply-look.sh "$values" lock "$lock" "$wall"
    echo "Lock screen updated."
fi

if [[ -d /usr/share/sddm/themes/achref-notch ]]; then
    echo "Updating the login screen (asks for your password)…"
    root=pkexec
    [[ -z "${WAYLAND_DISPLAY:-}${DISPLAY:-}" ]] && root=sudo
    "$root" bash "$PWD/apply-look.sh" "$values" login /usr/share/sddm/themes/achref-notch "$wall"
    echo "Login screen updated: you'll see it next time you sign in."
fi

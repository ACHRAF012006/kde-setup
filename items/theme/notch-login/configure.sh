#!/usr/bin/env bash
# Setup Store "Appearance…": applies your choices to the lock screen and the login screen.
#   configure.sh <values.json>
set -euo pipefail
cd "$(dirname "$0")"
stage="$(mktemp -d)"
trap 'rm -rf -- "$stage"' EXIT
python3 appearance.py --prepare "$1" "$stage"
values="$stage/values.json"
lock="$HOME/.local/share/plasma/shells/org.achref.notchlock/contents/lockscreen"
if [[ ! -d /usr/share/sddm/themes/achref-notch && ! -d "$lock" ]]; then
    echo "Install Login & Lock Screen before changing its appearance." >&2
    exit 1
fi

if [[ -d /usr/share/sddm/themes/achref-notch ]]; then
    echo "Updating the login screen (asks for your password)…"
    root=pkexec
    [[ -z "${WAYLAND_DISPLAY:-}${DISPLAY:-}" ]] && root=sudo
    "$root" bash "$PWD/apply-look.sh" "$values" login /usr/share/sddm/themes/achref-notch
    echo "Login screen updated: you'll see it next time you sign in."
fi

if [[ -d "$lock" ]]; then
    bash apply-look.sh "$values" lock "$lock"
    echo "Lock screen updated."
fi

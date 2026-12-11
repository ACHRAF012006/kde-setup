#!/usr/bin/env bash
set -euo pipefail

state="${XDG_STATE_HOME:-$HOME/.local/state}/kde-setup/previous-look-and-feel"
if [[ "${1:-}" == --restore ]]; then
    [[ -s "$state" ]] || { echo "No previous global theme was recorded." >&2; exit 1; }
    IFS= read -r theme < "$state"
    [[ "$theme" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]] || exit 1
else
    variant=dark
    if [[ -n "${1:-}" ]]; then
        variant=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("variant", "dark"))' "$1")
    fi
    case "$variant" in
        dark) theme=org.achref.cleandark.desktop ;;
        light) theme=org.achref.cleanlight.desktop ;;
        *) echo "Choose Clean Dark or Clean Light." >&2; exit 2 ;;
    esac
    previous=$(kreadconfig6 --file kdeglobals --group KDE --key LookAndFeelPackage)
    if [[ ! -e "$state" && "$previous" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ && "$previous" != "$theme" ]]; then
        mkdir -p "$(dirname "$state")"
        (set -o noclobber; printf '%s\n' "$previous" > "$state") || [[ -s "$state" ]]
    fi
fi

plasma-apply-lookandfeel --keep-auto --apply "$theme"

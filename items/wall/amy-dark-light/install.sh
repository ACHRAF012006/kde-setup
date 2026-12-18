#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
dest="$HOME/.local/share/wallpapers/Amy-Dark and Light-Wallpaper"
if [[ -L "$dest" ]] || { [[ -e "$dest" ]] && ! cmp -s wallpaper/metadata.json "$dest/metadata.json"; }; then
    echo "Refusing to replace an unknown wallpaper at $dest." >&2
    exit 1
fi
if [[ -d "$dest" ]]; then
    if [[ -n $(find "$dest" -type l -print -quit) ]]; then
        echo "Refusing to follow links inside $dest." >&2
        exit 1
    fi
    if ! diff -qr wallpaper "$dest" >/dev/null; then
        state="${XDG_STATE_HOME:-$HOME/.local/state}/setup-store/amy"
        mkdir -p "$state"
        backup=$(mktemp -d "$state/previous.XXXXXX")
        cp -a "$dest/." "$backup/"
        echo "Saved the previous wallpaper package in $backup"
    fi
fi
mkdir -p "$dest"
cp -r --remove-destination wallpaper/. "$dest/"
# A theme chooses its own wallpaper after installing all components. Updates
# must not replace a picture chosen later in Plasma.
if [[ -z "${STORE_THEME_PACK:-}" && -z "${STORE_UPDATING:-}" ]]; then
    plasma-apply-wallpaperimage "$dest"
fi

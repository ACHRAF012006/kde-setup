#!/usr/bin/env bash
# Applies the Appearance choices (a JSON file from the Setup Store) to one copy of the screen:
#   apply-look.sh <values.json> login <sddm theme dir>     (theme.conf + background.jpg; run as root)
#   apply-look.sh <values.json> lock  <lock screen dir>    (LockScreen.qml settings + background.jpg)
#   <wallpaper> as a 4th argument: the picture to use when the choice is "your desktop wallpaper"
set -euo pipefail
values="$1" where="$2" dir="$3" fallback="${4:-}"
[[ -f "$values" && -d "$dir" ]] || exit 0

get() { python3 -c 'import json,sys; v=json.load(open(sys.argv[1])).get(sys.argv[2]); print("" if v is None else v)' "$values" "$1"; }

pic="$(get background)"
[[ -z "$pic" ]] && pic="$fallback"
if [[ -n "$pic" && -f "$pic" ]]; then
    cp "$pic" "$dir/background.jpg"
    chmod a+r "$dir/background.jpg"
fi

for key in blur darken accent clockFormat position motion unlockStyle; do
    val="$(get "$key")"
    [[ -z "$val" ]] && continue
    if [[ "$key" == unlockStyle && ! "$val" =~ ^(notch|fade|lift|instant)$ ]]; then
        continue
    fi
    esc=$(printf '%s' "$val" | sed 's/[&|\\]/\\&/g')
    if [[ "$where" == login ]]; then
        conf="$dir/theme.conf"
        if grep -q "^$key=" "$conf"; then sed -i "s|^$key=.*|$key=$esc|" "$conf"; else echo "$key=$val" >> "$conf"; fi
    else
        sed -i "s|^\(        property string $key: \)\".*\"|\1\"$esc\"|" "$dir/LockScreen.qml"
    fi
done

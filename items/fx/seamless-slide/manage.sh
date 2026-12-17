#!/usr/bin/env bash
set -euo pipefail
state="${XDG_STATE_HOME:-$HOME/.local/state}/kde-setup/seamless-slide"
config="${XDG_CONFIG_HOME:-$HOME/.config}"
data="${XDG_DATA_HOME:-$HOME/.local/share}"
mkdir -p "$state"
if [[ $1 == install ]]; then installing=true
elif [[ $1 == uninstall && -e $state/installed ]]; then installing=false
else exit 0
fi

setting() {
    local file=$1 group=$2 key=$3 value=$4 current original="$state/$3.before"
    local args=(--file "$file" --group "$group" --key "$key")
    current=$(kreadconfig6 "${args[@]}" --default __unset__)
    if $installing; then
        if [[ ! -f $original ]]; then printf '%s' "$current" > "$original"; fi
        touch "$state/installed"
        kwriteconfig6 "${args[@]}" "$value"
    elif [[ -f $original ]]; then
        if [[ $current == "$value" ]]; then
            if [[ $(cat "$original") == __unset__ ]]; then kwriteconfig6 "${args[@]}" --delete
            else kwriteconfig6 "${args[@]}" "$(cat "$original")"
            fi
        fi
        rm -f "$original"
    fi
}

setting kwinrc Effect-slide HorizontalGap 0
setting kwinrc Effect-slide VerticalGap 0
setting kwinrc Effect-slide SlideBackground false
qdbus6 org.kde.KWin /KWin reconfigure || echo "Log in again to reload KWin."

if $installing; then touch "$state/installed"; else rm -f "$state/installed"; fi

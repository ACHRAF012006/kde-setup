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

slide=true
background=false
if $installing && [[ -f ${STORE_CUSTOM_FILE:-} ]]; then
    options=$(python3 - "$STORE_CUSTOM_FILE" <<'END'
import json, sys
with open(sys.argv[1]) as f:
    settings = json.load(f)
for key, default in (("slide", True), ("background", False)):
    value = settings.get(key, default)
    if type(value) is not bool:
        sys.exit("Expected a switch for " + key)
    print(json.dumps(value))
END
)
    slide=${options%%$'\n'*}
    background=${options##*$'\n'}
fi

setting() {
    local file=$1 group=$2 key=$3 value=$4 current original="$state/$3.before"
    local args=(--file "$file" --group "$group" --key "$key")
    current=$(kreadconfig6 "${args[@]}" --default __unset__)
    local last="$state/$3.last"
    if $installing; then
        if [[ ! -f $original ]]; then printf '%s' "$current" > "$original"; fi
        touch "$state/installed"
        kwriteconfig6 "${args[@]}" "$value"
        printf '%s' "$value" > "$last"
    elif [[ -f $original ]]; then
        if [[ -f $last ]]; then value=$(cat "$last"); fi
        if [[ $current == "$value" ]]; then
            if [[ $(cat "$original") == __unset__ ]]; then kwriteconfig6 "${args[@]}" --delete
            else kwriteconfig6 "${args[@]}" "$(cat "$original")"
            fi
        fi
        rm -f "$original" "$last"
    fi
}

setting kwinrc Effect-slide HorizontalGap 0
setting kwinrc Effect-slide VerticalGap 0
setting kwinrc Effect-slide SlideBackground "$background"
setting kwinrc Plugins fadedesktopEnabled false
setting kwinrc Plugins slideEnabled "$slide"
qdbus6 org.kde.KWin /KWin reconfigure || echo "Log in again to reload KWin."

if $installing && [[ $slide == true ]]; then
    qdbus6 org.kde.KWin /Effects reconfigureEffect slide || echo "Log in again to refresh Slide."
fi
if $installing; then touch "$state/installed"; else rm -f "$state/installed"; fi

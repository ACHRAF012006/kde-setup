#!/usr/bin/env bash
set -euo pipefail
state="${XDG_STATE_HOME:-$HOME/.local/state}/kde-setup/dashboard/quiet-volume"
args=(--file plasmaparc --group General --key AudioFeedback)
case "$1" in
    play) value=true ;;
    mute) value=false ;;
    uninstall|system) [[ -f "$state/installed" ]] || exit 0 ;;
    *) exit 2 ;;
esac
current=$(kreadconfig6 "${args[@]}" --default __unset__)
before="$state/AudioFeedback.before"
if [[ -n ${value:-} ]]; then
    mkdir -p "$state"
    if [[ ! -f $before ]]; then printf '%s' "$current" > "$before"; fi
    kwriteconfig6 --notify "${args[@]}" "$value"
    printf '%s' "$value" > "$state/last"
    touch "$state/installed"
else
    # Older releases could only mute and didn't save the last applied value.
    last=false
    if [[ -f $state/last ]]; then last=$(cat "$state/last"); fi
    if [[ -f $before && $current == "$last" ]]; then
        original=$(cat "$before")
        if [[ $original == __unset__ ]]; then
            kwriteconfig6 --notify "${args[@]}" --delete
        else
            kwriteconfig6 --notify "${args[@]}" "$original"
        fi
    fi
    rm -f "$before" "$state/last" "$state/installed"
fi

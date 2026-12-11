#!/usr/bin/env bash
# Writes only these KConfig keys. An explicit restore returns their previous values.
set -euo pipefail

case "${1:-}" in
    balanced) factor=0.75; expressive=true ;;
    calm) factor=0.25; expressive=false ;;
    restore) ;;
    *) echo "Use balanced, calm, or restore." >&2; exit 2 ;;
esac

snapshot="${XDG_STATE_HOME:-$HOME/.local/state}/kde-setup/full-setup-motion.tsv"
keys=(
    "kdeglobals KDE AnimationDurationFactor"
    "kwinrc Plugins wobblywindowsEnabled"
    "kwinrc Plugins magiclampEnabled"
    "kwinrc Plugins squashEnabled"
)
write() {
    kwriteconfig6 --file "$1" --group "$2" --key "$3" "${@:4}"
}

if [[ "$1" == restore ]]; then
    [[ -f "$snapshot" ]] || { echo "No Full Setup motion backup found." >&2; exit 1; }
    for entry in "${keys[@]}"; do
        read -r file group key <<< "$entry"
        value=$(awk -F '\t' -v key="$key" '$1 == key { print $2; found = 1; exit } END { if (!found) exit 1 }' "$snapshot")
        if [[ "$value" == '__kde_setup_unset__' ]]; then
            write "$file" "$group" "$key" --delete
        else
            write "$file" "$group" "$key" "$value"
        fi
    done
else
    if [[ ! -f "$snapshot" ]]; then
        mkdir -p "$(dirname "$snapshot")"
        draft=$(mktemp "$snapshot.XXXXXX")
        trap 'if [[ -n "${draft:-}" ]]; then unlink "$draft"; fi' EXIT
        for entry in "${keys[@]}"; do
            read -r file group key <<< "$entry"
            value=$(kreadconfig6 --file "$file" --group "$group" --key "$key" --default '__kde_setup_unset__')
            printf '%s\t%s\n' "$key" "$value" >> "$draft"
        done
        mv -- "$draft" "$snapshot"
        draft=
    fi
    write kdeglobals KDE AnimationDurationFactor "$factor"
    write kwinrc Plugins wobblywindowsEnabled "$expressive"
    write kwinrc Plugins magiclampEnabled "$expressive"
    write kwinrc Plugins squashEnabled false
fi

qdbus6 org.kde.KWin /KWin reconfigure >/dev/null 2>&1 || true
echo "KDE motion settings updated. Some applications read them at the next login."

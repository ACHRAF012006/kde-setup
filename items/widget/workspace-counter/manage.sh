#!/usr/bin/env bash
set -euo pipefail
state="${XDG_STATE_HOME:-$HOME/.local/state}/kde-setup/workspace-counter"
config="${XDG_CONFIG_HOME:-$HOME/.config}"
data="${XDG_DATA_HOME:-$HOME/.local/share}"
mkdir -p "$state"
if [[ $1 == install ]]; then installing=true
elif [[ $1 == uninstall && -e $state/installed ]]; then installing=false
else exit 0
fi

# Keep the original through upgrades and preserve subsequent local edits.
deploy() {
    local src=$1 dst=$2 saved="$state/${1##*/}"
    if $installing; then
        if [[ ! -e $saved.new && ! -e $saved.old && -f $dst ]]; then
            cp -p "$dst" "$saved.old"
        fi
        mkdir -p "$(dirname "$dst")"
        cp -p "$src" "$saved.new"
        touch "$state/installed"
        install -m "$(stat -c %a "$src")" "$src" "$dst"
    elif [[ -f $saved.new ]]; then
        if cmp -s "$saved.new" "$dst"; then
            if [[ -f $saved.old ]]; then cp -p "$saved.old" "$dst"
            else rm -f "$dst"
            fi
        fi
        rm -f "$saved.new" "$saved.old"
    fi
}

if ! $installing; then bash configure.sh uninstall; fi
dest="$data/plasma/plasmoids/local.workspace.counter"
for file in package/metadata.json package/contents/ui/*.qml; do
    deploy "$file" "$dest/${file#package/}"
done
if $installing && [[ -f ${STORE_CUSTOM_FILE:-} ]]; then bash configure.sh "$STORE_CUSTOM_FILE"; fi
if ! $installing; then rmdir "$dest/contents/ui" "$dest/contents" "$dest" 2>/dev/null || true; fi
if [[ -n ${STORE_PLASMA_RESTART_REQUEST:-} ]]; then touch "$STORE_PLASMA_RESTART_REQUEST"; fi
echo "Use Edit Mode > Add Widgets. Log out and back in if the list is stale."

if $installing; then touch "$state/installed"; else rm -f "$state/installed"; fi

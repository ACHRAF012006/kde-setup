#!/usr/bin/env bash
set -euo pipefail
state="${XDG_STATE_HOME:-$HOME/.local/state}/kde-setup/on-demand-desktops"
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

dest="$data/kwin/scripts/growdesktops"
unit=plasma-first-desktop.service
if ! $installing && [[ -e $state/enabled-here ]]; then
    systemctl --user disable "$unit"
    rm -f "$state/enabled-here"
fi
if $installing; then
    bash shortcuts.sh install
fi
qdbus6 org.kde.KWin /Scripting unloadScript growdesktops >/dev/null || true
deploy metadata.json "$dest/metadata.json"
deploy main.js "$dest/contents/code/main.js"
deploy "$unit" "$config/systemd/user/$unit"
systemctl --user daemon-reload
if $installing && ! systemctl --user is-enabled --quiet "$unit"; then
    touch "$state/enabled-here"
    systemctl --user enable "$unit"
fi
setting kwinrc Plugins growdesktopsEnabled true
qdbus6 org.kde.KWin /KWin reconfigure || echo "Log in again to reload KWin."

if $installing; then
    touch "$state/installed"
    if [[ $(qdbus6 org.kde.KWin /Scripting isScriptLoaded growdesktops) != true ]]; then
        qdbus6 org.kde.KWin /Scripting loadScript "$dest/contents/code/main.js" growdesktops
        qdbus6 org.kde.KWin /Scripting start
    fi
else
    if [[ ! -f $dest/contents/code/main.js ]]; then
        for name in GrowDesktopLeft GrowDesktopRight GrowWindowRight; do
            busctl --user call org.kde.kglobalaccel /kglobalaccel org.kde.KGlobalAccel unregister ss kwin "$name" >/dev/null
        done
    fi
    bash shortcuts.sh uninstall
    rm -f "$state/installed"
fi

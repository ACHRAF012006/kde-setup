#!/usr/bin/env bash
set -euo pipefail
state="${XDG_STATE_HOME:-$HOME/.local/state}/kde-setup/clock-notch"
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

dest="$config/quickshell/achref-dashboard"
if $installing; then
    [[ -f $dest/Theme.qml && -f $dest/restart-dashboard.sh ]] || { echo "Install Achref's Notch first." >&2; exit 1; }
    command -v qs >/dev/null
    bash "$dest/restart-dashboard.sh" stop
else
    systemctl --user stop plasma-notch.service || true
fi
for file in *.qml fullscreen.py restart-dashboard.sh; do deploy "$file" "$dest/$file"; done
deploy achref-dashboard.desktop "$config/autostart/achref-dashboard.desktop"
deploy plasma-notch.service "$config/systemd/user/plasma-notch.service"
systemctl --user daemon-reload
if [[ -f $dest/restart-dashboard.sh ]]; then bash "$dest/restart-dashboard.sh" start; fi

if $installing; then touch "$state/installed"; else rm -f "$state/installed"; fi

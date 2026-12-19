#!/usr/bin/env bash
# KWin reserves the same keys for its built-in actions. Keep other bindings.
set -euo pipefail
state="${XDG_STATE_HOME:-$HOME/.local/state}/kde-setup/on-demand-desktops"
bus=(busctl --user call org.kde.kglobalaccel /kglobalaccel org.kde.KGlobalAccel)
for direction in Left Right MoveRight; do
    action="Switch One Desktop to the $direction"
    key=$((0x15000012))
    if [[ $direction == Right ]]; then key=$((0x15000014)); fi
    if [[ $direction == MoveRight ]]; then
        action="Window One Desktop to the Right"
        key=$((0x17000014))
    fi
    saved="$state/$direction.binding"
    id=(kwin "$action" KWin "$action")
    binding=$("${bus[@]}" shortcut as 4 "${id[@]}")
    if [[ $1 == install && $binding == "ai 1 $key" ]]; then
        touch "$saved"
        "${bus[@]}" setForeignShortcut asai 4 "${id[@]}" 0
    elif [[ $1 == uninstall && -f $saved ]]; then
        if [[ $binding == 'ai 0' ]]; then
            "${bus[@]}" setForeignShortcut asai 4 "${id[@]}" 1 "$key"
        fi
        rm -f "$saved"
    fi
done

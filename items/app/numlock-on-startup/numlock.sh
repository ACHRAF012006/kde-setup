#!/usr/bin/env bash
set -euo pipefail

apply_keyboard_setting() {
    local action="$1" config="$2" state="$3"
    local missing=__setup_store_unset__ previous current
    local -a key=(--file "$config" --group Keyboard --key NumLock)

    if [[ "$action" == remove && ! -f "$state/previous" ]]; then
        return
    fi

    mkdir -p -m 700 "$state"
    (
        flock -x 9
        current=$(kreadconfig6 "${key[@]}" --default "$missing")
        if [[ "$action" == install ]]; then
            if [[ ! -f "$state/previous" ]]; then
                printf '%s\n' "$current" > "$state/previous"
            fi
            mkdir -p "$(dirname "$config")"
            kwriteconfig6 "${key[@]}" 0
            if [[ $(kreadconfig6 "${key[@]}" --default "$missing") != 0 ]]; then
                echo "Could not enable Num Lock in $config." >&2
                exit 1
            fi
        elif [[ -f "$state/previous" ]]; then
            # Keep any keyboard preference chosen after installation.
            if [[ "$current" == 0 ]]; then
                read -r previous < "$state/previous"
                if [[ "$previous" == "$missing" ]]; then
                    kwriteconfig6 "${key[@]}" --delete
                else
                    kwriteconfig6 "${key[@]}" -- "$previous"
                fi
            fi
            rm -- "$state/previous"
        fi
    ) 9>"$state/lock"
}

apply_greeter_setting() {
    local action="$1" account="$2"
    # Run KConfig as the greeter account so its files keep their ownership.
    runuser -u "$account" -- bash -s -- keyboard "$action" < "$0"
}

apply_login_screen() {
    local action="$1" manager="$2"
    local dropin=/etc/sddm.conf.d/99-setup-store-numlock.conf
    local contents=$'# Setup Store: Num Lock on Startup\n[General]\nNumlock=on'

    if [[ "$action" == install ]]; then
        case "$manager" in
            sddm.service)
                # KWin handles Num Lock on Wayland. SDDM handles it on X11.
                apply_greeter_setting install sddm
                mkdir -p "$(dirname "$dropin")"
                printf '%s\n' "$contents" > "$dropin"
                ;;
            plasmalogin.service)
                apply_greeter_setting install plasmalogin
                ;;
        esac
    else
        # The active manager may have changed since the item was installed.
        local account
        for account in sddm plasmalogin; do
            if getent passwd "$account" >/dev/null; then
                apply_greeter_setting remove "$account"
            fi
        done
        if [[ -f "$dropin" && $(< "$dropin") == "$contents" ]]; then
            rm -- "$dropin"
        fi
    fi
}

case "$1" in
    keyboard)
        apply_keyboard_setting "$2" "$HOME/.config/kcminputrc" \
            "$HOME/.local/state/setup-store/numlock-on-startup"
        ;;
    login-screen)
        apply_login_screen "$2" "$3"
        ;;
    install|remove)
        action="$1"
        state="${XDG_STATE_HOME:-$HOME/.local/state}/setup-store/numlock-on-startup"
        manager=$(systemctl show display-manager.service --property=Id --value 2>/dev/null || true)
        if [[ "$action" == install && ( "$manager" == sddm.service || "$manager" == plasmalogin.service ) ||
              "$action" == remove && -f "$state/login-screen" ]]; then
            auth=pkexec
            [[ -z "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]] && auth=sudo
            mkdir -p -m 700 "$state"
            echo "Updating the login screen's Num Lock setting (administrator authentication required)."
            "$auth" /usr/bin/bash "$(realpath "$0")" login-screen "$action" "$manager"
            if [[ "$action" == install ]]; then
                touch "$state/login-screen"
            else
                rm -- "$state/login-screen"
            fi
        fi
        apply_keyboard_setting "$action" "${XDG_CONFIG_HOME:-$HOME/.config}/kcminputrc" "$state"
        echo "The Num Lock setting takes effect the next time the login screen or Plasma starts."
        ;;
esac

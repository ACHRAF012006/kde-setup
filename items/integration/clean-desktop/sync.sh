#!/usr/bin/env bash
# The Clean panel stays frosted in both modes. Leave custom effect tuning alone.
set -euo pipefail
[[ -d "${XDG_DATA_HOME:-$HOME/.local/share}/setup-store/native/effect" ]] || exit 0
[[ $(kreadconfig6 --file kwinrc --group Plugins --key better_blur_dx_localEnabled) == true ]] || exit 0
case "$(kreadconfig6 --file kdeglobals --group General --key ColorScheme)" in
    WillowDarkBlur) ceiling=45; shade=55 ;;
    WillowLightBlur) ceiling=100; shade=0 ;;
    *) exit 0 ;;
esac
set_preset() {
    local current
    current=$(kreadconfig6 --file kwinrc --group Effect-better-blur-dx --key "$1")
    if [[ "$current" != "$2" && ( "$current" == "$3" || "$current" == "$4" ) ]]; then
        kwriteconfig6 --notify --file kwinrc --group Effect-better-blur-dx --key "$1" "$2"
    fi
}
set_preset GlassLumaCeiling "$ceiling" 45 100
set_preset GlassShadeTop "$shade" 55 0
set_preset ClearEdgeBars false true false
qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.reconfigureEffect better_blur_dx_local >/dev/null 2>&1 || true

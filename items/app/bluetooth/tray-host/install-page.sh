#!/usr/bin/env bash
# Shared by the tray panel items (Sound Mixer, Network, Power…):
#   install-page.sh add <page> <page folder>    install/refresh the host, add the page, restart
#   install-page.sh remove <page>               remove the page; with no pages left, remove the host
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
dest="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/achref-tray"
autostart="$HOME/.config/autostart/achref-tray.desktop"

regen() {
    local imports=""
    for d in "$dest"/pages/*/; do
        [[ -f "$d/Page.qml" ]] || continue
        imports+="import qs.pages.$(basename "$d")\n"
    done
    local bgs=""
    for d in "$dest"/pages/*/; do
        [[ -f "$d/Background.qml" ]] || continue
        bgs+="LazyLoader { active: true; source: \"pages/$(basename "$d")/Background.qml\" }\n    "
    done
    sed -e "s|//@PAGES@|${imports%\\n}|" -e "s|//@BACKGROUNDS@|${bgs}|" "$dest/shell.qml.in" > "$dest/shell.qml"
}
restart() {
    qs -c achref-tray kill >/dev/null 2>&1 || true
    setsid -f qs -c achref-tray >/dev/null 2>&1 < /dev/null
}

case "${1:-}" in
add)
    page="$2"; src="$3"
    bash "$here/ensure-appearance.sh"
    mkdir -p "$dest/pages"
    # the host: take this copy unless a newer one is already installed
    have="$(cat "$dest/VERSION" 2>/dev/null || echo 0)"
    mine="$(cat "$here/VERSION")"
    if [[ "$(printf '%s\n%s\n' "$have" "$mine" | sort -V | tail -1)" == "$mine" ]]; then
        cp "$here"/*.qml "$here/shell.qml.in" "$here/VERSION" "$dest/"
    fi
    rm -rf "$dest/pages/$page"
    cp -r "$src" "$dest/pages/$page"
    regen
    mkdir -p "$(dirname "$autostart")"
    cat > "$autostart" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Tray panels
Comment=The panels behind the Sound Mixer, Network and other tray icons
Exec=qs -c achref-tray
Icon=preferences-desktop
NoDisplay=true
X-KDE-autostart-phase=2
DESKTOP
    restart
    ;;
remove)
    page="$2"
    rm -rf "$dest/pages/$page"
    if [[ -d "$dest/pages" ]] && ls "$dest"/pages/*/Page.qml >/dev/null 2>&1; then
        regen
        restart
    else
        qs -c achref-tray kill >/dev/null 2>&1 || true
        rm -rf "$dest" "$autostart"
    fi
    ;;
*)
    echo "usage: $0 add <page> <folder> | remove <page>" >&2; exit 1 ;;
esac

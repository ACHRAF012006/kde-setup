#!/usr/bin/env bash
# Opt-in integration test. No package writes, login changes or live session access.
set -euo pipefail
cd "$(dirname "$0")/.."
(( EUID != 0 )) || { echo "Run this as a normal desktop user." >&2; exit 1; }
for command in kwin_wayland plasmashell kded6 dbus-run-session qdbus6 qs pacman; do
    command -v "$command" >/dev/null || { echo "Missing $command" >&2; exit 1; }
done
home=$(mktemp -d /tmp/setup-store-theme.XXXXXXXX)
trap 'rm -rf -- "$home"' EXIT
mkdir -p "$home"/{.config,.local/share,run,services,bin}
chmod 700 "$home/run"
ulimit -c 0
cp /usr/share/dbus-1/services/org.kde.{ActivityManager,kiod6}.service "$home/services/"
cat > "$home/bus.conf" <<CONF
<busconfig>
    <type>session</type><listen>unix:path=$home/run/bus</listen><auth>EXTERNAL</auth>
    <servicedir>$home/services</servicedir>
    <policy context="default">
        <allow send_destination="*" eavesdrop="true"/><allow eavesdrop="true"/><allow own="*"/>
    </policy>
</busconfig>
CONF
# Only the accent service is needed in this session.
for plugin in /usr/lib/qt6/plugins/kf6/kded/*.so; do
    name=$(basename "$plugin" .so)
    [[ "$name" == plasma_accentcolor_service ]] || printf '[Module-%s]\nautoload=false\n\n' "$name"
done > "$home/.config/kded6rc"
cp "$home/.config/kded6rc" "$home/.config/kded5rc"
for tool in sudo pkexec pacman paru yay systemctl systemd-run curl wget; do
    cat > "$home/bin/$tool" <<'BLOCK'
#!/usr/bin/env bash
case "$(basename "$0") $*" in
    "pacman -Q "*) exec /usr/bin/pacman "$@" ;;
    "systemctl --user restart plasma-plasmashell.service") touch "$HOME/restart"; exit 0 ;;
    "systemctl "*|"systemd-run "*|"curl "*|"wget "*) exit 1 ;;
esac
echo "Blocked $0 $*" >&2
exit 95
BLOCK
    chmod 700 "$home/bin/$tool"
done

env -i HOME="$home" USER="$USER" LANG=C.UTF-8 SHELL=/usr/bin/bash \
    PATH="$home/bin:/usr/bin:/usr/lib/qt6/bin" XDG_RUNTIME_DIR="$home/run" \
    XDG_CONFIG_DIRS="$home/.config/kdedefaults:/etc/xdg" \
    DBUS_SYSTEM_BUS_ADDRESS="unix:path=$home/run/no-system" \
    WAYLAND_DISPLAY=setup-store-test XDG_SESSION_TYPE=wayland KDE_SESSION_VERSION=6 \
    XDG_CURRENT_DESKTOP=KDE XDG_MENU_PREFIX=plasma- PYTHONDONTWRITEBYTECODE=1 \
    SETUP_STORE_LOCAL_REPO="$PWD" PYTHONPATH="$PWD" \
    dbus-run-session --config-file="$home/bus.conf" -- bash -eu -s <<'PRIVATE'
[[ "$DBUS_SESSION_BUS_ADDRESS" == "unix:path=$HOME/run/bus"* ]]
[[ "$XDG_RUNTIME_DIR" == "$HOME/run" && "$HOME" == /tmp/setup-store-theme.* ]]
stop_test() {
    local result=$?
    set +e
    for name in clean-probe achref-dashboard achref-tray; do
        qs -c "$name" kill >/dev/null 2>&1
    done
    for pid in $(jobs -pr); do kill "$pid" 2>/dev/null; done
    wait
    if (( result != 0 )); then tail -n 10 "$HOME"/*.log; fi
}
trap stop_test EXIT
kwin_wayland --virtual --no-lockscreen --no-global-shortcuts --no-kactivities \
    --socket "$WAYLAND_DISPLAY" --width 1440 --height 900 --output-count 1 > "$HOME/kwin.log" 2>&1 &
for retry in {1..80}; do
    [[ -S "$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY" ]] && break
    sleep .2
done
[[ -S "$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY" ]]
kded6 > "$HOME/kded.log" 2>&1 &
start_plasma() {
    plasmashell --no-respawn >> "$HOME/plasma.log" 2>&1 &
    shell_pid=$!
    for retry in {1..80}; do
        if [[ $(qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript \
            'print(desktops().length)' 2>/dev/null || true) == 1 ]]; then
            sleep 1
            return
        fi
        sleep .2
    done
    echo "Private Plasma session failed to start" >&2
    exit 1
}
start_plasma
mkdir -p "$HOME/.config/quickshell/clean-probe"
cp shared/tray-host/Theme.qml "$HOME/.config/quickshell/clean-probe/"
cat > "$HOME/.config/quickshell/clean-probe/shell.qml" <<'QML'
import Quickshell
import Quickshell.Io
ShellRoot {
    IpcHandler {
        target: "test"
        function accent(): string { return Theme.accent.toString() }
    }
}
QML
bash shared/tray-host/ensure-appearance.sh
echo '{"accent":"#9b59b6","panelOpacity":0.88}' > "$HOME/.config/kde-setup/desktop-appearance.json"
kwriteconfig6 --file kdeglobals --group General --key AccentColor '18,52,86'
python3 -m store install theme/clean-desktop --with theme/clean-shell app/focus-timer app/sound-panel app/network-panel app/brightness app/media-player
if [[ -e "$HOME/restart" ]]; then
    kill "$shell_pid"
    wait "$shell_pid" || true
    start_plasma
fi
qs -c clean-probe -n > "$HOME/probe.log" 2>&1 &
python3 tests/plasma_check.py
PRIVATE

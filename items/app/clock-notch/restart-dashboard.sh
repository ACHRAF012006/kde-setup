#!/usr/bin/env bash
# Serialize Notch lifecycle changes and wait for the old windows to leave Wayland.
set -euo pipefail

runtime="${XDG_RUNTIME_DIR:?Notch needs a running desktop session}"
exec 9>"$runtime/achref-dashboard.lifecycle"
flock 9

stop() {
    systemctl --user stop plasma-notch.service
}

start() {
    systemctl --user start plasma-notch.service
}

wait_for_ipc() {
    local target="$1"
    for ((attempt=0;attempt<40;attempt++)); do
        if qs -c achref-dashboard ipc show 2>/dev/null | grep -Fx "target $target" >/dev/null; then
            return 0
        fi
        sleep .1
    done
    echo "Notch did not become ready for $target." >&2
    return 1
}

case "${1:-restart}" in
    stop) stop ;;
    start) start ;;
    restart) stop; start; wait_for_ipc dashboard ;;
    refresh-timer)
        start
        wait_for_ipc timer
        qs -c achref-dashboard ipc call timer refresh ;;
    *) exit 2 ;;
esac

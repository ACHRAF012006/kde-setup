#!/usr/bin/env bash
# Serialize Notch lifecycle changes and wait for the old windows to leave Wayland.
set -euo pipefail

runtime="${XDG_RUNTIME_DIR:?Notch needs a running desktop session}"
exec 9>"$runtime/achref-dashboard.lifecycle"
flock 9

pids() {
    qs list -c achref-dashboard 2>/dev/null | awk '/Process ID:/ { print $3 }' || true
}

stop() {
    local pid
    for pid in $(pids); do
        kill -TERM "$pid" 2>/dev/null || true
    done
    for ((attempt=0;attempt<40;attempt++)); do
        [[ -n "$(pids)" ]] || return 0
        sleep .1
    done
    echo "An existing Notch instance is still running." >&2
    return 1
}

start() {
    if [[ -z "$(pids)" ]]; then
        # Do not pass the lifecycle lock to the new background process.
        qs -d -n -c achref-dashboard 9>&-
    fi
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

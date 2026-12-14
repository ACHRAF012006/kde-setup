#!/bin/bash
# Trackpad Edges: one-time system setup (run as root, e.g. through pkexec).
# Lets the logged-in user read the touchpad and create its virtual copy, using
# logind's "uaccess" (only the active local session gets access, like for audio devices).
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "Run as root (sudo or pkexec)." >&2; exit 1; }
cat > /etc/udev/rules.d/70-trackpad-edges.rules <<'RULES'
# Trackpad Edges: the active session may read touchpads and create a virtual one
SUBSYSTEM=="input", KERNEL=="event*", ENV{ID_INPUT_TOUCHPAD}=="1", TAG+="uaccess"
KERNEL=="uinput", SUBSYSTEM=="misc", TAG+="uaccess", OPTIONS+="static_node=uinput"
RULES
udevadm control --reload-rules
if [[ ! -e /sys/class/misc/uinput ]]; then
    modprobe uinput
fi
udevadm trigger --action=change --subsystem-match=input
udevadm trigger --action=change --sysname-match=uinput
echo "Trackpad Edges: touchpad access granted."

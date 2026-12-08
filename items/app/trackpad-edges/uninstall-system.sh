#!/bin/bash
# Removes the Trackpad Edges udev rule. Run as root.
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "Run as root (sudo or pkexec)." >&2; exit 1; }
rm -f /etc/udev/rules.d/70-trackpad-edges.rules
udevadm control --reload-rules
udevadm trigger --action=change --subsystem-match=input
echo "Trackpad Edges: system rule removed."

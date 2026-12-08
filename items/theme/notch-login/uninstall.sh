#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
root=pkexec
[[ -z "${WAYLAND_DISPLAY:-}${DISPLAY:-}" ]] && root=sudo
"$root" bash "$PWD/root-remove.sh"
echo "Removed. Your previous login screen is back from the next boot."

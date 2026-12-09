#!/usr/bin/env bash
# Setup Store "Appearance…": set another Wi-Fi country.   configure.sh <values.json>
set -euo pipefail
cd "$(dirname "$0")"
cc=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("country","US"))' "$1")
root=pkexec
[[ -z "${WAYLAND_DISPLAY:-}${DISPLAY:-}" ]] && root=sudo
"$root" bash "$PWD/root-apply.sh" "$cc"

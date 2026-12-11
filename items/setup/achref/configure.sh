#!/usr/bin/env bash
# Apply only the native KDE motion settings from Setup Store Appearance.
set -euo pipefail
cd "$(dirname "$0")"
motion=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("motion", "balanced"))' "$1")
bash motion.sh "$motion"

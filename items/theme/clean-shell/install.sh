#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
data=${XDG_DATA_HOME:-$HOME/.local/share}
python3 -B packages.py install "$data"
echo "Choose Clean Shell in System Settings → Plasma Style or Task Switcher."

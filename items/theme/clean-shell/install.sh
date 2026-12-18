#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
data=${XDG_DATA_HOME:-$HOME/.local/share}
python3 -B packages.py install "$data"
echo "Open Clean Desktop in Setup Store to configure Clean Shell."

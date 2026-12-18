#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
python3 -B packages.py remove "${XDG_DATA_HOME:-$HOME/.local/share}"

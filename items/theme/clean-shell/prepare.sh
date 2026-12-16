#!/usr/bin/env bash
set -euo pipefail
python3 -B packages.py install "$STORE_STAGE"

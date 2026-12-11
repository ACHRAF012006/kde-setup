#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
exec python3 panel-layout.py apply "${STORE_CUSTOM_FILE:-}"

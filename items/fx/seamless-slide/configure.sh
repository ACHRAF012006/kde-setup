#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
export STORE_CUSTOM_FILE="$1"
exec bash manage.sh install

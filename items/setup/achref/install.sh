#!/usr/bin/env bash
# Compatibility entry point for users who invoked this script from the checkout.
set -euo pipefail
cd -- "$(dirname -- "$0")/../../.."
if [[ ! -f store/__main__.py ]]; then
    echo 'Update Setup Store to install the Clean complete theme.' >&2
    exit 1
fi
export SETUP_STORE_LOCAL_REPO="$PWD"
exec python3 -m store install setup/achref "$@"

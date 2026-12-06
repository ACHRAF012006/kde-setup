#!/usr/bin/env bash
# Update Setup Store on a PC that already has it, whatever version it is:
#   curl -fsSL https://raw.githubusercontent.com/ACHRAF012006/kde-setup/main/update.sh | bash
set -euo pipefail

# keep using the store this PC is set to (a fork, for example)
REPO="${SETUP_STORE_REPO:-}"
if [[ -z "$REPO" && -f "$HOME/.config/setup-store.json" ]]; then
    REPO="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("repo",""))' \
            "$HOME/.config/setup-store.json" 2>/dev/null || true)"
fi
REPO="${REPO:-ACHRAF012006/kde-setup}"

curl -fsSL "https://raw.githubusercontent.com/$REPO/main/get.sh" | SETUP_STORE_REPO="$REPO" bash

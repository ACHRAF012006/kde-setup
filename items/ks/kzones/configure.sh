#!/usr/bin/env bash
set -euo pipefail
value=$(python3 - "$1" <<'PY'
import json, sys
with open(sys.argv[1]) as choices:
    value = json.load(choices).get("respectPanels", False)
if type(value) is not bool:
    raise SystemExit("Panel avoidance must be on or off.")
print(json.dumps(value))
PY
)
kwriteconfig6 --file kwinrc --group Script-kzones --key respectPanels --type bool "$value"
qdbus6 org.kde.KWin /KWin reconfigure >/dev/null 2>&1 || true

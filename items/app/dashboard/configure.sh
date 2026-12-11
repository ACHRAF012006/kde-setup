#!/usr/bin/env bash
set -euo pipefail

config="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/achref-dashboard/config.json"
python3 - "$config" "$1" <<'PY'
import json
import sys
from pathlib import Path
from tempfile import NamedTemporaryFile

config, choices = map(Path, sys.argv[1:])
current = json.loads(config.read_text()) if config.exists() else {}
values = json.loads(choices.read_text())
for key in ("weatherLocation", "openOnHover"):
    if key in values:
        current[key] = values[key]

with NamedTemporaryFile(mode="w", dir=config.parent, delete=False) as output:
    json.dump(current, output, indent=2)
    output.write("\n")
Path(output.name).replace(config)
PY

if [[ "${2:-}" != --no-restart ]]; then
    qs -c achref-dashboard kill >/dev/null 2>&1 || true
    setsid -f qs -c achref-dashboard >/dev/null 2>&1 < /dev/null
fi

#!/usr/bin/env bash
set -euo pipefail
python3 - "$1" <<'PY'
import json
import os
from pathlib import Path
import sys
import tempfile

relative = json.loads(Path(sys.argv[1]).read_text())["relative"]
if type(relative) is not bool:
    raise SystemExit("Relative scrolling must be true or false.")
path = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config")) / "trackpad-edges.json"
path.parent.mkdir(parents=True, exist_ok=True)
settings = json.loads(path.read_text()) if path.exists() else {}
settings["absolute"] = not relative
with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False) as tmp:
    json.dump(settings, tmp, indent=2)
    tmp.write("\n")
os.replace(tmp.name, path)
PY

if [[ ${2:-} != --no-restart ]]; then
    systemctl --user try-restart trackpad-edges.service
fi

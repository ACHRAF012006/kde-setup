#!/usr/bin/env bash
set -euo pipefail
# Merge only the original preset's keys, keeping other Darkly preferences.
python3 - <<'PY'
import configparser, json, os
from pathlib import Path

preset = configparser.ConfigParser(interpolation=None)
preset.optionxform = str
preset.read_file(Path("darklyrc").open())
settings = {name: dict(preset[name]) for name in preset.sections()}
(Path(os.environ["STORE_STAGE"]) / "settings.json").write_text(json.dumps({"darklyrc": settings}))
PY
conf="${XDG_CONFIG_HOME:-$HOME/.config}"
[[ "$conf" != *$'\n'* ]] || exit 1
cat > "$STORE_STAGE/sync.path" <<EOF
[Unit]
Description=Watch the Clean desktop color scheme
PartOf=graphical-session.target

[Path]
PathChanged=${conf//%/%%}/kdeglobals
Unit=setup-store-clean-sync.service
EOF

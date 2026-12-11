#!/usr/bin/env bash
set -euo pipefail

config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
changed=$(python3 - "$config_home" "$1" <<'PY'
import json
import re
import sys
from pathlib import Path
from tempfile import NamedTemporaryFile

config_home, choices = map(Path, sys.argv[1:])
values = json.loads(choices.read_text())

def update(path, keys):
    current = json.loads(path.read_text()) if path.exists() else {}
    merged = {**current, **{key: values[key] for key in keys if key in values}}
    if current == merged:
        return False
    path.parent.mkdir(parents=True, exist_ok=True)
    with NamedTemporaryFile(mode="w", dir=path.parent, delete=False) as output:
        json.dump(merged, output, indent=2, ensure_ascii=False)
        output.write("\n")
    Path(output.name).replace(path)
    return True

if "accent" in values and not (
    isinstance(values["accent"], str) and re.fullmatch(r"#[0-9a-fA-F]{6}", values["accent"])
):
    raise SystemExit("The desktop accent must be a six-digit hex color.")
if "panelOpacity" in values and not (
    type(values["panelOpacity"]) in (int, float) and 0.76 <= values["panelOpacity"] <= 1
):
    raise SystemExit("Panel opacity must be between 76% and 100%.")
if "reduceMotion" in values and not isinstance(values["reduceMotion"], bool):
    raise SystemExit("Reduced motion must be on or off.")

dashboard_changed = update(config_home / "quickshell/achref-dashboard/config.json",
                           ("weatherLocation", "openOnHover"))
update(config_home / "kde-setup/desktop-appearance.json", ("accent", "panelOpacity", "reduceMotion"))
print("dashboard" if dashboard_changed else "appearance")
PY
)

# Weather and hover are read when the dashboard starts. Both hosts watch the
# shared visual preferences so appearance-only changes leave open panels in place.
if [[ "$changed" == dashboard && "${2:-}" != --no-restart ]]; then
    qs -c achref-dashboard kill >/dev/null 2>&1 || true
    setsid -f qs -c achref-dashboard >/dev/null 2>&1 < /dev/null
fi

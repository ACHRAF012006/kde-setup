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

notch_keys = ("twelveHour", "showDate", "dashboardDate", "showSeconds", "showMedia",
              "showTimer", "mediaCard", "fixedPosition", "supervise", "openOnHover",
              "showClock", "showNotifications", "useShortcut")
for key in (*notch_keys, "quietVolume"):
    if key in values and type(values[key]) is not bool:
        raise SystemExit(f"{key} must be on or off.")

sound = values.get("volumeSound")
if "volumeSound" not in values and "quietVolume" in values:
    sound = "mute" if values["quietVolume"] else "system"
if sound not in (None, "system", "play", "mute"):
    raise SystemExit("Unknown volume sound setting.")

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

if "dashboardScale" in values and not (
    type(values["dashboardScale"]) in (int, float) and 0.75 <= values["dashboardScale"] <= 1.15
):
    raise SystemExit("Dashboard size must be between 75% and 115%.")
if "dashboardTabs" in values:
    tabs = values["dashboardTabs"]
    keys = {"dashboard", "media", "performance", "timer"}
    if (not isinstance(tabs, dict) or not tabs.keys() <= keys
            or not all(isinstance(value, bool) for value in tabs.values())
            or not any(tabs.get(key, True) for key in keys)):
        raise SystemExit("Choose at least one dashboard tab.")
if "cardLayout" in values:
    layout = values["cardLayout"]
    defaults = {
        "profile": (0, 0, 240, 120), "actions": (0, 130, 240, 200),
        "clock": (250, 0, 300, 150), "media": (250, 160, 300, 170),
        "calendar": (560, 0, 260, 330), "weather": (0, 340, 550, 118),
        "resources": (560, 340, 260, 118),
    }
    if not isinstance(layout, dict) or not layout.keys() <= defaults.keys():
        raise SystemExit("The card layout contains unknown cards.")
    boxes = defaults.copy()
    for key, box in layout.items():
        if (not isinstance(box, dict) or box.keys() != {"x", "y", "w", "h"}
                or any(type(value) is not int for value in box.values())):
            raise SystemExit("Each card needs a position and size in whole pixels.")
        x, y, w, h = (box[field] for field in ("x", "y", "w", "h"))
        if x < 0 or y < 0 or w < 140 or h < 70 or x + w > 820 or y + h > 520:
            raise SystemExit("Every dashboard card must fit inside the layout.")
        boxes[key] = x, y, w, h
    all_boxes = list(boxes.values())
    for i, (x, y, w, h) in enumerate(all_boxes):
        if any(x < bx + bw and bx < x + w and y < by + bh and by < y + h
               for bx, by, bw, bh in all_boxes[i + 1:]):
            raise SystemExit("Dashboard cards cannot overlap.")

dashboard_changed = update(config_home / "quickshell/achref-dashboard/config.json",
                           (*notch_keys, "weatherLocation", "dashboardScale", "cardLayout", "dashboardTabs"))
update(config_home / "kde-setup/desktop-appearance.json", ("accent", "panelOpacity", "reduceMotion"))
print("dashboard" if dashboard_changed else "appearance",
      sound or "skip")
PY
)

read -r changed feedback <<< "$changed"
if [[ "$feedback" != skip ]]; then
    bash "$(dirname "$0")/quiet-volume.sh" "$feedback"
fi

# Dashboard preferences are read when the dashboard starts. Both hosts watch the
# shared visual preferences so appearance-only changes leave open panels in place.
if [[ "$changed" == dashboard && "${2:-}" != --no-restart ]]; then
    bash "$(dirname "$0")/restart-dashboard.sh" restart
fi

#!/usr/bin/env bash
# Use isolated KDE settings and never contact the desktop session.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp" XDG_CONFIG_HOME="$tmp/config" XDG_STATE_HOME="$tmp/state"
export DBUS_SESSION_BUS_ADDRESS="unix:path=$tmp/no-session"
mkdir -p "$XDG_CONFIG_HOME"
notch() {
    printf '%s' "$1" > "$tmp/choices.json"
    bash items/app/dashboard/configure.sh "$tmp/choices.json" --no-restart
}
feedback=(--file plasmaparc --group General --key AudioFeedback)
read_feedback() { kreadconfig6 "${feedback[@]}" --default unset; }
notch '{"quietVolume":true,"showDate":true,"twelveHour":true,"showMedia":false}'
[[ $(read_feedback) == false ]]
notch '{"quietVolume":false}'
[[ $(read_feedback) == unset ]]
kwriteconfig6 "${feedback[@]}" true
notch '{"quietVolume":true}'
notch '{"quietVolume":true}'
notch '{"quietVolume":false}'
[[ $(read_feedback) == true ]]
if notch '{"quietVolume":"false","showDate":false}' 2>/dev/null; then exit 1; fi
python3 - "$XDG_CONFIG_HOME/quickshell/achref-dashboard/config.json" <<'PY'
import json, sys
with open(sys.argv[1]) as f:
    assert json.load(f) == {"showDate": True, "twelveHour": True, "showMedia": False}
PY
notch '{"showClock":false,"showNotifications":true,"useShortcut":true,"openOnHover":false}'
if notch '{"showClock":"false"}' 2>/dev/null; then exit 1; fi
python3 - "$XDG_CONFIG_HOME/quickshell/achref-dashboard/config.json" <<'PYTHON'
import json, sys
with open(sys.argv[1]) as f:
    settings = json.load(f)
    assert settings["showClock"] is False and settings["showNotifications"] is True
    assert settings["useShortcut"] is True and settings["openOnHover"] is False
PYTHON
notch '{"volumeSound":"mute"}'
[[ $(read_feedback) == false ]]
notch '{"volumeSound":"play"}'
[[ $(read_feedback) == true ]]
notch '{"volumeSound":"system"}'
[[ $(read_feedback) == true ]]
if notch '{"fixedPosition":"false"}' 2>/dev/null; then exit 1; fi
for value in true false; do
    notch "{\"fixedPosition\":$value}"
    python3 - "$XDG_CONFIG_HOME/quickshell/achref-dashboard/config.json" "$value" <<'PYTHON'
import json, sys
with open(sys.argv[1]) as f:
    assert json.load(f)["fixedPosition"] is json.loads(sys.argv[2])
PYTHON
    echo "{\"respectPanels\":$value}" > "$tmp/choices.json"
    bash items/ks/kzones/configure.sh "$tmp/choices.json"
    [[ $(kreadconfig6 --file kwinrc --group Script-kzones --key respectPanels) == "$value" ]]
done

# Trackpad sides share a mode. Preserve unrelated gesture settings.
pad="$XDG_CONFIG_HOME/trackpad-edges.json"
echo '{"side_mm":9}' > "$pad"
for relative in true false; do
    echo "{\"relative\":$relative}" > "$tmp/choices.json"
    bash items/app/trackpad-edges/configure.sh "$tmp/choices.json" --no-restart
    python3 - "$pad" "$relative" <<'PY'
import json, sys
with open(sys.argv[1]) as f:
    assert json.load(f) == {"side_mm": 9, "absolute": not json.loads(sys.argv[2])}
PY
done
echo '{"relative":"false"}' > "$tmp/choices.json"
if bash items/app/trackpad-edges/configure.sh "$tmp/choices.json" --no-restart 2>/dev/null; then exit 1; fi

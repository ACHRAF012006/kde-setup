#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
id=org.achref.cleanshell
if [[ $(kreadconfig6 --file plasmarc --group Theme --key name) == "$id" ]]; then
    echo "Select another Plasma Style before removing Clean Shell." >&2
    exit 1
fi
for group in TabBox TabBoxAlternative; do
    if [[ $(kreadconfig6 --file kwinrc --group "$group" --key LayoutName) == "$id" ]]; then
        echo "Select another Task Switcher for $group before removing Clean Shell." >&2
        exit 1
    fi
done
python3 -B packages.py remove "${XDG_DATA_HOME:-$HOME/.local/share}"

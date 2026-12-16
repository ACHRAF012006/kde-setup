#!/usr/bin/env bash
# Copy the shared tray program (shared/tray-host) into every tray panel item, which each ship it
# (the store downloads one item folder at a time). Run after changing shared/tray-host.
set -euo pipefail
cd "$(dirname "$0")/.."
for item in items/*/*/; do
    [[ -d "$item/tray-host" || -f "$item/page/Page.qml" ]] || continue
    mkdir -p "$item/tray-host"
    cp -r shared/tray-host/. "$item/tray-host/"
    echo "synced $item"
done

# Both Quickshell hosts use these components. Keep the separately shipped copy current.
cp shared/tray-host/{Theme,IconButton,GlassHighlight}.qml items/app/dashboard/achref-dashboard/
cp shared/tray-host/ensure-appearance.sh items/app/dashboard/

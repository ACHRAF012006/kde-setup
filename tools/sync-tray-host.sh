#!/usr/bin/env bash
# Copy the shared tray program (shared/tray-host) into every tray panel item, which each ship it
# (the store downloads one item folder at a time). Run after changing shared/tray-host.
set -euo pipefail
cd "$(dirname "$0")/.."
for item in items/*/*/; do
    [[ -d "$item/tray-host" || -f "$item/page/Page.qml" ]] || continue
    rm -rf "$item/tray-host"
    cp -r shared/tray-host "$item/tray-host"
    echo "synced $item"
done

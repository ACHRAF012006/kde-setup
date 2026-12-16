#!/usr/bin/env bash
set -euo pipefail
variant=dark
if [[ -f "${STORE_CUSTOM_FILE:-}" ]]; then
    variant=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("variant","dark"))' "$STORE_CUSTOM_FILE")
fi
case "$variant" in
    light|dark) ;;
    *) echo "Choose Clean Light or Clean Dark." >&2; exit 2 ;;
esac
# Plasma can clear the explicit application style when applying a global theme.
# This key belongs to the independently installed menu component.
config="${XDG_CONFIG_HOME:-$HOME/.config}/kdeglobals"
before=$(kreadconfig6 --file "$config" --group KDE --key widgetStyle)
plasma-apply-lookandfeel --keep-auto --apply "org.achref.clean${variant}.desktop"
if [[ "$before" == CleanGlass ]]; then
    kwriteconfig6 --file "$config" --group KDE --key widgetStyle CleanGlass
fi

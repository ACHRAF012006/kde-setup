#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
share="$HOME/.local/share/fix-laptop-wifi-5ghz"
install -Dm755 fix-laptop-wifi-5ghz.sh "$HOME/.local/bin/fix-laptop-wifi-5ghz"
install -Dm644 root-apply.sh "$share/root-apply.sh"
mkdir -p "$HOME/.local/share/applications"
cat > "$HOME/.local/share/applications/fix-laptop-wifi-5ghz.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Fix Laptop Wi-Fi 5 GHz
Comment=Show blocked 5 GHz Wi-Fi channels and change the Wi-Fi country
Exec=env FIX_WIFI_PAUSE=1 $HOME/.local/bin/fix-laptop-wifi-5ghz
Icon=network-wireless
Terminal=true
Categories=System;Network;
DESKTOP
update-desktop-database "$HOME/.local/share/applications" 2>/dev/null || true

# apply it now: the country from Appearance, US by default (it allows channels 36-165)
cc=US
custom="${STORE_CUSTOM_FILE:-}"
if [[ -n "$custom" && -f "$custom" ]]; then
    v=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("country",""))' "$custom" 2>/dev/null || true)
    [[ -n "$v" ]] && cc="$v"
fi
root=pkexec
[[ -z "${WAYLAND_DISPLAY:-}${DISPLAY:-}" ]] && root=sudo
echo "Setting the Wi-Fi country to $cc (asks for your password)…"
"$root" bash "$share/root-apply.sh" "$cc"
echo "Done: 5 GHz channels up to 165 are usable now and after reboots."
echo "Another country: ⋮ › Appearance in the store, or the 'Fix Laptop Wi-Fi 5 GHz' app."

#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
systemctl stop create_ap.service 2>/dev/null || true
kpackagetool6 -t Plasma/Applet -r org.achrefa.hotspot || true
if [[ -e /usr/local/bin/hotspot-config ]]; then
  echo "The widget is removed. To also remove its system part (helper, polkit rule, config changes), run:"
  echo "  sudo bash \"$PWD/package/contents/code/uninstall-system.sh\""
fi

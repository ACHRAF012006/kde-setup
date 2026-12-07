#!/bin/bash
# Removes what setup-system.sh installed. Run as root.
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "Run this as root (sudo)." >&2; exit 1; }
systemctl stop create_ap.service 2>/dev/null || true
rm -f /usr/local/bin/hotspot-config /etc/polkit-1/rules.d/50-wifi-hotspot-*.rules
[[ -f /etc/create_ap.conf.orig ]] && mv /etc/create_ap.conf.orig /etc/create_ap.conf
if [[ -f /etc/systemd/system/create_ap.service ]] && grep -q 'Create AP Service' /etc/systemd/system/create_ap.service; then
  rm -f /etc/systemd/system/create_ap.service; systemctl daemon-reload
fi
echo "System part removed."

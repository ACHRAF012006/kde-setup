#!/usr/bin/env bash
# Runs as root (through pkexec) from uninstall.sh: back to the previous login manager.
set -euo pipefail
prev=$(cat /etc/sddm.conf.d/.previous-display-manager 2>/dev/null || echo plasmalogin)
rm -f /etc/sddm.conf.d/10-achref-notch.conf /etc/sddm.conf.d/.previous-display-manager
rm -rf /usr/share/sddm/themes/achref-notch
[[ -f /etc/pam.d/sddm ]] && sed -i "/^# >>> achref-notch fingerprint/,/^# <<< achref-notch fingerprint/d" /etc/pam.d/sddm
if systemctl cat "$prev.service" >/dev/null 2>&1; then
    systemctl disable sddm.service >/dev/null 2>&1 || true
    systemctl enable -f "$prev.service" >/dev/null
fi
echo "root removal done (login manager: $prev, from the next boot)"

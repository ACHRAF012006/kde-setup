#!/usr/bin/env bash
# Runs as root (through pkexec) from uninstall.sh: back to the previous login manager.
set -euo pipefail
prev=$(cat /etc/sddm.conf.d/.previous-display-manager 2>/dev/null || echo plasmalogin)
if [[ "$prev" != "sddm" ]] && systemctl cat "$prev.service" >/dev/null 2>&1; then
    # Confirm the replacement was enabled before removing the theme.
    systemctl enable -f "$prev.service" >/dev/null
else
    prev=sddm
fi
rm -f /etc/sddm.conf.d/10-achref-notch.conf /etc/sddm.conf.d/.previous-display-manager
rm -rf /usr/share/sddm/themes/achref-notch
if [[ -f /etc/pam.d/sddm ]]; then
    bash "$(dirname "$0")/pam-fingerprint.sh" remove /etc/pam.d/sddm ||
        echo "Could not remove the fingerprint block. Review the SDDM PAM file before restarting." >&2
fi
echo "root removal done (login manager: $prev, from the next boot)"

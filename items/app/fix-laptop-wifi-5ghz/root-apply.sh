#!/usr/bin/env bash
# Runs as root. Sets the Wi-Fi country now and at every boot.
#   root-apply.sh <2-letter country>    e.g. US
#   root-apply.sh --reset               back to the default (the router / world settings)
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "Run as root (sudo or pkexec)." >&2; exit 1; }
cc="${1:?country code or --reset}"
unit=/etc/systemd/system/wifi-regdom.service
timer=/etc/systemd/system/wifi-regdom-reapply.timer

if [[ "$cc" == --reset ]]; then
    systemctl disable --now wifi-regdom-reapply.timer wifi-regdom.service >/dev/null 2>&1 || true
    rm -f "$unit" "$timer" /etc/modprobe.d/wifi-regdom.conf
    [[ -f /etc/conf.d/wireless-regdom ]] && sed -i 's/^WIRELESS_REGDOM=/#WIRELESS_REGDOM=/' /etc/conf.d/wireless-regdom
    systemctl daemon-reload
    iw reg set 00 || true
    echo "Wi-Fi country back to the default."
    exit 0
fi

cc="${cc^^}"
[[ "$cc" =~ ^[A-Z]{2}$ ]] || { echo "'$cc' is not a 2-letter country code." >&2; exit 1; }

# 1. the Wi-Fi module's own setting, read when it loads
echo "options cfg80211 ieee80211_regdom=$cc" > /etc/modprobe.d/wifi-regdom.conf
# 2. Arch's wireless-regdb setting
if [[ -f /etc/conf.d/wireless-regdom ]]; then
    sed -i 's/^WIRELESS_REGDOM=/#WIRELESS_REGDOM=/' /etc/conf.d/wireless-regdom
    if grep -q "^#WIRELESS_REGDOM=\"$cc\"" /etc/conf.d/wireless-regdom; then
        sed -i "s/^#WIRELESS_REGDOM=\"$cc\"/WIRELESS_REGDOM=\"$cc\"/" /etc/conf.d/wireless-regdom
    else
        echo "WIRELESS_REGDOM=\"$cc\"" >> /etc/conf.d/wireless-regdom
    fi
fi
# 3. a boot service that sets it before Wi-Fi connects (works whatever loads the module)
cat > "$unit" <<UNIT
[Unit]
Description=Set the Wi-Fi country to $cc (5 GHz Wi-Fi Fix)
Before=NetworkManager.service iwd.service wpa_supplicant.service
After=systemd-modules-load.service

[Service]
Type=oneshot
ExecStart=/usr/bin/iw reg set $cc

[Install]
WantedBy=multi-user.target
UNIT
# Repeat once after early boot, when the driver and network manager have started.
cat > "$timer" <<'UNIT'
[Unit]
Description=Reapply the configured Wi-Fi country after startup

[Timer]
OnBootSec=25s
AccuracySec=1s
Unit=wifi-regdom.service

[Install]
WantedBy=timers.target
UNIT
systemctl daemon-reload
systemctl enable wifi-regdom.service >/dev/null
systemctl start wifi-regdom.service
systemctl enable --now wifi-regdom-reapply.timer >/dev/null
echo "Wi-Fi country $cc applied. It will be applied again after startup."

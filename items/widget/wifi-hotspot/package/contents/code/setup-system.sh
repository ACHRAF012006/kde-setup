#!/bin/bash
# Wi-Fi Hotspot widget: one-time system setup. Run as root (pkexec or sudo).
#  - installs the settings helper to /usr/local/bin/hotspot-config
#  - lets the calling user switch the hotspot on/off without a password (polkit)
#  - points /etc/create_ap.conf at your Wi-Fi card and enables the best Wi-Fi standard it supports
set -euo pipefail
here=$(dirname "$(readlink -f "$0")")

[[ $EUID -eq 0 ]] || { echo "Run this as root (sudo or pkexec)." >&2; exit 1; }

user=${HOTSPOT_USER:-}
[[ -z $user && -n ${PKEXEC_UID:-} ]] && user=$(id -nu "$PKEXEC_UID")
[[ -z $user && -n ${SUDO_USER:-} ]] && user=$SUDO_USER
[[ -n $user && $user != root ]] || { echo "Could not tell which user to set up. Run with sudo from your account." >&2; exit 1; }
[[ $user =~ ^[a-z_][a-z0-9_.-]*$ ]] || { echo "Unexpected user name: $user" >&2; exit 1; }

command -v create_ap >/dev/null || { echo "create_ap is missing. Install the 'linux-wifi-hotspot' package first." >&2; exit 2; }
command -v iw >/dev/null || { echo "iw is missing. Install the 'iw' package first." >&2; exit 2; }

wifi=$(iw dev | awk '/Interface/{i=$2} /type managed/{print i; exit}')
[[ -n $wifi ]] || { echo "No Wi-Fi card found." >&2; exit 3; }
phy=$(iw dev "$wifi" info | awk '/wiphy/{print "phy"$2}')
caps=$(iw phy "$phy" info)
grep -q 'AP$' <<<"$(sed -n '/Supported interface modes/,/Band/p' <<<"$caps")" \
  || { echo "This Wi-Fi card cannot run a hotspot (no AP mode)." >&2; exit 3; }
n=0; ac=0; ax=0
grep -q 'HT20/HT40' <<<"$caps" && n=1
grep -q 'VHT Capabilities' <<<"$caps" && ac=1
sed -n '/HE Iftypes:.*AP/p' <<<"$caps" | grep -q . && ax=1

install -m 755 -o root -g root "$here/hotspot-config" /usr/local/bin/hotspot-config

if ! systemctl cat create_ap.service >/dev/null 2>&1; then
  cat > /etc/systemd/system/create_ap.service <<UNIT
[Unit]
Description=Create AP Service
After=network.target

[Service]
Type=simple
ExecStart=$(command -v create_ap) --config /etc/create_ap.conf
KillSignal=SIGINT
Restart=on-failure
RestartSec=5
UNIT
  systemctl daemon-reload
fi

if [[ ! -f /etc/create_ap.conf ]]; then
  create_ap --mkconfig /etc/create_ap.conf "$wifi" "$wifi" Hotspot "$(head -c 24 /dev/urandom | base64 | tr -dc A-Za-z0-9 | head -c 16)" >/dev/null 2>&1 || true
fi
[[ -f /etc/create_ap.conf.orig ]] || cp /etc/create_ap.conf /etc/create_ap.conf.orig
setkey() { if grep -q "^$1=" /etc/create_ap.conf; then sed -i "s|^$1=.*|$1=$2|" /etc/create_ap.conf; else echo "$1=$2" >> /etc/create_ap.conf; fi; }
setkey WIFI_IFACE "$wifi"
setkey INTERNET_IFACE "$wifi"
setkey IEEE80211N "$n"
setkey IEEE80211AC "$ac"
setkey IEEE80211AX "$ax"
chmod 600 /etc/create_ap.conf

rules=/etc/polkit-1/rules.d/50-wifi-hotspot-$user.rules
cat > "$rules" <<RULE
// Wi-Fi Hotspot widget: let $user switch the hotspot on/off without a password.
polkit.addRule(function (action, subject) {
    if (action.id == "org.freedesktop.systemd1.manage-units" &&
        action.lookup("unit") == "create_ap.service" &&
        subject.user == "$user" && subject.local && subject.active) {
        var verb = action.lookup("verb");
        if (verb == "start" || verb == "stop" || verb == "restart" || verb == "try-restart")
            return polkit.Result.YES;
    }
});
RULE
chmod 644 "$rules"
rm -f /etc/polkit-1/rules.d/50-hotspot-applet.rules   # from an early test version

std="Wi-Fi 4"; ((ac)) && std="Wi-Fi 5"; ((ax)) && std="Wi-Fi 6"
echo "Setup done: card $wifi, $std, user $user."

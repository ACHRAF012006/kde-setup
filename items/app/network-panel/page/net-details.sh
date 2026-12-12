#!/bin/sh
# Details about one network device, for the Network panel: TAG value lines.
dev="$1"
s="/sys/class/net/$dev"
LC_ALL=C nmcli -t --escape no -f GENERAL.HWADDR,GENERAL.CONNECTION,GENERAL.TYPE,IP4.ADDRESS,IP4.GATEWAY,IP4.DNS,DHCP4.OPTION,IP6.ADDRESS,IP6.GATEWAY,IP6.DNS device show "$dev" 2>/dev/null | sed 's/^/NM /'
echo "SPEED $(cat "$s/speed" 2>/dev/null)"
echo "DUPLEX $(cat "$s/duplex" 2>/dev/null)"
# a VLAN sits on a real port: report that port's abilities
parent=$(ls -d "$s"/lower_* 2>/dev/null | head -1); parent=${parent##*/lower_}
[ -n "$parent" ] && echo "PARENT $parent"
port=${parent:-$dev}
echo "DRIVER $(basename "$(readlink -f "/sys/class/net/$port/device/driver" 2>/dev/null)" 2>/dev/null)"
ethtool "$port" 2>/dev/null | awk '/Supported link modes:/{f=1} /Supported pause frame use|Supports auto-negotiation/{f=0} f{for(i=1;i<=NF;i++) if($i ~ /^[0-9]+base/) print "MODE " $i}'
if [ -d "$s/wireless" ] || [ -e "$s/phy80211" ]; then
    iw dev "$dev" link 2>/dev/null | sed 's/^[[:space:]]*/IW /'
    iw dev "$dev" info 2>/dev/null | grep channel | sed 's/^[[:space:]]*/IWI /'
    nmcli -t -f IN-USE,SSID,RATE,SECURITY,CHAN,FREQ,SIGNAL device wifi list ifname "$dev" --rescan no 2>/dev/null | grep '^\*' | sed 's/^/AP /'
fi

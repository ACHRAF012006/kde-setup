#!/bin/bash
# Shows which 5 GHz Wi-Fi channels your PC may use, and changes the Wi-Fi
# country (regulatory domain) that decides it, now and after reboots.
#
#   ./fix-laptop-wifi-5ghz.sh            show status, then ask for a country code
#   ./fix-laptop-wifi-5ghz.sh US         set the country to US
#   ./fix-laptop-wifi-5ghz.sh --reset    go back to the system default
#
# Each country allows different channels by law. Choose the country you are in;
# using channels your country does not allow is your own responsibility.
set -euo pipefail
# opened from the app menu: keep the window open so the result can be read
[[ ${FIX_WIFI_PAUSE-} == 1 ]] && trap 'echo; read -rp "Press Enter to close..." _' EXIT

command -v iw >/dev/null || { echo "Please install the 'iw' package first." >&2; exit 1; }

show() {
  echo "Wi-Fi country: $(iw reg get | awk '/^country/{print $2; exit}' | tr -d :)"
  local on off
  on=$(iw list | grep -E '\* 5[1-8][0-9]{2}(\.0)? MHz \[[0-9]+\]' | grep -v disabled | grep -oE '\[[0-9]+\]' | tr -d '[]' | sort -nu | tr '\n' ' ' || true)
  off=$(iw list | grep -E '\* 5[1-8][0-9]{2}(\.0)? MHz \[[0-9]+\]' | grep disabled | grep -oE '\[[0-9]+\]' | tr -d '[]' | sort -nu | tr '\n' ' ' || true)
  echo "5 GHz channels allowed : ${on:-none}"
  echo "5 GHz channels blocked : ${off:-none}"
}

persist() {   # $1 = country code, or empty to remove
  local cc=$1
  if [[ -f /etc/conf.d/wireless-regdom ]]; then           # Arch-based (wireless-regdb)
    sudo sed -i 's/^WIRELESS_REGDOM=/#WIRELESS_REGDOM=/' /etc/conf.d/wireless-regdom
    if [[ -n $cc ]]; then
      if grep -q "^#WIRELESS_REGDOM=\"$cc\"" /etc/conf.d/wireless-regdom; then
        sudo sed -i "s/^#WIRELESS_REGDOM=\"$cc\"/WIRELESS_REGDOM=\"$cc\"/" /etc/conf.d/wireless-regdom
      else
        echo "WIRELESS_REGDOM=\"$cc\"" | sudo tee -a /etc/conf.d/wireless-regdom >/dev/null
      fi
    fi
  fi
  if [[ -n $cc ]]; then                                    # works on every distro
    echo "options cfg80211 ieee80211_regdom=$cc" | sudo tee /etc/modprobe.d/wifi-regdom.conf >/dev/null
  else
    sudo rm -f /etc/modprobe.d/wifi-regdom.conf
  fi
}

show
echo

cc=${1-}
if [[ -z $cc ]]; then
  echo "Enter a 2-letter country code (e.g. US, FR, DE, TN), or press Enter to cancel."
  read -rp "Country: " cc
  [[ -n $cc ]] || { echo "Nothing changed."; exit 0; }
fi

if [[ $cc == --reset ]]; then
  persist ""
  sudo iw reg set 00
  echo "Reset to the default. Reboot to fully apply."
  exit 0
fi

cc=${cc^^}
[[ $cc =~ ^[A-Z]{2}$ ]] || { echo "'$cc' is not a 2-letter country code." >&2; exit 1; }

sudo iw reg set "$cc"
persist "$cc"
sleep 1
echo
show
echo
echo "Done. The setting stays after reboots."
echo "If channels still look blocked, disconnect from Wi-Fi and run this script again:"
echo "some routers announce their own country and the PC follows it while connected."

# Fix Laptop Wi-Fi 5 GHz

Your laptop can't see some 5 GHz Wi-Fi networks, especially **phone hotspots**,
while other devices can? The cause is usually the laptop's **Wi-Fi country
setting** (regulatory domain). It decides which 5 GHz channels the card may
use. Phone hotspots often use channel 149 or higher, which some country settings
block, so the network never appears.

This script shows which 5 GHz channels your laptop allows and which are blocked,
and lets you change the Wi-Fi country, now and after reboots.

## Usage

```
chmod +x fix-laptop-wifi-5ghz.sh
./fix-laptop-wifi-5ghz.sh          # show allowed/blocked channels, then ask for a country code
./fix-laptop-wifi-5ghz.sh US       # set the country directly
./fix-laptop-wifi-5ghz.sh --reset  # undo, back to the default
```

Example output:

```
Wi-Fi country: TN
5 GHz channels allowed : 36 40 44 48 52 56 60 64
5 GHz channels blocked : 100 104 ... 149 153 157 161 165
```

Installed from the Setup Store, this happens automatically (US by default, change it under ⋮ › Appearance).

After choosing a country that allows them, channels 149-165 become usable and
the hotspot shows up.

## Notes

- Works on any Linux distro (needs `iw` and `sudo`). On Arch-based systems it
  also updates `/etc/conf.d/wireless-regdom`; everywhere else it uses
  `/etc/modprobe.d/wifi-regdom.conf`.
- Each country's allowed channels are set by law. Choose the country you are in;
  using channels your country does not allow is your own responsibility.
- If channels still look blocked, disconnect from Wi-Fi and run it again: some
  routers announce their own country and the laptop follows it while connected.
- Easier alternative when possible: set your phone hotspot or router to channel
  36, 40, 44 or 48. Those are allowed almost everywhere.

## License

GPL-2.0-or-later

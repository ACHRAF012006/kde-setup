#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
dest="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/achref-dashboard"
bash ensure-appearance.sh
# Preserve the previous installed files and local preferences before an upgrade.
if [[ -f "$dest/shell.qml" ]]; then
    backups="${XDG_STATE_HOME:-$HOME/.local/state}/kde-setup/dashboard"
    mkdir -p "$backups"
    backup=$(mktemp -d "$backups/previous.XXXXXX")
    cp -a "$dest/." "$backup/"
    echo "Previous Notch configuration saved to $backup"
fi
mkdir -p "$dest"
cp restart-dashboard.sh "$dest/"
cp achref-dashboard/*.qml achref-dashboard/*.conf achref-dashboard/DashboardLayout.js achref-dashboard/timer-chime.wav achref-dashboard/fullscreen.{py,js} achref-dashboard/shortcut.js "$dest/"
if [[ ! -f "$dest/config.json" ]]; then
    cp achref-dashboard/config.json "$dest/"
fi
if [[ -f "${STORE_CUSTOM_FILE:-}" ]]; then
    bash configure.sh "$STORE_CUSTOM_FILE" --no-restart
fi

mkdir -p "$HOME/.config/autostart"
cat > "$HOME/.config/autostart/achref-dashboard.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Notch
Comment=Hover the notch at the top centre of the screen
Exec=bash "$dest/restart-dashboard.sh" start
Icon=view-app-grid-symbolic
X-KDE-autostart-phase=2
DESKTOP

# ---- the notch shows volume / mic / Bluetooth / Wi-Fi pop-ups, so hide Plasma's own
# (Plasma 6.8 has no setting for it: a KWin rule makes its on-screen display window fully transparent)
rule=achref-hide-plasma-osd
kw() { kwriteconfig6 --file kwinrulesrc --group "$rule" "$@"; }
kw --key Description "Hide Plasma's on-screen display (the Notch shows it instead)"
kw --key wmclass org.kde.plasmashell
kw --key wmclassmatch 1
kw --key types 65536
for k in opacityactive opacityinactive; do kw --key "$k" 0; kw --key "${k}rule" 2; done
rules=$(kreadconfig6 --file kwinrulesrc --group General --key rules)
if [[ ",$rules," != *",$rule,"* ]]; then
    rules="${rules:+$rules,}$rule"
    kwriteconfig6 --file kwinrulesrc --group General --key rules "$rules"
    kwriteconfig6 --file kwinrulesrc --group General --key count "$(tr ',' '\n' <<<"$rules" | grep -c .)"
fi
qdbus6 org.kde.KWin /KWin reconfigure >/dev/null 2>&1 || true
# older versions of this item set this; it does nothing in Plasma 6.8
kwriteconfig6 --file plasmarc --group OSD --key Enabled --delete

# (re)start it now
bash restart-dashboard.sh restart
# Dashboard 1.5.0 came with its own volume / network tray icons. They're separate items now
# (Sound Mixer, Network): if they aren't installed, give the tray Plasma's icons back.
old_vol="$HOME/.local/share/plasma/plasmoids/org.achref.dashboard.volume"
old_net="$HOME/.local/share/plasma/plasmoids/org.achref.dashboard.network"
if [[ -d "$old_vol" || -d "$old_net" ]]; then
    plasmoids="$HOME/.local/share/plasma/plasmoids"
    vol=org.kde.plasma.volume; [[ -d "$plasmoids/org.achref.soundpanel.tray" ]] && vol=org.achref.soundpanel.tray
    net=org.kde.plasma.networkmanagement; [[ -d "$plasmoids/org.achref.networkpanel.tray" ]] && net=org.achref.networkpanel.tray
    qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "
var map = { 'org.achref.dashboard.volume': '$vol', 'org.achref.dashboard.network': '$net' };
panels().forEach(function (p) {
  p.widgets('org.kde.plasma.systemtray').forEach(function (t) {
    t.currentConfigGroup = ['General'];
    var items = t.readConfig('extraItems', []);
    if (typeof items === 'string') items = items.split(',');
    items = items.map(function (i) { return map[i] || i; });
    var seen = {}; items = items.filter(function (i) { if (seen[i]) return false; seen[i] = true; return true; });
    t.writeConfig('extraItems', items);
  });
});" >/dev/null 2>&1 || true
    rm -rf "$old_vol" "$old_net"
    if [[ -n "${STORE_PLASMA_RESTART_REQUEST:-}" ]]; then
        touch "$STORE_PLASMA_RESTART_REQUEST"
    else
        systemctl --user restart plasma-plasmashell.service >/dev/null 2>&1 || true
    fi
fi

echo "Notch is running: hover the notch at the top centre of your screen."
echo "Want matching volume and network pop-ups? Install Sound Mixer and Network."
echo "Enable Meta+Shift+N in Customize → Notch → Visibility. Custom command:"
echo "  qs -c achref-dashboard ipc call dashboard toggle"

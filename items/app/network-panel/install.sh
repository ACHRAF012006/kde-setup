#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
# replace tray icons: pairs of "from=to" plugin ids, then restart Plasma so the tray reloads
tray_swap() {
    local js="var map = {"
    for pair in "$@"; do js+="\"${pair%%=*}\": \"${pair#*=}\","; done
    js+='};
panels().forEach(function (p) {
  p.widgets("org.kde.plasma.systemtray").forEach(function (t) {
    t.currentConfigGroup = ["General"];
    var items = t.readConfig("extraItems", []);
    if (typeof items === "string") items = items.split(",");
    items = items.map(function (i) { return map[i] || i; });
    var seen = {}; items = items.filter(function (i) { if (seen[i]) return false; seen[i] = true; return true; });
    t.writeConfig("extraItems", items);
  });
});'
    qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "$js" >/dev/null 2>&1 || true
    systemctl --user restart plasma-plasmashell.service >/dev/null 2>&1 || true
}

dest="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/achref-network"
rm -rf "$dest"; mkdir -p "$dest"
cp achref-network/* "$dest/"

mkdir -p "$HOME/.local/share/plasma/plasmoids"
rm -rf "$HOME/.local/share/plasma/plasmoids/org.achref.networkpanel.tray"
cp -r plasmoid/org.achref.networkpanel.tray "$HOME/.local/share/plasma/plasmoids/"
# the version of this icon that used to come with the dashboard
rm -rf "$HOME/.local/share/plasma/plasmoids/org.achref.dashboard.network"

mkdir -p "$HOME/.config/autostart"
cat > "$HOME/.config/autostart/achref-network.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Network Panel
Comment=The panel behind the network icon in the system tray
Exec=qs -c achref-network
Icon=network-wired-activated
NoDisplay=true
X-KDE-autostart-phase=2
DESKTOP

qs -c achref-network kill >/dev/null 2>&1 || true
setsid -f qs -c achref-network >/dev/null 2>&1 < /dev/null

tray_swap "org.kde.plasma.networkmanagement=org.achref.networkpanel.tray" "org.achref.dashboard.network=org.achref.networkpanel.tray"
echo "Network Panel installed: click the network icon in the system tray."

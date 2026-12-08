#!/usr/bin/env bash
set -euo pipefail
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

qs -c achref-network kill >/dev/null 2>&1 || true
rm -rf "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/achref-network"
rm -f "$HOME/.config/autostart/achref-network.desktop"
tray_swap "org.achref.networkpanel.tray=org.kde.plasma.networkmanagement"
rm -rf "$HOME/.local/share/plasma/plasmoids/org.achref.networkpanel.tray"
echo "Network Panel removed: Plasma's own icon is back in the tray."

#!/usr/bin/env bash
set -euo pipefail
qs -c achref-dashboard kill >/dev/null 2>&1 || true
rm -f "$HOME/.config/autostart/achref-dashboard.desktop"
rm -rf "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/achref-dashboard"

# Plasma's own volume and network tray icons back
qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript '
var map = { "org.achref.dashboard.volume": "org.kde.plasma.volume", "org.achref.dashboard.network": "org.kde.plasma.networkmanagement" };
panels().forEach(function (p) {
  p.widgets("org.kde.plasma.systemtray").forEach(function (t) {
    t.currentConfigGroup = ["General"];
    var items = t.readConfig("extraItems", []);
    if (typeof items === "string") items = items.split(",");
    items = items.map(function (i) { return map[i] || i; });
    var seen = {}; items = items.filter(function (i) { if (seen[i]) return false; seen[i] = true; return true; });
    t.writeConfig("extraItems", items);
  });
});' >/dev/null 2>&1 || true
rm -rf "$HOME/.local/share/plasma/plasmoids/org.achref.dashboard.volume" "$HOME/.local/share/plasma/plasmoids/org.achref.dashboard.network"

# Plasma's on-screen display back
rule=achref-hide-plasma-osd
kwriteconfig6 --file kwinrulesrc --group "$rule" --delete-group 2>/dev/null || \
    sed -i "/^\[$rule\]/,/^\[/{/^\[$rule\]/d;/^\[/!d}" "$HOME/.config/kwinrulesrc"
rules=$(kreadconfig6 --file kwinrulesrc --group General --key rules | tr ',' '\n' | grep -vx "$rule" | paste -sd, -)
kwriteconfig6 --file kwinrulesrc --group General --key rules "$rules"
kwriteconfig6 --file kwinrulesrc --group General --key count "$(tr ',' '\n' <<<"$rules" | grep -c . || true)"
qdbus6 org.kde.KWin /KWin reconfigure >/dev/null 2>&1 || true

systemctl --user restart plasma-plasmashell.service >/dev/null 2>&1 || true
echo "Top Dashboard removed."

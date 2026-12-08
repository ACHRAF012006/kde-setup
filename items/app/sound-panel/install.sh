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

dest="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/achref-sound"
rm -rf "$dest"; mkdir -p "$dest"
cp achref-sound/* "$dest/"

mkdir -p "$HOME/.local/share/plasma/plasmoids"
rm -rf "$HOME/.local/share/plasma/plasmoids/org.achref.soundpanel.tray"
cp -r plasmoid/org.achref.soundpanel.tray "$HOME/.local/share/plasma/plasmoids/"
# the version of this icon that used to come with the dashboard
rm -rf "$HOME/.local/share/plasma/plasmoids/org.achref.dashboard.volume"

mkdir -p "$HOME/.config/autostart"
cat > "$HOME/.config/autostart/achref-sound.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Sound Mixer
Comment=The panel behind the sound icon in the system tray
Exec=qs -c achref-sound
Icon=audio-volume-high
NoDisplay=true
X-KDE-autostart-phase=2
DESKTOP

qs -c achref-sound kill >/dev/null 2>&1 || true
setsid -f qs -c achref-sound >/dev/null 2>&1 < /dev/null

tray_swap "org.kde.plasma.volume=org.achref.soundpanel.tray" "org.achref.dashboard.volume=org.achref.soundpanel.tray"
echo "Sound Mixer installed: click the sound icon in the system tray."

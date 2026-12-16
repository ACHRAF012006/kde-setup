#!/usr/bin/env bash
# Helpers for the tray panel items' install.sh / uninstall.sh (sourced, run from the item folder).

# tray_swap "from=to" ...: replace tray entries in every system tray; restart Plasma only if one changed
tray_swap() {
    local js="var map = {"
    for pair in "$@"; do js+="\"${pair%%=*}\": \"${pair#*=}\","; done
    js+='};
var changed = false;
panels().forEach(function (p) {
  p.widgets("org.kde.plasma.systemtray").forEach(function (t) {
    t.currentConfigGroup = ["General"];
    var items = t.readConfig("extraItems", []);
    if (typeof items === "string") items = items.split(",");
    var before = items.join(",");
    items = items.map(function (i) { return map[i] || i; });
    var seen = {}; items = items.filter(function (i) { if (seen[i]) return false; seen[i] = true; return true; });
    if (items.join(",") !== before) { t.writeConfig("extraItems", items); changed = true; }
  });
});
print(changed ? "changed" : "same");'
    local out
    out=$(qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "$js" 2>/dev/null || true)
    if [[ "$out" == *changed* ]]; then
        if [[ -n "${STORE_PLASMA_RESTART_REQUEST:-}" ]]; then
            touch "$STORE_PLASMA_RESTART_REQUEST"
        else
            systemctl --user restart plasma-plasmashell.service >/dev/null 2>&1 || true
        fi
    fi
}

# install_plasmoid <folder>: (re)install a tray icon plasmoid for this user
install_plasmoid() {
    local dir="$HOME/.local/share/plasma/plasmoids"
    mkdir -p "$dir"
    rm -rf "$dir/$(basename "$1")"
    cp -r "$1" "$dir/"
}
remove_plasmoid() { rm -rf "$HOME/.local/share/plasma/plasmoids/$1"; }

# drop_old_config <name>: a panel from before the shared tray program (its own Quickshell config)
drop_old_config() {
    qs -c "$1" kill >/dev/null 2>&1 || true
    rm -rf "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/$1" "$HOME/.config/autostart/$1.desktop"
}

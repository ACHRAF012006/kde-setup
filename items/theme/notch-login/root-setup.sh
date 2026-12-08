#!/usr/bin/env bash
# Runs as root (through pkexec) from install.sh.
#   root-setup.sh <theme dir> <wallpaper or ""> <user> <avatar or ""> <cursor theme or "">
set -euo pipefail
src="$1" wall="$2" user="$3" face="$4" cursor="$5"
theme=/usr/share/sddm/themes/achref-notch

pacman -S --needed --noconfirm sddm layer-shell-qt >/dev/null

rm -rf "$theme"
mkdir -p "$theme"
cp -r "$src"/. "$theme/"
if [[ -n "$wall" && -f "$wall" ]]; then cp "$wall" "$theme/background.jpg"; fi
chmod -R a+rX "$theme"

# the avatar SDDM shows for this user
if [[ -n "$face" && -f "$face" ]]; then
    install -Dm644 "$face" "/var/lib/AccountsService/icons/$user"
    install -Dm644 "$face" "/usr/share/sddm/faces/$user.face.icon"
fi

mkdir -p /etc/sddm.conf.d
cat > /etc/sddm.conf.d/10-achref-notch.conf <<CONF
# written by the Setup Store item theme/notch-login
[General]
DisplayServer=wayland
GreeterEnvironment=QT_WAYLAND_SHELL_INTEGRATION=layer-shell

[Wayland]
CompositorCommand=kwin_wayland --drm --no-lockscreen --no-global-shortcuts --locale1

[Theme]
Current=achref-notch
${cursor:+CursorTheme=$cursor}
Font=Noto Sans
CONF

# switch login managers (takes effect at the next boot; the running session is left alone)
current=$(basename "$(readlink -f /etc/systemd/system/display-manager.service 2>/dev/null)" .service || true)
if [[ "$current" != "sddm" ]]; then
    [[ -n "$current" && "$current" != "display-manager" ]] && echo "$current" > /etc/sddm.conf.d/.previous-display-manager
    [[ -n "$current" && "$current" != "display-manager" ]] && systemctl disable "$current.service" >/dev/null 2>&1 || true
    systemctl enable -f sddm.service >/dev/null
fi
echo "root setup done"

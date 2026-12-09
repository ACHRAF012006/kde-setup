#!/usr/bin/env bash
# Runs as root (through pkexec) from install.sh.
#   root-setup.sh <theme dir> <wallpaper or ""> <user> <avatar or ""> <cursor theme or ""> [Appearance choices .json]
set -euo pipefail
src="$1" wall="$2" user="$3" face="$4" cursor="$5" custom="${6:-}"
theme=/usr/share/sddm/themes/achref-notch

pacman -S --needed --noconfirm sddm layer-shell-qt inter-font >/dev/null

rm -rf "$theme"
mkdir -p "$theme"
cp -r "$src"/. "$theme/"
if [[ -n "$wall" && -f "$wall" ]]; then cp "$wall" "$theme/background.jpg"; fi
[[ -n "$custom" && -f "$custom" ]] && bash "$(dirname "$0")/apply-look.sh" "$custom" login "$theme" "$wall"
chmod -R a+rX "$theme"

# fingerprint login, when the fingerprint service is installed (laptops with a reader):
#  - right password: logs in as usual (and unlocks KWallet)
#  - empty or wrong password: asks for a finger (one try, 15 s), then falls back to the password check
pam=/etc/pam.d/sddm
begin="# >>> achref-notch fingerprint"
end="# <<< achref-notch fingerprint"
sed -i "/^$begin/,/^$end/d" "$pam"
if command -v fprintd-verify >/dev/null 2>&1 && [[ -f /usr/lib/security/pam_fprintd.so ]]; then
    block="$begin\nauth       [success=1 default=ignore]  pam_unix.so try_first_pass nullok nodelay\nauth       sufficient                  pam_fprintd.so max-tries=1 timeout=15\n$end"
    sed -i "0,/^auth[[:space:]]\+include[[:space:]]\+system-login/s//$block\n&/" "$pam"
    sed -i 's/^fingerprint=.*/fingerprint=true/' "$theme/theme.conf"
    echo "fingerprint login: on"
else
    sed -i 's/^fingerprint=.*/fingerprint=false/' "$theme/theme.conf"
fi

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
Font=Inter
CONF

# switch login managers (takes effect at the next boot; the running session is left alone)
current=$(basename "$(readlink -f /etc/systemd/system/display-manager.service 2>/dev/null)" .service || true)
if [[ "$current" != "sddm" ]]; then
    [[ -n "$current" && "$current" != "display-manager" ]] && echo "$current" > /etc/sddm.conf.d/.previous-display-manager
    [[ -n "$current" && "$current" != "display-manager" ]] && systemctl disable "$current.service" >/dev/null 2>&1 || true
    systemctl enable -f sddm.service >/dev/null
fi
echo "root setup done"

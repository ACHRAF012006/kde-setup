#!/usr/bin/env bash
# Runs as root (through pkexec) from install.sh.
#   root-setup.sh <theme dir> <wallpaper or ""> <user> <avatar or ""> <cursor theme or ""> [Appearance choices .json]
set -euo pipefail
src="$1" wall="$2" user="$3" face="$4" cursor="$5" custom="${6:-}"
theme=/usr/share/sddm/themes/achref-notch

config=/etc/sddm.conf.d/10-achref-notch.conf
pam=/etc/pam.d/sddm
managed=false
if [[ -d "$theme" && -f "$config" ]] && grep -qx 'Current=achref-notch' "$config"; then
    managed=true
fi

if ! $managed; then
    pacman -S --needed --noconfirm sddm layer-shell-qt inter-font >/dev/null
fi

theme_parent="$(dirname "$theme")"
mkdir -p "$theme_parent"
stage="$(mktemp -d "$theme_parent/.achref-notch.XXXXXX")"
trap 'rm -rf -- "$stage"' EXIT
cp -r "$src"/. "$stage/"
if [[ -d "$theme" ]]; then
    python3 "$(dirname "$0")/appearance.py" --carry login "$theme" "$stage"
elif [[ -n "$wall" && -f "$wall" ]]; then
    cp "$wall" "$stage/background.jpg"
fi
if [[ -n "$custom" && -f "$custom" ]]; then
    bash "$(dirname "$0")/apply-look.sh" "$custom" login "$stage" "$wall"
fi
if $managed && grep -qsx 'fingerprint=true' "$theme/theme.conf"; then
    sed -i 's/^fingerprint=.*/fingerprint=true/' "$stage/theme.conf"
fi
chmod -R a+rX "$stage"

backup_parent=/var/lib/setup-store/notch-login
install -d -m700 "$backup_parent"
backup="$(mktemp -d "$backup_parent/backup.XXXXXX")"
for file in "$config" "$pam" /etc/sddm.conf.d/.previous-display-manager /etc/systemd/system/display-manager.service; do
    [[ ! -e "$file" && ! -L "$file" ]] || cp -a "$file" "$backup/"
done
if [[ -d "$theme" ]]; then
    cp -a "$theme" "$backup/"
    mv -T "$theme" "$stage.previous"
fi
if ! mv -T "$stage" "$theme"; then
    [[ ! -d "$stage.previous" ]] || mv -T "$stage.previous" "$theme"
    exit 1
fi
[[ ! -d "$stage.previous" ]] || rm -rf -- "$stage.previous"
echo "Previous login screen and configuration saved in $backup"

# An appearance upgrade must never rewire the login manager or authentication.
if $managed; then
    echo "Login theme updated."
    exit 0
fi

# fingerprint login, when the fingerprint service is installed (laptops with a reader):
#  - right password: logs in as usual (and unlocks KWallet)
#  - empty or wrong password: asks for a finger (one try, 15 s), then falls back to the password check
if command -v fprintd-verify >/dev/null 2>&1 && [[ -f /usr/lib/security/pam_fprintd.so ]] &&
    bash "$(dirname "$0")/pam-fingerprint.sh" install "$pam"; then
    sed -i 's/^fingerprint=.*/fingerprint=true/' "$theme/theme.conf"
    echo "Fingerprint login enabled."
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
    if ! systemctl enable -f sddm.service >/dev/null; then
        if [[ -n "$current" && "$current" != "display-manager" ]]; then
            systemctl enable -f "$current.service" >/dev/null || true
        fi
        echo "Could not enable SDDM. See the recorded backup before restarting." >&2
        exit 1
    fi
fi
echo "root setup done"

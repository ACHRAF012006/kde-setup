#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

# your desktop wallpaper becomes the login background
wall=""
wall="$(bash desktop-wallpaper.sh)"

face=""
for f in "$HOME/.face.icon" "$HOME/.face"; do [[ -f "$f" ]] && { face="$f"; break; }; done
cursor=$(kreadconfig6 --file kcminputrc --group Mouse --key cursorTheme 2>/dev/null || true)

# ---- the lock screen: the same screen, for when you lock the session (no password needed for this part)
lockdir="$HOME/.local/share/plasma/shells/org.achref.notchlock"
lock_parent="$(dirname "$lockdir")"
mkdir -p "$lock_parent"
stage="$(mktemp -d "$lock_parent/.notchlock.XXXXXX")"
trap 'rm -rf -- "$stage"' EXIT
staged_lock="$stage/contents/lockscreen"
cp -r lockscreen/. "$stage/"
cp achref-notch/Main.qml "$staged_lock/Main.qml"
fp=false; command -v fprintd-verify >/dev/null 2>&1 && fp=true
sed -i "s/@FINGERPRINT@/$fp/" "$staged_lock/LockScreen.qml"
if [[ -d "$lockdir" ]]; then
    python3 appearance.py --carry lock "$lockdir/contents/lockscreen" "$staged_lock"
elif [[ -n "$wall" ]]; then
    cp "$wall" "$staged_lock/background.jpg"
fi
custom="${STORE_CUSTOM_FILE:-}"
if [[ -n "$custom" && -f "$custom" ]]; then
    bash apply-look.sh "$custom" lock "$staged_lock" "$wall"
fi

echo "Installing the login screen (asks for your password)…"
root=pkexec
[[ -z "${WAYLAND_DISPLAY:-}${DISPLAY:-}" ]] && root=sudo
"$root" bash "$PWD/root-setup.sh" "$PWD/achref-notch" "$wall" "$USER" "$face" "$cursor" "$custom"

dropin="$HOME/.config/systemd/user/plasma-kwin_wayland.service.d"
backup_parent="${XDG_STATE_HOME:-$HOME/.local/state}/setup-store/notch-login"
mkdir -p "$backup_parent" "$dropin"
backup="$(mktemp -d "$backup_parent/backup.XXXXXX")"
if [[ -f "$dropin/achref-notchlock.conf" ]]; then
    cp -p "$dropin/achref-notchlock.conf" "$backup/"
fi
if [[ -d "$lockdir" ]]; then
    cp -a "$lockdir" "$backup/"
    mv -T "$lockdir" "$stage.previous"
fi
if ! mv -T "$stage" "$lockdir"; then
    [[ ! -d "$stage.previous" ]] || mv -T "$stage.previous" "$lockdir"
    exit 1
fi
[[ ! -d "$stage.previous" ]] || rm -rf -- "$stage.previous"
dropin_stage="$(mktemp "$dropin/.achref-notchlock.XXXXXX")"
printf '[Service]\nEnvironment=PLASMA_DEFAULT_SHELL=org.achref.notchlock\n' > "$dropin_stage"
mv -f "$dropin_stage" "$dropin/achref-notchlock.conf"
systemctl --user daemon-reload || true
echo "Previous lock screen saved in $backup"

echo "Done. The new login and lock screens appear the next time you start the computer."
if command -v fprintd-verify >/dev/null 2>&1; then
    echo "Fingerprint login is on: leave the password empty, press Enter and touch the reader."
    echo "(A fingerprint login can't unlock KWallet; sign in with your password when you need it.)"
fi
echo "If it ever fails to show, press Ctrl+Alt+F3, sign in, and run:"
echo "  sudo systemctl enable -f plasmalogin && sudo reboot"

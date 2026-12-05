#!/usr/bin/env bash
# Restore my KDE Plasma 6 setup on a new machine (Arch-based: CachyOS / Arch / EndeavourOS).
#
#   ./install.sh               packages + themes + scripts + settings
#   ./install.sh --layout      ...also restore my panels/widgets layout
#   ./install.sh --no-packages skip installing packages
#
# Run it from inside a Plasma session. Existing files are backed up first.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WITH_LAYOUT=0
SKIP_PACKAGES=0
for arg in "$@"; do
    case "$arg" in
        --layout) WITH_LAYOUT=1 ;;
        --no-packages) SKIP_PACKAGES=1 ;;
        -h|--help) sed -n '2,9p' "$0"; exit 0 ;;
        *) echo "Unknown option: $arg" >&2; exit 1 ;;
    esac
done

PACMAN_PKGS=(papirus-icon-theme capitaine-cursors ttf-jetbrains-mono-nerd)
AUR_PKGS=(darkly)   # Darkly app style + window decoration + Plasma theme

info() { printf '\e[1;34m::\e[0m %s\n' "$*"; }
warn() { printf '\e[1;33m!!\e[0m %s\n' "$*"; }
in_plasma() { command -v qdbus6 >/dev/null && qdbus6 org.kde.KWin /KWin >/dev/null 2>&1; }

# ---------------------------------------------------------------- packages
if (( ! SKIP_PACKAGES )); then
    if command -v pacman >/dev/null; then
        info "Installing packages: ${PACMAN_PKGS[*]}"
        sudo pacman -S --needed --noconfirm "${PACMAN_PKGS[@]}"
        helper="$(command -v paru || command -v yay || true)"
        if [[ -n "$helper" ]]; then
            info "Installing AUR packages: ${AUR_PKGS[*]}"
            "$helper" -S --needed --noconfirm "${AUR_PKGS[@]}"
        else
            warn "No AUR helper (paru/yay) found. Install these yourself: ${AUR_PKGS[*]}"
        fi
    else
        warn "Not an Arch-based system. Install these yourself: ${PACMAN_PKGS[*]} ${AUR_PKGS[*]}"
    fi
fi

# ---------------------------------------------------------------- backup
BACKUP="$HOME/.kde-setup-backup-$(date +%Y%m%d-%H%M%S)"
info "Backing up current files to $BACKUP"
mkdir -p "$BACKUP/.config"
(cd "$REPO/home" && find . -type f) | while read -r f; do
    if [[ -e "$HOME/$f" ]]; then
        mkdir -p "$BACKUP/$(dirname "$f")"
        cp -a "$HOME/$f" "$BACKUP/$f"
    fi
done
for c in kdeglobals kwinrc kcminputrc plasmarc plasmashellrc plasma-org.kde.plasma.desktop-appletsrc; do
    [[ -f "$HOME/.config/$c" ]] && cp -a "$HOME/.config/$c" "$BACKUP/.config/"
done

# ---------------------------------------------------------------- files
info "Installing KWin scripts, effect, global themes, colour schemes"
cp -a "$REPO/home/." "$HOME/"

WALLDIR="$HOME/Pictures/Wallpapers/kde-setup"
mkdir -p "$WALLDIR"
cp -a "$REPO/wallpapers/." "$WALLDIR/"

# ---------------------------------------------------------------- settings
info "Applying settings"
kw() { kwriteconfig6 "$@"; }

# fonts / rendering / animation speed
kw --file kdeglobals --group General --key fixed "JetBrainsMono Nerd Font,10,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"
kw --file kdeglobals --group General --key XftAntialias true
kw --file kdeglobals --group General --key XftHintStyle hintslight
kw --file kdeglobals --group General --key XftSubPixel rgb
kw --file kdeglobals --group KDE --key AnimationDurationFactor 0.75

# light/dark toggle switches between my own global themes
kw --file kdeglobals --group KDE --key DefaultDarkLookAndFeel org.achref.cleandark.desktop
kw --file kdeglobals --group KDE --key DefaultLightLookAndFeel org.achref.cleanlight.desktop

# KWin effects and scripts
for p in blur wobblywindows squash kzones winsnap snapwobble; do
    kw --file kwinrc --group Plugins --key "${p}Enabled" true
done
for p in magiclamp; do
    kw --file kwinrc --group Plugins --key "${p}Enabled" false
done
kw --file kwinrc --group Effect-blur --key BlurStrength 9
kw --file kwinrc --group Effect-blur --key NoiseStrength 1
kw --file kwinrc --group Effect-blur --key Saturation 204
kw --file kwinrc --group Windows --key SnapOnlyWhenOverlapping true
# Snap Layouts: maximize-button position for the Darkly decoration
kw --file kwinrc --group Script-winsnap --key buttonWidth 24
kw --file kwinrc --group Script-winsnap --key buttonOffset 5

if ! in_plasma; then
    warn "Not running inside a Plasma session: files and settings are in place,"
    warn "log in to Plasma and run './install.sh --no-packages' again to apply the theme."
    exit 0
fi

# global theme: colours, icons, cursor, Darkly style/decoration/Plasma theme
plasma-apply-lookandfeel -a org.achref.cleandark.desktop

# ---------------------------------------------------------------- layout
if (( WITH_LAYOUT )); then
    info "Restoring panel layout (plasmashell restarts)"
    systemctl --user stop plasma-plasmashell.service
    for c in plasma-org.kde.plasma.desktop-appletsrc plasmashellrc; do
        sed "s|/home/achref|$HOME|g" "$REPO/layout/$c" > "$HOME/.config/$c"
    done
    systemctl --user start plasma-plasmashell.service
    sleep 4
else
    # keep the existing layout, just make the panels floating and a bit taller
    qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript \
        'panels().forEach(function(p){ p.floating = true; p.height = 38; })' >/dev/null || true
fi

for img in "$WALLDIR"/*; do
    plasma-apply-wallpaperimage "$img" >/dev/null 2>&1 || true
    break
done

qdbus6 org.kde.KWin /KWin reconfigure

info "Done. Backup of your old files: $BACKUP"
info "Log out and back in so every app picks up the new theme."

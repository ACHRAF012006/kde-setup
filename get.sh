#!/usr/bin/env bash
# Install Setup Store:
#   curl -fsSL https://raw.githubusercontent.com/ACHRAF012006/kde-setup/main/get.sh | bash
set -euo pipefail

REPO="${SETUP_STORE_REPO:-ACHRAF012006/kde-setup}"
APP="$HOME/.local/share/setup-store/app"

echo ":: Installing Setup Store from github.com/$REPO"

# This bootstrap runs under Bash, including when launched from Fish.
if [[ -r /etc/os-release ]]; then
    # shellcheck source=/dev/null
    . /etc/os-release
    echo ":: Detected ${PRETTY_NAME:-${ID:-Linux}}"
    if [[ ${ID:-} != arch && ${ID:-} != cachyos && " ${ID_LIKE:-} " != *" arch "* ]]; then
        echo "!! Setup Store targets Arch-based systems. Check compatibility before installing items."
    fi
fi
if command -v pacman >/dev/null; then
    missing=()
    for p in git python python-pyqt6 kirigami qt6-declarative qqc2-desktop-style breeze-icons polkit github-cli; do
        pacman -Q "$p" >/dev/null 2>&1 || missing+=("$p")
    done
    if (( ${#missing[@]} )); then
        echo ":: Installing dependencies: ${missing[*]}"
        sudo /usr/bin/pacman -S --needed -- "${missing[@]}" </dev/tty
    fi
else
    echo "!! Not an Arch-based system: make sure git, Python 3, PyQt6 and Kirigami (KF6) are installed."
fi

if [[ -d "$APP/.git" ]]; then
    # already installed: jump straight to the newest version (works on old shallow copies too)
    echo ":: Updating Setup Store"
    if [[ -n $(git -C "$APP" status --porcelain) ]]; then
        echo "!! Local changes in $APP. Save them before updating." >&2
        exit 1
    fi
    git -C "$APP" fetch --quiet --depth 1 "https://github.com/$REPO.git" main
    git -C "$APP" reset --quiet --hard FETCH_HEAD
else
    git clone --quiet --depth 1 --branch main "https://github.com/$REPO.git" "$APP"
fi

mkdir -p "$HOME/.local/bin" "$HOME/.local/share/applications" "$HOME/.config"
[[ -f "$HOME/.config/setup-store.json" ]] || printf '{"repo": "%s"}\n' "$REPO" > "$HOME/.config/setup-store.json"

cat > "$HOME/.local/bin/setup-store" <<LAUNCHER
#!/usr/bin/env bash
# keep the store app itself up to date (quietly, never blocks for long)
if [[ -z "\${SETUP_STORE_LOCAL_REPO:-}" ]] && timeout 5 git -C "$APP" fetch --quiet --depth 1 origin main >/dev/null 2>&1 \\
   && [[ -z "\$(git -C "$APP" status --porcelain)" ]]; then
    git -C "$APP" reset --quiet --hard FETCH_HEAD
fi
PYTHONPATH="$APP" exec python3 -m store "\$@"
LAUNCHER
chmod +x "$HOME/.local/bin/setup-store"

cat > "$HOME/.local/share/applications/setup-store.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Setup Store
GenericName=Customization Store
Comment=Browse complete KDE Plasma themes and individual desktop components
Exec=$HOME/.local/bin/setup-store
Icon=plasmadiscover
Categories=Settings;DesktopSettings;PackageManager;
Keywords=kde;plasma;theme;kwin;script;store;
DESKTOP
update-desktop-database "$HOME/.local/share/applications" >/dev/null 2>&1 || true

echo ":: Done. Open \"Setup Store\" from your app launcher, or run: setup-store"
echo "   Command line: setup-store list | preview <item> | install <item> | remove <item> | update | self-update"

#!/usr/bin/env bash
# Install Setup Store:
#   curl -fsSL https://raw.githubusercontent.com/ACHRAF012006/kde-setup/main/get.sh | bash
set -euo pipefail

REPO="${SETUP_STORE_REPO:-ACHRAF012006/kde-setup}"
APP="$HOME/.local/share/setup-store/app"

echo ":: Installing Setup Store from github.com/$REPO"

if command -v pacman >/dev/null; then
    missing=()
    for p in git python python-pyqt6 kirigami github-cli; do pacman -Q "$p" >/dev/null 2>&1 || missing+=("$p"); done
    if (( ${#missing[@]} )); then
        echo ":: Installing dependencies: ${missing[*]}"
        sudo pacman -S --needed --noconfirm "${missing[@]}"
    fi
else
    echo "!! Not an Arch-based system: make sure git, Python 3, PyQt6 and Kirigami (KF6) are installed."
fi

if [[ -d "$APP/.git" ]]; then
    # already installed: jump straight to the newest version (works on old shallow copies too)
    echo ":: Updating Setup Store"
    git -C "$APP" fetch --quiet --depth 1 "https://github.com/$REPO.git" main
    git -C "$APP" reset --quiet --hard FETCH_HEAD
else
    rm -rf "$APP"
    git clone --quiet --depth 1 --branch main "https://github.com/$REPO.git" "$APP"
fi

mkdir -p "$HOME/.local/bin" "$HOME/.local/share/applications" "$HOME/.config"
[[ -f "$HOME/.config/setup-store.json" ]] || printf '{"repo": "%s"}\n' "$REPO" > "$HOME/.config/setup-store.json"

cat > "$HOME/.local/bin/setup-store" <<LAUNCHER
#!/usr/bin/env bash
# keep the store app itself up to date (quietly, never blocks for long)
if timeout 5 git -C "$APP" fetch --quiet --depth 1 origin main >/dev/null 2>&1 \\
   && [[ -z "\$(git -C "$APP" status --porcelain --untracked-files=no)" ]]; then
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
Comment=Install KDE Plasma themes, KWin scripts, effects and setups
Exec=$HOME/.local/bin/setup-store
Icon=plasmadiscover
Categories=System;Settings;PackageManager;
Keywords=kde;plasma;theme;kwin;script;store;
DESKTOP
update-desktop-database "$HOME/.local/share/applications" >/dev/null 2>&1 || true

echo ":: Done. Open \"Setup Store\" from your app launcher, or run: setup-store"
echo "   Command line: setup-store list | install <item> | remove <item> | update | self-update"

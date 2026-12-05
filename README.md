# Setup Store

A small app store for KDE Plasma 6 customizations: themes, KWin scripts, effects, wallpapers and complete setups. Each item lives on its own branch of this repository, and the store finds them automatically.

## Install

```bash
curl -fsSL https://raw.githubusercontent.com/ACHRAF012006/kde-setup/main/get.sh | bash
```

Then open **Setup Store** from your app launcher. It needs an Arch-based distro (CachyOS, Arch, EndeavourOS). The installer adds `git`, `python-pyqt6` and `kirigami` if they're missing.

You can also use it from a terminal:

```bash
setup-store list                 # everything in the store (✓ installed, ↑ update available)
setup-store install ks/winsnap   # install an item and whatever it needs
setup-store remove ks/winsnap
setup-store update               # update everything installed
```

## How it works

- Every branch other than `main` is one store item. The part before the `/` is its category:

  | Prefix | Category |
  |---|---|
  | `app/` | Apps |
  | `ks/` | KWin Scripts |
  | `fx/` | Effects |
  | `theme/` | Themes |
  | `widget/` | Widgets |
  | `wall/` | Wallpapers |
  | `setup/` | Setups (bundles of other items plus settings) |

- The store lists branches with `git ls-remote`, so it needs no GitHub token and has no rate limit.
- Installing clones the branch, installs the packages it lists, installs anything in `requires`, then runs its `install.sh`. A new commit on a branch shows up as an update.
- What's installed is tracked in `~/.local/share/setup-store/installed.json`.
- The store app updates itself from `main` each time it starts.

## Add an item

```bash
tools/new-item.sh ks/my-script
```

That creates a branch containing:

```
store.json     name, description, icon, version, author, license, requires, packages
install.sh     copies files into $HOME and applies settings
uninstall.sh   optional: undoes install.sh
```

```json
{
  "name": "Snap Layouts",
  "description": "Windows 11 style snap layouts…",
  "icon": "view-split-left-right",
  "version": "1.2",
  "author": "achref",
  "license": "GPL-3.0-or-later",
  "requires": ["fx/snap-transition"],
  "packages": { "pacman": ["papirus-icon-theme"], "aur": ["darkly"] },
  "screenshot": "screenshot.png",
  "homepage": "https://…"
}
```

- `icon` is an icon-theme name, or a file in the branch such as `icon.png`.
- `install.sh` runs as you, never as root. Put system packages in `packages`: the store installs them with a password prompt (`pkexec`).

Push the branch and it appears in everyone's store on their next refresh.

## Use your own repository

Fork this repo, then point the store at your fork:

```bash
setup-store repo yourname/your-fork
```

Or install from it directly: `SETUP_STORE_REPO=yourname/your-fork bash get.sh`.

## Safety

Installing an item runs its `install.sh` on your computer. Only install from repositories you trust. In the app, **Install script** shows exactly what an item will run.

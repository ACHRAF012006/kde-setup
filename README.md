# Setup Store

An app store for KDE Plasma 6 customizations: themes, KWin scripts, effects, widgets, wallpapers and complete setups. Install with one click, and publish your own from the app.

## Install

```bash
curl -fsSL https://raw.githubusercontent.com/ACHRAF012006/kde-setup/main/get.sh | bash
```

Then open **Setup Store** from your app launcher. It needs an Arch-based distro (CachyOS, Arch, EndeavourOS). The installer adds `git`, `python-pyqt6`, `kirigami` and `github-cli` if they're missing.

### Update

The app updates itself: it shows **Update app** when there's a new version, and also grabs the newest one each time you open it. To update an older copy by hand (any version):

```bash
curl -fsSL https://raw.githubusercontent.com/ACHRAF012006/kde-setup/main/update.sh | bash
```

From a terminal:

```bash
setup-store list                 # ✓ installed, ↑ update available
setup-store install ks/winsnap   # installs it and whatever it needs
setup-store install --all        # everything in the store
setup-store remove ks/winsnap
setup-store update
setup-store self-update          # update the app itself (the app also has a button)
setup-store publish wallpaper ~/Pictures/sunset.jpg "Sunset" "Warm evening sky"
```

## How it's organised

Everything is on `main`, one folder per item:

```
items/<category>/<name>/
    store.json      name, description, icon, version, author, license, requires, packages
    install.sh      copies files into $HOME and applies settings (runs as you, never root)
    uninstall.sh    optional: undoes install.sh
    …the item's files
```

| Category | |
|---|---|
| `app` | Apps |
| `ks` | KWin Scripts |
| `fx` | Effects |
| `theme` | Themes: global themes, splash screens, colour schemes, Plasma themes, icons, cursors |
| `widget` | Widgets |
| `wall` | Wallpapers |
| `setup` | Setups: bundles of other items plus settings |

## Publishing

Click **Publish** in the app, pick the type (KWin script, effect, widget, global theme, splash screen, Plasma theme, colour scheme, icons, cursors or wallpaper), pick it from the list of things on your PC, and give it a name. The app writes `store.json`, `install.sh` and `uninstall.sh` for you. The first time, **Sign in to GitHub** opens a terminal for a one-time browser sign-in.

Where it goes depends on who you are:

| You are | Publishing… |
|---|---|
| The repo owner | commits straight to `main`. |
| A collaborator (the owner gave you write access) | commits to your own branch, `user/<your-login>`. The store shows community branches to everyone, marked with your name. |
| Anyone else | forks the repo to your account, pushes your item there and opens a pull request. Once the owner merges it, it's in the store. |

Publishing the same name again updates the item, and everyone who installed it gets an update.

## Use your own store

Fork this repo, then point the app at your fork with `setup-store repo yourname/your-fork`. You can also install straight from it with `SETUP_STORE_REPO=yourname/your-fork bash get.sh`.

## Safety

Installing an item runs its `install.sh` on your computer, so only use stores you trust. In the app, **Install script** shows exactly what an item will run.

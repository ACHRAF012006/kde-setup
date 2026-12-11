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

The Store app is on `main`. Each published item lives in a folder on its publisher branch:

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

The owner and collaborators with GitHub write access publish to their own `user/<github-login>` branch. Give your friend write access to let them publish. Both stores show publisher branches after refreshing, and **Download all** lets you install or update one publisher at a time.

Items already on `main` still appear as **Main catalog**. The Store can check hardware requirements declared by an item. Unsupported items are skipped in bulk installs, and their details offer a separate **Force install** action.

Publishing the same name again updates the item, and everyone who installed it gets an update.

## Use your own store

Fork this repo, then point the app at your fork with `setup-store repo yourname/your-fork`. You can also install straight from it with `SETUP_STORE_REPO=yourname/your-fork bash get.sh`.

## Safety

Installing an item runs its `install.sh` on your computer, so only use stores you trust. In the app, **Install script** shows exactly what an item will run.

## Preview a local release

Run this from the repository after committing the changes to its local `main`
branch:

```bash
SETUP_STORE_LOCAL_REPO="$PWD" python3 -m store
```

The Store reads the local Git branch, uses a separate catalog cache and keeps
your installed items and Appearance settings visible. Opening the catalog
doesn't apply a desktop change. Use item details to inspect the preview and
installation review, then update the items you want. Update **Notch** and the
tray apps together to use the shared desktop appearance settings.

### Rollback

- **Panel Layout** keeps the original widget configuration and records the last
  application in `${XDG_STATE_HOME:-$HOME/.local/state}/setup-store/panel-layout`.
  Use **Uninstall** on the item or run `bash items/setup/achref-panels/uninstall.sh`
  from this checkout to undo that layout change.
- **Login & Lock Screen** creates backups under
  `${XDG_STATE_HOME:-$HOME/.local/state}/setup-store/notch-login` and
  `/var/lib/setup-store/notch-login`. Prefer **Appearance** to change or reset
  animation settings. Keep the recorded backup paths before changing the active
  login manager or restoring authentication configuration.
- **Full Setup** keeps the original KDE motion keys in
  `${XDG_STATE_HOME:-$HOME/.local/state}/kde-setup/full-setup-motion.tsv`. Run
  `bash items/setup/achref/motion.sh restore` to restore just those keys.
- **Clean Theme** can reapply the recorded global theme with
  `bash items/theme/clean/configure.sh --restore`. This changes the active theme
  and keeps the Clean packages installed.
- **Notch** backs up the previous dashboard files under
  `${XDG_STATE_HOME:-$HOME/.local/state}/kde-setup/dashboard/previous.*`.
  Quit Notch before restoring a backup into
  `${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/achref-dashboard`, then start it
  again. Reset **Notch → Appearance** to restore the default shared palette,
  panel opacity, and motion.

# Setup Store

Browse and install KDE Plasma 6 customizations on Arch-based Linux. Start with a complete desktop or pick just the parts you want. Both paths use the same catalog, installed list and update engine.

![Setup Store showing the Clean Glass desktop and its featured components](docs/screenshots/discover.png)

## Try the working checkout

From this repository, start a local preview with Python 3, PyQt6, Qt 6 Quick Controls and Kirigami installed.

```bash
SETUP_STORE_LOCAL_REPO="$PWD" python3 -m store
```

The preview reads working files under `items/`, including unpublished edits. It also discovers local and origin-tracking `user/*` branches. The private Git cache leaves your branch and index untouched. The preview skips app updates and GitHub sign-in. Opening an item, checking a publishing draft and reviewing changes are read-only with respect to the desktop. **Apply changes still performs a real installation** using your usual installed list. To inspect the plan from a terminal, run the following commands.

```bash
SETUP_STORE_LOCAL_REPO="$PWD" python3 -m store info setup/achref
SETUP_STORE_LOCAL_REPO="$PWD" python3 -m store preview setup/achref --with app/dashboard
```

## Install on CachyOS or Arch

For the published version on `main`, review [get.sh](get.sh) and run it as your desktop user. This invocation also works in Fish. The installer uses Bash to read `/etc/os-release`.

```bash
curl -fsSL https://raw.githubusercontent.com/ACHRAF012006/kde-setup/main/get.sh | bash
```

Launch **Setup Store** from the application menu or run `~/.local/bin/setup-store`. The bootstrap checks for `git`, `python`, `python-pyqt6`, `kirigami`, `qt6-declarative`, `qqc2-desktop-style`, `breeze-icons`, `polkit` and `github-cli`. It requests pacman approval only for missing packages. Keep your Arch system fully updated before building native components.

A clean installed copy checks for application updates on launch. Use **More → Check for app update** or `setup-store self-update` for a manual check. Older installations can update the launcher and dependencies with the following command.

```bash
curl -fsSL https://raw.githubusercontent.com/ACHRAF012006/kde-setup/main/update.sh | bash
```

## Find your desktop

| View | What you can do |
| --- | --- |
| **Discover** | Preview a featured desktop in light or dark mode and explore selected components. |
| **Complete Themes** | Review required items, choose optional additions or install only the checked components. |
| **Components** | Filter by category, installation status, updates, compatibility, author and publisher. Inspect the exact item, its dependencies and installation recipe. |
| **Installed** | Compare installed and available versions, see which items and themes use a component, keep it independently or uninstall it. |
| **Updates** | Update a single item, an entire theme or all compatible items. Review layout changes separately. |

**Customize** keeps the existing Notch, sign-in animation, Wi-Fi and per-item controls. **Community** groups branch releases. **Download all** lets you choose one publisher. Complete themes and native glass components are opt-in. Update Notch and the tray apps together to use shared desktop appearance settings.

### Clean Glass — Achref Edition

[Clean Glass](docs/CLEAN_GLASS.md) upgrades the original **Full Setup** in place. Ten required components combine Willow light and dark colors, Darkly, Papirus, Capitaine, Amy, Clean Shell, rounded menus, KWin blur and the original window tools. **Your panels stay in place.** The eight optional items are the existing panel preset, Notch and six independent tray controls. The previews show the optional Notch.

To switch from the retired desktop, open **Complete Themes → Clean Glass**, review the items marked **Remove** and explicitly approve replacement. In the terminal run `setup-store preview setup/achref` before `setup-store install setup/achref --replace-conflicts`. Only approve panel restoration separately if you previously installed a replacement layout. The store keeps compatible independent and shared items. Neither bulk installation nor automatic updates can approve a switch.

The complete theme targets Plasma and KWin 6.8.x on Wayland with OpenGL compositing. The virtual-session test ran on CachyOS with Plasma and KWin 6.8.4. Other releases and hardware still need their own checks. Sign out and back in after installing or rebuilding native plugins. See the [component list, build checks, fallback and test scope](docs/CLEAN_GLASS.md) and [source credits and licenses](docs/ATTRIBUTION.md).

## Terminal commands

```bash
setup-store list
setup-store info fx/liquid-glass
setup-store preview setup/achref --json
setup-store preview setup/achref --with app/dashboard --with app/sound-panel
setup-store install setup/achref --with app/dashboard --with app/sound-panel
setup-store install style/liquid-glass
setup-store install ks/winsnap
setup-store install --all
setup-store update style/liquid-glass
setup-store update setup/achref
setup-store update
setup-store rebuild fx/liquid-glass
setup-store preview setup/achref --remove
setup-store remove setup/achref
```

Each line is an independent command. `--with` adds to the saved selection. `--required-only` drops the extras from that theme. Use `--reinstall` to reapply a current individual item. `--all` installs eligible bulk items and skips opt-in items. **Force install** and `--force` override hardware checks only. The CLI shows the plan first and requires a separate `--confirm-layout` flag for panel replacement or restoration. See `setup-store help` for the full command list.

## Catalog and publishing

Items live at `items/<category>/<name>/store.json` on `main` and on `user/<github-login>` branches. Main IDs look like `ks/winsnap`. Community IDs look like `@login/widget/clock`. A complete theme is a `setup/` manifest with `"kind": "theme-pack"`, `requires` and `optional`. It references ordinary components and has no separate installer. Existing setup scripts, old installed records and publisher branches remain supported.

Click **Publish** and choose a component type to package a local customization. For a complete theme, choose **Complete theme**, enter a name, choose existing items as **Required** or **Optional** and optionally add a cover. **Check draft** validates the graph and shows the generated metadata. In the published app, sign in with GitHub CLI. The owner and collaborators with repository write access publish to their own branches. Reusing the category and name updates the same item. Refreshing the store picks up changed Git trees for both standalone and theme installations.

```bash
setup-store sources widget
setup-store publish wallpaper ~/Pictures/sunset.jpg "Sunset" "Warm evening sky"
setup-store publish theme-pack "Evening" --required theme/clean --optional wall/hanabi --dry-run
```

The wallpaper command publishes a release. The theme command only prints the draft. See the [catalog and publisher reference](docs/CATALOG.md) for metadata, version ranges, recipes and branch resolution. To use your own fork, run `setup-store repo yourname/your-fork` or install with `SETUP_STORE_REPO=yourname/your-fork bash get.sh`.

## Installation and recovery

Review the selected publishers, required packages and system changes before applying. Use **Installation recipe**, **Install script** or **Theme manifest** to inspect an item. Build and apply scripts run under your account. Only install from publishers and upstream projects you trust.

* An existing independent install stays independent. **Keep independently** promotes an automatic dependency. Uninstalling a theme removes only automatic components that have lost their last owner. Removing an optional item directly lists each detached theme. A required owner blocks removal.
* Managed installs record file inventories, previous values and backups under `${XDG_DATA_HOME:-$HOME/.local/share}/setup-store`. Preserve `installed.json`, `receipts/`, `installed-sources/` and `backups/` together. A changed file or damaged backup stops destructive replacement. Uninstall restores settings the component still controls and keeps later user edits where possible.
* A failed transaction restores managed changes automatically. After a crash, choose **Review recovery** in the app or run `setup-store rollback` to recover an interrupted journal. Use **Uninstall** to undo a completed installation. Sign out and back in if running applications still use the old settings.
* Package installation is a separate system operation. System packages stay installed after removal or rollback. Older shell installers can change additional files and system services. Their rollback depends on their own scripts and may be incomplete.

### Existing item recovery

- **Panel Layout** keeps the original widget configuration and records the last
  application in `${XDG_STATE_HOME:-$HOME/.local/state}/setup-store/panel-layout`.
  Use **Uninstall** on the item or run `bash items/setup/achref-panels/uninstall.sh`
  from this checkout to undo that layout change.
- **Login & Lock Screen** creates backups under
  `${XDG_STATE_HOME:-$HOME/.local/state}/setup-store/notch-login` and
  `/var/lib/setup-store/notch-login`. Prefer **Customize** to change or reset
  animation settings. Keep the recorded backup paths before changing the active
  login manager or restoring authentication configuration.
- **Full Setup 1.x** kept the original KDE motion keys in
  `${XDG_STATE_HOME:-$HOME/.local/state}/kde-setup/full-setup-motion.tsv`. Run
  `bash items/setup/achref/motion.sh restore` to restore just those keys.
- **Clean Theme 1.x** can reapply its recorded global theme with
  `bash items/theme/clean/configure.sh --restore`. This changes the active theme
  and keeps the Clean packages installed.
- **Notch** backs up the previous dashboard files under
  `${XDG_STATE_HOME:-$HOME/.local/state}/kde-setup/dashboard/previous.*`.
  Quit Notch before restoring a backup into
  `${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/achref-dashboard`, then start it
  again. Reset **Notch → Customize** to restore the default shared palette,
  panel opacity, and motion.

## Development checks

Run `python3 -m unittest discover -v` from the repository. The tests use temporary homes and private catalogs, mock publication and package writes, and exercise the offscreen QML UI when PyQt6 and Kirigami are available. The separate [virtual Plasma test](docs/CLEAN_GLASS.md#virtual-session-test) builds the actual plugins and checks both modes, unchanged panels, native plugin fallback and removal in an isolated session.

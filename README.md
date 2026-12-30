# Setup Store

Setup Store brings together complete desktops and individual customizations for KDE Plasma 6. Browse **Themes** to put together a desktop, or install an app, style, KWin script, effect, widget, wallpaper or setup on its own.

## Wallpaper colors

Open **Customize → Match colors to desktop wallpaper**. This switch works on its own, including with no Store items installed. Changes take effect immediately. Turn it off to restore your fixed accent. Your desktop and login pictures stay unchanged. The same switch is available in **Themes → Clean Desktop**.

## Clean Desktop

| Clean Dark | Clean Light |
| --- | --- |
| ![Clean Dark with Dolphin, Notch and Clean Shell](items/theme/clean-desktop/dark.webp) | ![Clean Light with Dolphin, Notch and Clean Shell](items/theme/clean-desktop/light.webp) |

Open **Themes → Clean Desktop** to explore the 26 components on `main`. The two screenshots show the theme running in an isolated Plasma 6.8.4 Wayland session. The Amy wallpaper by l4k1 and the screenshots featuring it are licensed under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/).

1. Select **Clean Dark** or **Clean Light**. Pick **Use Amy**, **Choose…** for a local picture, or **Keep current**. Choosing a new desktop picture applies it to all active displays. Keep the original file available.
2. Turn **Match colors to desktop wallpaper** on for adaptive colors. Plasma extracts an accent from the main display and lightly tints Clean’s Willow surfaces. Notch and the six matching tray popups follow it. Changes in Plasma’s own wallpaper settings work with the Store closed. Turning this off restores the saved manual accent. The panel fallback is in **Customize → Notch → Appearance**.
3. Choose **Core only**, **Recommended**, **All compatible**, or check individual extras. Open a component’s details with its arrow. **Review and install** shows what will change, what stays installed and which packages are required. Confirm with **Install complete theme**.
4. After installation, use **Apply desktop** to change the picture or light/dark appearance without reinstalling components. Use **Review changes** to add or update components.

| Selection | Included items |
| --- | --- |
| Core | Clean Theme, Amy Wallpaper, Aura Glow, Snap Animation, Snap Layouts, KZones, Full Setup and Notch |
| Recommended extras | Clean Shell, Timer, Sound Mixer, Network, Brightness, Media Player, Battery and Bluetooth, subject to hardware support |
| Other choices | Sunbeam Live, Workspace Counter, Seamless Slide, On-demand Desktops, Panel Layout, Login & Lock Screen, Terminal, Trackpad Edge Gestures, Wi-Fi Hotspot and 5 GHz Wi-Fi Fix |

Install **Sunbeam Live** from **Wallpapers** or select it as a Clean Desktop extra. Right-click the desktop, open **Desktop and Wallpaper**, choose **Sunbeam Live** as the wallpaper type and apply. The room follows Plasma’s light and dark schemes. The login background is independent. Switch away on all screens and activities before removal. An existing manual installation stays under your control.

[One Man Nine Lives by techonerd](https://github.com/one-man-nine-lives/one-man-nine-lives) supplies the unchanged Sunbeam Live 0.1.0 plugin. The Store adds installation scripts and two rendered previews. Code is GPL-3.0-or-later and artwork including the previews is CC BY-SA 4.0. See the [original notice](items/wall/sunbeam-live/wallpaper/NOTICE).

Open **Customize → Customize Clean Desktop → Clean Shell** to preview the panel style or play an interactive Alt+Tab sample. Enable the Plasma style, primary switcher and alternative switcher independently, then choose **Apply styles**. Selecting Clean Shell during theme installation activates the panel style and primary switcher. Core only skips it. **Remove Clean Shell** restores active selections to previous choices or Plasma defaults and keeps the rest of Clean Desktop installed.

**Panel Layout** is optional. Review the system changes before selecting the login manager, touchpad service or Wi-Fi utilities. The Wi-Fi fix uses the saved regulatory country and defaults to US.

### Separate login wallpaper

**Login & lock** has its own background and accent. Install **Login & Lock Screen** only if you want this optional SDDM theme. It can change the system login manager and enable fingerprint authentication. Review the changes and recovery instructions before approving the administrator prompt.

Choose **Change login background…** in **Themes** or open **Customize → Login & Lock Screen**. Select a picture or a looping MP4. The theme copies the video without audio and saves its first frame as a fallback. Both copies are visible to anyone with access to the system login screen. Set blur to zero for lighter playback. Choose **Accent gradient** to remove the background. Upgrades preserve the selected media. Desktop wallpaper changes stay separate.

After 20 seconds of inactivity on the lock screen, the controls fade out and any unfinished password is cleared. Move the pointer, tap or type to show the controls again. The session stays locked and the existing display power settings still apply.

## Notch visibility

Update Notch to **1.21.1** or later, then open **Customize → Notch → Visibility**. Choose a preset or adjust the clock, playing media and running timer separately.

- **Clock and activity** keeps the time visible between songs and timers.
- **Music only** hides the notch when playback pauses or stops. This follows the active media player, including videos.
- **Alerts only** hides all three until you open the dashboard or an alert arrives.

Volume, brightness, timer alarms and other system alerts still appear. The optional notification bell follows new Plasma notification windows without reading their contents. Fullscreen apps keep pointer input during brief pop-ups.

Hover at the top center (the top three pixels when hidden), click the visible notch or enable **Meta+Shift+D**. After a shortcut opens the dashboard, hover over it within 2.5 seconds to keep it open. Moving away then closes it as usual. To reassign the shortcut, open **System Settings → Keyboard → Shortcuts → KWin → Toggle Notch**. The existing command `qs -c achref-dashboard ipc call dashboard toggle` still works.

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
setup-store review theme/clean-desktop
setup-store install theme/clean-desktop
setup-store install theme/clean-desktop --core
setup-store install theme/clean-desktop --with app/focus-timer app/sound-panel
setup-store install ks/winsnap   # installs it and whatever it needs
setup-store install --all        # all compatible individual items, including system changes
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
| `theme` | Complete themes in Themes and individual appearance packages in Styles |
| `widget` | Widgets |
| `wall` | Wallpapers |
| `setup` | Setups: bundles of other items plus settings |

### Theme manifests

The [Clean Desktop manifest](items/theme/clean-desktop/store.json) uses `kind: "theme-pack"`. Its `requires` list defines the core. The `optional` list defines extras and `recommended` selects compatible defaults for a first install. The `notices` map explains changes made by individual components. IDs are relative to the theme’s own branch. Add new main items to the appropriate list when extending Clean.

The Store resolves dependency chains before installation, checks hardware and runs each changed component once through its normal installer. The review is tied to the chosen Git trees. If a script changes before confirmation, refresh and review again. An optional `check.sh` validates the local session and picture before any components run. The theme's own scripts apply the coordinating settings. Package files and updates remain with the individual items.

The CLI accepts `--core` or `--with <id> …` for both `review` and `install`. These specify the full set of extras to track going forward. The default for an installed theme is its previous selection. Clearing an extra leaves it installed. Remove it explicitly in **Installed** if you no longer want it.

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

Run the following command from a local checkout, including one with uncommitted changes.

```bash
SETUP_STORE_LOCAL_REPO="$PWD" python3 -m store
```

The Store snapshots the local `items/` directory in a private Git cache and keeps
your installed items and Appearance settings visible. Opening the catalog
doesn't apply a desktop change. **Confirming an installation or applying settings still changes your desktop.**
Use item details to inspect the preview and
installation review, then update the items you want. Update **Notch** and the
tray apps together to use the shared desktop appearance settings.

### Rollback

- **Clean Desktop** records previous wallpaper, accent, panel style and task switcher choices in
  `${XDG_STATE_HOME:-$HOME/.local/state}/setup-store/clean-desktop.json`.
  **Remove** restores the settings still controlled by Clean on connected displays. It preserves a wallpaper chosen later in Plasma. Installed components, global theme packages and system packages stay in place. Remove individual components separately. A required component is protected while an installed theme depends on it.
- If one component fails, the Store stops the theme installation. Completed components stay recorded. Fix the reported issue and retry to resume. The Store cannot undo arbitrary changes inside third-party shell scripts.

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

## Testing

Run these checks from the repository root with Python 3, PyQt6, Kirigami, the KDE configuration tools and Node.js installed.

```bash
python3 -m unittest discover -s tests -v
bash tests/customization.sh
node tests/notch-desktops.js
node items/ks/on-demand-desktops/test.js
```

For an end-to-end check on an Arch-based Plasma 6 system, run `bash tests/plasma-theme.sh` as an ordinary user. It needs the core and selected tray packages already installed. The test starts KWin, Plasma and Quickshell on a private Wayland display with a temporary home and session bus. It blocks package writes and privilege requests. It tests theme installation, light/dark changes, wallpaper colors, independent login data and restoration. It never switches the real display manager.

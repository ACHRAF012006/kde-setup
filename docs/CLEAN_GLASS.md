# Clean Glass — Achref Edition

Clean Glass upgrades the original Full Setup under `setup/achref`. The theme manifest references existing items. The legacy checkout script delegates to the store. Pick **Install Complete Theme** for the essentials or **Install Selected Components** to keep your own combination. The preview uses a virtual Plasma desktop with sample folders and the optional Notch.

![Clean Dark](../items/theme/clean/look-and-feel/org.achref.cleandark.desktop/contents/previews/fullscreenpreview.jpg)
![Clean Light](../items/theme/clean/look-and-feel/org.achref.cleanlight.desktop/contents/previews/fullscreenpreview.jpg)

## Components

| Item | What it provides |
| --- | --- |
| `theme/clean` | Willow, Papirus, Capitaine, Darkly decorations and two global themes. Use Customize to select light or dark. |
| `theme/clean-shell` | Rounded panels, popup surfaces, task and pager states, opaque fallback and Alt+Tab switcher |
| `style/liquid-glass` | CleanGlass Qt 6 menus on the Darkly style. The active KDE palette controls their colors. |
| `fx/liquid-glass` | Better Blur DX with illuminated edges, restrained refraction and 16 px corners |
| `integration/clean-desktop` | Darkly translucency, fonts, snapping, window switching and palette synchronization. Choose Balanced or Calm motion. |
| `wall/amy-dark-light` | Amy in both modes. Applies to the Plasma desktops and records their previous wallpaper. |
| `ks/winsnap`, `fx/snap-transition`, `ks/kzones`, `fx/aura-glow` | Snap Layouts, transition animation, window zones and window opening effects |

The panel preset, Notch, sound, network, brightness, battery, Bluetooth and media apps are optional. The default install keeps existing panels, widgets and pins. The optional preset adjusts existing panels. Its own undo command is documented in the [README](../README.md). The Notch and six tray pages use the shared Quickshell palette. Their original shell installers remain separate from the ten managed components.

## Upgrade and removal

Use **Review replacements** to migrate the retired theme or individual parts. The two stable native IDs above update in place. The old dock, widgets, appearances, toolbar customization, theme assets and watcher are retired through their installation receipts. Saved layout restoration has a separate confirmation. No panel reset is included in the visual theme.

```bash
SETUP_STORE_LOCAL_REPO="$PWD" python3 -m store preview setup/achref
SETUP_STORE_LOCAL_REPO="$PWD" python3 -m store install setup/achref --replace-conflicts
```

Check each removal before approving. A changed payload blocks replacement. The old Clean packages are adopted only when their contents match known originals. Earlier scripts did not record every pre-install preference. Where a previous theme no longer exists, Clean uses a Breeze fallback. Keep the store data and backups together. A failed managed transaction restores its journal. Run `setup-store rollback` to recover an interrupted transaction. Use **Uninstall** to remove a completed installation. Explicit installs and shared dependencies stay installed. System packages remain in place.

## CachyOS and native plugins

Target system is Arch-based Linux, Plasma and KWin 6.8.x, Wayland and OpenGL compositing. Review the package list before applying. Darkly is an AUR dependency when missing. Build tools and development files come from installed Arch packages. The recipes fetch pinned [sources](ATTRIBUTION.md), compile privately, check the KWin plugin interface and resolve libraries before deployment. Menu and effect binaries live under the user data directory. No system plugin directory is modified.

Sign out and back in after native updates. The login fragments compare installed package versions before exposing binaries. A guard attempts standard blur when the effect fails. Use **Updates** or `setup-store rebuild fx/liquid-glass` after KWin upgrades. Rebuild `style/liquid-glass` after a Qt ABI change. Avoid running two blur effects together.

## Virtual session test

Run `python3 -m tests.plasma_smoke --dual` on a provisioned machine. The smoke test runs KWin and Plasma with a temporary home and a private session bus. It denies package installation and simulates the user service manager. It tests native plugins, both palettes, motion, panel preservation, a simulated version mismatch and removal. For migration testing only, `--previous /path/to/trusted/archived/preview` exercises a trusted previous package. Adding `--full` also tests its saved layout. The test executes recipes from that directory. Never supply an untrusted checkout.

Validated on CachyOS with Plasma and KWin 6.8.4 and Qt 6.12.1. A virtual compositor cannot verify every GPU, driver, external monitor or future KWin build.

# kde-setup

My KDE Plasma 6 look and window tweaks, ready to restore on a new PC.

## Restore on a new machine

```bash
git clone https://github.com/ACHRAF012006/kde-setup.git
cd kde-setup
./install.sh            # themes, scripts, effects, settings
./install.sh --layout   # same, plus my panels and widgets
```

Run it from inside a Plasma session on an Arch-based distro (CachyOS, Arch, EndeavourOS). It installs the packages, backs up your current files to `~/.kde-setup-backup-<date>`, copies everything in, and applies it. Log out and back in when it finishes.

Use `--no-packages` to skip installing packages.

## What's included

| | |
|---|---|
| **Global themes** | *Clean Dark* and *Clean Light*. Plasma's light/dark switch flips between them. |
| **Colours** | Willow (Dark Blur / Light Blur) |
| **App style, window frames, Plasma theme** | Darkly (installed from the AUR) |
| **Icons / cursor** | Papirus / Capitaine Cursors |
| **Monospace font** | JetBrains Mono Nerd Font, slight hinting, RGB sub-pixel |
| **Snap Layouts** (`winsnap`) | KWin script. Hover the maximize button for 0.5 s, or press **Meta+Z**, to pick a Windows 11–style snap layout. |
| **Snap Transition** (`snapwobble`) | KWin effect. Smooth glide when Snap Layouts snaps a window. |
| **KZones** | Drag-to-zone window snapping |
| **Effects** | Blur, Wobbly Windows (when dragging), Squash for minimise |
| **Panels** (`--layout`) | Floating panels on both monitors with my widgets |
| **Wallpaper** | `wallpapers/` |

## Keep it up to date

After changing something on your PC:

```bash
./sync.sh
git add -A && git commit -m "Update" && git push
```

## Layout

```
home/       mirrors $HOME: copied as-is (scripts, effect, themes, colour schemes, darklyrc)
layout/     panel and widget layout, restored only with --layout
wallpapers/ wallpaper images
```

Snap Layouts guesses where the maximize button is from the title-bar size. If you change the window decoration, adjust it in System Settings → Window Management → KWin Scripts → Snap Layouts → ⚙️.

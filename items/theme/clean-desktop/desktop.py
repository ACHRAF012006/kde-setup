"""Clean Desktop's own settings. Components and their files stay independent."""
from __future__ import annotations

import json
import os
from pathlib import Path
import subprocess
import sys
from tempfile import NamedTemporaryFile

from PyQt6.QtGui import QColor, QImageReader

HOME = Path.home()
STATE = Path(os.environ.get("XDG_STATE_HOME") or HOME / ".local/state") / "setup-store/clean-desktop.json"
AMY = HOME / ".local/share/wallpapers/Amy-Dark and Light-Wallpaper"
STYLE = "org.achref.cleanshell"
AUTO = ("kdeglobals", "General", "accentColorFromWallpaper")
ACCENT = ("kdeglobals", "General", "AccentColor")
PANEL = ("plasmarc", "Theme", "name")
SWITCHER = ("kwinrc", "TabBox", "LayoutName")
LOOK = ("kdeglobals", "KDE", "LookAndFeelPackage")


def run(*cmd):
    result = subprocess.run(cmd, capture_output=True, text=True, timeout=20)
    if result.returncode:
        raise RuntimeError(f"{cmd[0]} failed. {result.stderr.strip() or result.stdout.strip()}")
    return result.stdout.strip()


def read(key):
    file, group, name = key
    return run("kreadconfig6", "--file", file, "--group", group, "--key", name)


def write(key, value):
    file, group, name = key
    run("kwriteconfig6", "--notify", "--file", file, "--group", group, "--key", name, value or "--delete")


def plasma(script):
    return run("qdbus6", "org.kde.plasmashell", "/PlasmaShell", "org.kde.PlasmaShell.evaluateScript", script)


def desktops():
    # Remember each containment separately. Slide shows and third-party plugins
    # retain their own settings when we temporarily select the image plugin.
    data = json.loads(plasma("""
        var result = {};
        desktops().forEach(function(d) {
            if (d.screen < 0) return;
            d.currentConfigGroup = ["Wallpaper", "org.kde.image", "General"];
            result[d.id] = [d.wallpaperPlugin, d.readConfig("Image", "")];
        });
        print(JSON.stringify(result));
    """))
    if not data:
        raise RuntimeError("No active Plasma desktop was found.")
    return data


def set_desktops(values):
    if not values:
        return
    plasma("var targets = " + json.dumps(values) + ";" + """
        desktops().forEach(function(d) {
            var entry = targets[d.id];
            if (!entry) return;
            d.wallpaperPlugin = entry[0];
            d.currentConfigGroup = ["Wallpaper", "org.kde.image", "General"];
            d.writeConfig("Image", entry[1]);
        });
    """)


def wallpaper(choice):
    if choice == "amy":
        if not (AMY / "metadata.json").is_file():
            raise ValueError("Install Amy Wallpaper before using its light and dark backgrounds.")
        return AMY.as_uri() + "/"
    path = Path(choice)
    if not path.is_absolute() or not path.is_file() or not QImageReader(str(path)).canRead():
        raise ValueError("Choose a readable desktop picture.")
    return path.as_uri()


def set_accent(enabled, manual):
    # --notify wakes Plasma's KConfigWatcher. Plasma generates and applies
    # subsequent colors itself, even when the Store isn't running.
    write(AUTO, enabled)
    if enabled != "true":
        color = QColor(manual)
        if "," in manual:
            color = QColor(*map(int, manual.split(",")))
        write(ACCENT, manual)
        run("plasma-apply-colorscheme", "--accent-color",
            color.name() if color.isValid() and color.alpha() else "transparent")


def shell_theme(style, switcher):
    if style != read(PANEL):
        run("plasma-apply-desktoptheme", style or "default")
        if not style:
            write(PANEL, "")
    if switcher != read(SWITCHER):
        write(SWITCHER, switcher)
        run("qdbus6", "org.kde.KWin", "/KWin", "reconfigure")


def save(state, path=STATE):
    STATE.parent.mkdir(parents=True, exist_ok=True)
    with NamedTemporaryFile("w", dir=STATE.parent, delete=False) as out:
        json.dump(state, out, indent=2)
    Path(out.name).replace(path)


def validate(settings):
    if not isinstance(settings, dict) or not isinstance(settings.get("desktop", ""), str):
        raise ValueError("Invalid desktop settings.")
    if settings.get("variant", "") not in ("", "light", "dark"):
        raise ValueError("Choose Clean Light or Clean Dark.")
    if type(settings.get("automatic", True)) is not bool:
        raise ValueError("Choose whether to use wallpaper colors.")


def check(settings):
    validate(settings)
    if settings.get("desktop") not in (None, "", "amy"):
        wallpaper(settings["desktop"])
    try:
        desktops()
        run("qdbus6", "org.kde.KWin", "/KWin")
    except (OSError, RuntimeError, ValueError) as exc:
        raise RuntimeError("Install Clean Desktop from a running Plasma 6 session with KWin.") from exc
    if settings.get("automatic", True):
        require_accent_service()


def require_accent_service():
    services = run("qdbus6").split()
    if not {"org.kde.plasmashell", "org.kde.plasmashell.accentColor"}.issubset(services):
        raise RuntimeError("Plasma’s wallpaper color service is unavailable. Enable Accent Color "
                           "in Background Services or turn off wallpaper colors and retry.")


def toggle_colors(enabled):
    """Change only Plasma's accent mode, even without an installed theme."""
    before, color = read(AUTO), read(ACCENT)
    if enabled == (before == "true"):
        return
    saved = STATE.with_name("wallpaper-colors.json")
    if enabled:
        require_accent_service()
        save({"color": color}, saved)
        manual = color
    elif saved.exists():
        manual = json.loads(saved.read_text())["color"]
    elif STATE.exists():
        manual = json.loads(STATE.read_text())["color"]
    else:
        manual = read(("kdeglobals", "General", "LastUsedCustomAccentColor"))
    try:
        set_accent("true" if enabled else "false", manual)
        if not enabled:
            saved.unlink(missing_ok=True)
    except Exception:
        write(ACCENT, color)
        write(AUTO, before)
        raise


def apply(settings, first):
    validate(settings)
    choice = settings.get("desktop", "amy" if first else "")
    variant = settings.get("variant", "")
    before_look = read(LOOK)
    selected_look = f"org.achref.clean{variant}.desktop" if variant else before_look
    target = wallpaper(choice) if choice else ""
    before_auto, before_color = read(AUTO), read(ACCENT)
    automatic = settings.get("automatic", first or before_auto == "true")
    before_style, before_switcher = read(PANEL), read(SWITCHER)
    state = json.loads(STATE.read_text()) if STATE.exists() else {
        "auto": before_auto, "color": before_color, "pictures": {},
        "style": before_style, "switcher": before_switcher,
    }
    activate_shell = os.environ.get("STORE_ACTIVATE_SHELL") == "1"
    if activate_shell:
        state.update(style=before_style, switcher=before_switcher, shell=True)
    elif first:
        state["shell"] = False
    old = desktops() if target else {}
    # Rebase on a wallpaper chosen in System Settings since the last apply.
    for key, original in old.items():
        if original != state.get("applied"):
            state["pictures"][key] = original
    if target:
        state["applied"] = ["org.kde.image", target]
    if automatic and before_auto != "true":
        state["color"] = before_color
    changed = automatic != (before_auto == "true")
    try:
        if selected_look != before_look:
            run("plasma-apply-lookandfeel", "--keep-auto", "--apply", selected_look)
        if activate_shell:
            shell_theme(STYLE, STYLE)
        if changed:
            set_accent("true" if automatic else "false", state["color"])
        if target:
            set_desktops({key: state["applied"] for key in old})
        state["automatic"] = automatic
        save(state)
    except Exception:
        if old:
            set_desktops(old)
        if changed:
            set_accent(before_auto, before_color)
        if activate_shell:
            shell_theme(before_style, before_switcher)
        if selected_look != before_look and before_look:
            run("plasma-apply-lookandfeel", "--keep-auto", "--apply", before_look)
        raise
    print("Wallpaper colors enabled." if automatic else "Using fixed colors.")
    if target:
        print("Desktop wallpaper updated. Login and lock backgrounds are unchanged.")


def restore():
    if not STATE.exists():
        return
    state = json.loads(STATE.read_text())
    if state["pictures"]:
        current = desktops()
        set_desktops({key: value for key, value in state["pictures"].items()
                      if current.get(key) == state["applied"]})
    if (read(AUTO) == "true") == state["automatic"] and (state["auto"] == "true") != state["automatic"]:
        set_accent(state["auto"], state["color"])
    style, switcher = read(PANEL), read(SWITCHER)
    if state.get("shell", True):
        shell_theme(state["style"] if style == STYLE else style, state["switcher"] if switcher == STYLE else switcher)
    STATE.unlink()
    print("Clean Desktop preferences restored. Components remain installed.")


if __name__ == "__main__":
    try:
        if sys.argv[1] in ("accent-on", "accent-off"):
            toggle_colors(sys.argv[1] == "accent-on")
        elif sys.argv[1] == "restore":
            restore()
        elif sys.argv[1] == "check":
            check(json.loads(os.environ.get("STORE_THEME_OPTIONS", "{}")))
        elif sys.argv[1] == "install":
            apply(json.loads(os.environ.get("STORE_THEME_OPTIONS", "{}")), not os.environ.get("STORE_UPDATING"))
        else:
            settings = json.loads(Path(sys.argv[2]).read_text())
            check(settings)
            apply(settings, False)
    except (RuntimeError, OSError, ValueError, subprocess.TimeoutExpired) as exc:
        sys.exit(str(exc))

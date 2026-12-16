"""Migrate the original Clean desktop without running its destructive shell uninstallers."""
from __future__ import annotations

import os
from pathlib import Path

from .managed import safe_path
from .marketplace import StoreError
from .transaction import inventory, keys, patch, read

CLEAN = "theme/clean"
# Checksums of the generated, marker-bearing Clean Shell 1.0 packages.
SHELL_V1 = {
    "plasma/desktoptheme/org.achref.cleanshell": "20774ba2397c316f8856cd913d9865fc88f40cf2e9684228d3864320b0d4e106",
    "kwin/tabbox/org.achref.cleanshell": "8c290b6d9833c6d622101d3388c31ab9ddacace87a7ce1e84d7f51cb1454a6a5",
}
# Full Setup 1.x shipped different preview images and descriptor versions.
# Only these exact payloads (or an unchanged current copy) can be adopted.
LOOK_AND_FEEL_V1 = {
    "plasma/look-and-feel/org.achref.cleandark.desktop": "2ed3745effe93b5c672ca521d3adb1aedcdffd42dd0a8ee9cb22426076fe529f",
    "plasma/look-and-feel/org.achref.cleanlight.desktop": "e7076e18a13bbf1abb40dbf0bdce98d9b087ac6aa1f28d056820e209aefe45b6",
}
GLOBAL_THEMES = {"org.achref.cleandark.desktop": "org.kde.breezedark.desktop",
                 "org.achref.cleanlight.desktop": "org.kde.breeze.desktop"}
SCHEMES = {f"Willow{mode}{suffix}": "Breeze" + mode
           for mode in ("Dark", "Light") for suffix in ("", "Blur", "FauxMica", "Glass")}

# Restrict migration to the precise original home-relative copy destinations.
# A publisher or a future change to a recipe cannot expand this list.
PAYLOADS = {
    "theme/clean-shell": {name: name for name in SHELL_V1},
    CLEAN: {
        **{f"look-and-feel/{p}": f"plasma/look-and-feel/{p}" for p in GLOBAL_THEMES},
        **{f"color-schemes/{p}.colors": f"color-schemes/{p}.colors" for p in SCHEMES},
    },
    "ks/winsnap": {"winsnap": "kwin/scripts/winsnap"},
    "ks/kzones": {"kzones": "kwin/scripts/kzones"},
    "fx/aura-glow": {"kwin6_effect_aura_glow": "kwin/effects/kwin6_effect_aura_glow"},
    "fx/snap-transition": {"snapwobble": "kwin/effects/snapwobble"},
    "wall/amy-dark-light": {"wallpaper": "wallpapers/Amy-Dark and Light-Wallpaper"},
}


def adopt(components, key, src):
    """Check all old files before requesting packages, building, or mutating a desktop."""
    files = {}
    for source, name in PAYLOADS[key].items():
        old = safe_path(Path.home() / ".local/share", name)
        if not old.exists():
            continue
        if old != components.target("data/" + name):
            raise StoreError(f"{key} was installed in {old}. Check your XDG data directory first.")
        expected = safe_path(src, source)
        actual = inventory(old)
        matches = (actual["digest"] in (SHELL_V1.get(name), LOOK_AND_FEEL_V1.get(name)) or
                   name not in SHELL_V1 and expected.exists() and actual == inventory(expected))
        if not matches:
            raise StoreError(f"Local changes in {old}. Back up and move that copy aside before replacing {key}.")
        files["data/" + name] = {**actual, "backup": None}
    components.receipts[key] = {"id": key, "files": files, "settings": {}}


def release_clean(components):
    """1.x has no settings receipts. Release only references to packages about to go away."""
    journal = components.journal
    for name in components.receipts[CLEAN]["files"]:
        journal.backup(components.target(name))
    for name in ("kdeglobals", "kdedefaults/kdeglobals", "kdedefaults/package"):
        path = safe_path(components.config, name)
        contents = read(path)
        if not contents:
            continue
        if name == "kdedefaults/package":
            theme = GLOBAL_THEMES.get(contents.decode().strip())
            if not theme:
                continue
            result = (theme + "\n").encode()
        else:
            updates = {}
            for field, value in keys(contents).items():
                if field == "[KDE]\nLookAndFeelPackage" and value in GLOBAL_THEMES:
                    updates[field] = GLOBAL_THEMES[value]
                elif field in ("[KDE]\nDefaultLightLookAndFeel", "[KDE]\nDefaultDarkLookAndFeel") and value in GLOBAL_THEMES:
                    updates[field] = None
                elif field == "[General]\nColorScheme" and value in SCHEMES:
                    updates[field] = SCHEMES[value]
            if not updates:
                continue
            result = patch(contents, updates, contents)
        journal.backup(path)
        journal.write(path, result)
    components.log("Backed up the original Clean installation and released its global theme settings.")


def repair_restore_target(components):
    """The old Clean script remembered the name of its predecessor outside KConfig."""
    retired = {
        f"org.setupstore.liquidglass.{mode}": fallback
        for mode, fallback in (("dark", "org.kde.breezedark.desktop"), ("light", "org.kde.breeze.desktop"))
        if f"global/liquid-glass-{mode}" in components.retiring
    }
    if not retired:
        return
    state = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state")
    path = safe_path(state, "kde-setup/previous-look-and-feel")
    fallback = retired.get(read(path).decode(errors="replace").strip())
    if fallback:
        components.journal.backup(path)
        components.journal.write(path, (fallback + "\n").encode())
        components.log("Backed up Clean’s previous theme reference and changed the retired target to Breeze.")

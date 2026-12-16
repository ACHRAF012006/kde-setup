"""Apply an image through Plasma without rewriting the running desktop's applet file."""
from __future__ import annotations

import json

from . import panels
from .marketplace import StoreError


def read():
    result = json.loads(panels.evaluate("""
        const saved = {};
        desktops().forEach(d => {
            d.currentConfigGroup = ["Wallpaper", "org.kde.image", "General"];
            saved[d.id] = {plugin: d.wallpaperPlugin, image: d.readConfig("Image", "")};
        });
        print(JSON.stringify(saved));
    """))
    if not result:
        raise StoreError("No desktops found. Start Plasma before applying a wallpaper.")
    return result


def write(values):
    if not values:
        return
    panels.evaluate("const changes = " + json.dumps(values) + """;

        desktops().forEach(d => {
            const target = changes[d.id];
            if (!target) return;
            d.wallpaperPlugin = target.plugin;
            d.currentConfigGroup = ["Wallpaper", "org.kde.image", "General"];
            d.writeConfig("Image", target.image);
        });
    """)


def _matches(current, image):
    return current["plugin"] == "org.kde.image" and current["image"].rstrip("/") == image.rstrip("/")


def install(components, key, receipt, target):
    current = read()
    old = receipt.get("wallpaper", {})
    image = target.as_uri()
    changes = {}
    previous = dict(old.get("previous", {}))
    for desktop, state in current.items():
        if desktop in previous:
            # Updating the asset must not change a subsequent wallpaper choice.
            if not _matches(state, old["image"]):
                continue
        else:
            previous[desktop] = state
        changes[desktop] = {"plugin": "org.kde.image", "image": image}
    components.journal.monitor_wallpaper(current)
    write(changes)
    active = read()
    if any(desktop not in active or not _matches(active[desktop], image) for desktop in changes):
        raise StoreError(f"Plasma could not activate the wallpaper from {key}.")
    receipt["wallpaper"] = {"image": image, "previous": previous}


def remove(components, key, saved):
    current = read()
    restore = {desktop: saved["previous"][desktop] for desktop, state in current.items()
               if desktop in saved["previous"] and _matches(state, saved["image"])}
    if restore:
        components.journal.monitor_wallpaper(current)
        write(restore)
    # Removing an older wallpaper out of order must not leave a broken restore target.
    for owner, receipt in components.receipts.items():
        if owner == key or not receipt.get("wallpaper"):
            continue
        previous = receipt["wallpaper"]["previous"]
        changed = False
        for desktop, state in previous.items():
            if desktop in saved["previous"] and _matches(state, saved["image"]):
                previous[desktop] = saved["previous"][desktop]
                changed = True
        if changed:
            components.save(owner, receipt)

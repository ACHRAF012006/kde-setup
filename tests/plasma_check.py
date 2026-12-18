"""Assertions for the private Wayland session created by plasma-theme.sh."""
import json
import os
from pathlib import Path
import subprocess
import time

from PyQt6.QtGui import QColor, QImage

from store import backend


HOME = Path.home()
PACK = "theme/clean-desktop"
STYLE = "org.achref.cleanshell"


def command(*args):
    return subprocess.check_output(args, text=True, timeout=10).strip()


def setting(key, group="General", file="kdeglobals"):
    return command("kreadconfig6", "--file", file, "--group", group, "--key", key)


def wait_for(test, label):
    for _ in range(80):
        if test():
            return
        time.sleep(0.15)
    raise AssertionError(f"Timed out waiting for {label}")


def probe():
    return command("qs", "-c", "clean-probe", "ipc", "call", "test", "accent")


def synced(channel):
    raw = setting("AccentColor")
    if not raw:
        return False
    rgb = list(map(int, raw.split(",")))[:3]
    return rgb[channel] > max(rgb[i] for i in range(3) if i != channel) + 50 and QColor(*rgb).name() == probe()


def exercise():
    if not (__debug__ and HOME.parent == Path("/tmp") and HOME.name.startswith("setup-store-theme.")
            and os.environ["XDG_RUNTIME_DIR"] == str(HOME / "run")
            and os.environ["WAYLAND_DISPLAY"] == "setup-store-test"
            and os.environ["DBUS_SESSION_BUS_ADDRESS"].startswith(f"unix:path={HOME}/run/bus")
            and backend.DATA_DIR.is_relative_to(HOME) and backend.LOCAL_REPO):
        raise RuntimeError("Run tests/plasma-theme.sh to start a private Plasma session.")
    installed = backend.load_state()
    assert len(installed[PACK]["components"]) == 14
    assert "theme/notch-login" not in installed and "setup/achref-panels" not in installed
    items = backend.catalog()
    plan = backend.theme_plan(items, PACK, backend.detect_hardware())
    assert not plan["pending"] and not plan["problems"]
    assert setting("name", "Theme", "plasmarc") == STYLE
    assert setting("LayoutName", "TabBox", "kwinrc") == STYLE
    assert backend.desktop_status()["dark"]
    assert backend.desktop_status()["automatic"]
    wait_for(lambda: "images_dark/" in backend.desktop_status()["desktop"], "Amy Dark")
    backend.apply_custom(PACK, {"variant": "light", "automatic": True}, print)
    wait_for(lambda: "contents/images/" in backend.desktop_status()["desktop"], "Amy Light")
    assert setting("name", "Theme", "plasmarc") == STYLE

    login = HOME / ".local/share/plasma/shells/org.achref.notchlock/contents/lockscreen/background.jpg"
    login.parent.mkdir(parents=True)
    login.write_bytes(b"unchanged private login snapshot")
    red = HOME / "red #1.png"
    blue = HOME / "blue.png"
    for path, color in [(red, "#d03020"), (blue, "#1045dd")]:
        image = QImage(640, 360, QImage.Format.Format_RGB32)
        image.fill(QColor(color))
        assert image.save(str(path))

    backend.apply_custom(PACK, {"variant": "dark", "desktop": str(red), "automatic": True}, print)
    wait_for(lambda: synced(0), "red Plasma and Quickshell accents")
    assert backend.desktop_status()["desktop"] == red.as_uri()
    window = setting("BackgroundNormal", "Colors:Window")
    print("Matched red wallpaper", probe(), window)
    # A change made in Plasma itself should also update Clean without the Store.
    command("plasma-apply-wallpaperimage", str(blue))
    wait_for(lambda: synced(2), "blue Plasma and Quickshell accents")
    assert setting("BackgroundNormal", "Colors:Window") != window
    print("Matched blue wallpaper", probe(), setting("BackgroundNormal", "Colors:Window"))
    backend.apply_custom(PACK, {"automatic": False}, print)
    wait_for(lambda: probe() == "#9b59b6", "manual panel color")
    assert setting("AccentColor") == "18,52,86"
    backend.apply_custom(PACK, {"automatic": True}, print)
    wait_for(lambda: synced(2), "automatic colors re-enabled")
    backend.uninstall(PACK, print)
    assert backend.desktop_status()["desktop"] == blue.as_uri()
    assert setting("AccentColor") == "18,52,86"
    assert not backend.desktop_status()["automatic"]
    assert setting("name", "Theme", "plasmarc") != STYLE
    assert set(backend.load_state()) == set(installed) - {PACK}

    # A repeat installation reuses existing components. Undo a Store wallpaper.
    backend.install(PACK, print, optional=plan["optional"], settings={"desktop": str(red)})
    wait_for(lambda: synced(0), "second installation")
    backend.uninstall(PACK, print)
    assert backend.desktop_status()["desktop"] == blue.as_uri()
    assert login.read_bytes() == b"unchanged private login snapshot"
    package = HOME / ".local/share/wallpapers/Amy-Dark and Light-Wallpaper"
    extra = package / "contents/images/my-photo.jpg"
    extra.write_bytes(b"my picture")
    backend.uninstall("wall/amy-dark-light", print)
    assert extra.read_bytes() == b"my picture"
    assert backend.desktop_status()["desktop"] == blue.as_uri()
    settings = json.loads((HOME / ".config/kde-setup/desktop-appearance.json").read_text())
    assert settings == {"accent": "#9b59b6", "panelOpacity": 0.88}
    print("Clean Desktop private Plasma test passed.")


if __name__ == "__main__":
    exercise()

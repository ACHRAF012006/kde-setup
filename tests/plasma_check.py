"""Assertions for the private Wayland session created by plasma-theme.sh."""
import json
import os
from pathlib import Path
import re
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


def check_notch_fullscreen():
    """Inspect the actual Wayland hit area, not just the panel's visual position."""
    from PyQt6.QtTest import QTest
    from PyQt6.QtWidgets import QApplication, QWidget

    def mask():
        regions = {}
        latest = None
        for line in trace.read_text(errors="replace").splitlines():
            created = re.search(r"create_region\(new id (wl_region#\d+)\)", line)
            if created:
                regions[created[1]] = []
            rect = re.search(r"(wl_region#\d+)\.add\(([^)]+)\)", line)
            if rect:
                regions[rect[1]].append(tuple(map(int, rect[2].split(","))))
            applied = re.search(r"\.set_input_region\(([^)]+)\)", line)
            if applied:
                latest = regions.get(applied[1])
        return latest

    def expect(condition):
        for _ in range(50):
            QTest.qWait(100)
            if proc.poll() is not None:
                raise AssertionError(trace.read_text(errors="replace")[-1000:])
            if condition(mask()):
                return
        raise AssertionError(f"Unexpected Notch input region: {mask()}")

    app = QApplication([])
    window = QWidget()
    window.resize(500, 340)
    window.show()
    command("qs", "-c", "achref-dashboard", "kill")
    wait_for(lambda: "Process ID:" not in command("qs", "list", "-c", "achref-dashboard"), "Notch windows to close")
    wait_for(lambda: "org.achref.Notch" not in command("qdbus6").split(), "old Notch to exit")
    trace = HOME / "notch.wayland"
    with trace.open("w") as log:
        proc = subprocess.Popen(["qs", "-n", "-c", "achref-dashboard"], stdout=log, stderr=log,
                                env={**os.environ, "WAYLAND_DEBUG": "client"})
        try:
            expect(lambda rects: rects and rects[0][1] == 0 and rects[0][3] == 32)
            initial = mask()
            for _ in range(3):
                window.showFullScreen()
                expect(lambda rects: rects == [])
                QTest.qWait(400)
                window.showNormal()
                expect(lambda rects: rects == initial)
            print("Notch restored its input region after three fullscreen cycles:", initial)
        finally:
            proc.terminate()
            proc.wait(timeout=10)
            window.close()

    config = HOME / ".config/quickshell/achref-dashboard/config.json"
    # Drive playback in the private copy and catch even a single visible clock frame.
    dashboard = config.with_name("Dashboard.qml")
    original_dashboard = dashboard.read_text()
    # Simulate pointer entry on the virtual output, which has no physical mouse.
    dashboard.write_text("import Quickshell.Io\n" + original_dashboard.replace(
        "readonly property bool pointerInside:", """property bool testHover: false
    IpcHandler {
        target: "pointerTest"
        function enter(): void { win.testHover = true }
        function leave(): void { win.testHover = false }
    }
    readonly property bool pointerInside: testHover ||"""))
    content = config.with_name("NotchContent.qml")
    original = content.read_text()
    content.write_text("import Quickshell.Io\n" + original.replace("Media.playing", "n.testPlaying").replace(
        "    id: n", """    id: n
    property bool testPlaying: false
    property bool clockFlashed: false
    Connections {
        target: clockRow
        function onVisibleChanged() { if (clockRow.visible) n.clockFlashed = true }
    }
    IpcHandler {
        target: "playbackTest"
        function play(): void { n.clockFlashed = false; n.testPlaying = true }
        function stop(): void { n.testPlaying = false }
        function result(): string { return n.clockFlashed ? "flash" : "clear" }
    }"""))
    config.write_text(json.dumps({"showClock": False, "openOnHover": False, "useShortcut": True}))
    wait_for(lambda: "org.achref.Notch" not in command("qdbus6").split(), "Notch bridge to exit")
    with trace.open("w") as log:
        proc = subprocess.Popen(["qs", "-n", "-c", "achref-dashboard"], stdout=log, stderr=log,
                                env={**os.environ, "WAYLAND_DEBUG": "client"})
        try:
            bridge = ["qdbus6", "org.achref.Notch", "/Fullscreen"]
            wait_for(lambda: "org.achref.Notch" in command("qdbus6").split(), "hidden Notch bridge")
            expect(lambda r: r == [])
            playback = ["qs", "-c", "achref-dashboard", "ipc", "call", "playbackTest"]
            command(*playback, "play")
            expect(lambda r: r and r[0][3] == 32)
            command(*playback, "stop")
            expect(lambda r: r == [])
            QTest.qWait(400)
            assert command(*playback, "result") == "clear", "Clock flashed while hiding media"
            started = time.monotonic()
            command(*bridge, "toggleNotch", "")
            expect(lambda r: r and r[0][3] > 200)
            expect(lambda r: r == [])
            assert 2.4 <= time.monotonic() - started < 3.4
            QTest.qWait(500)
            command(*bridge, "toggleNotch", "")
            expect(lambda r: r and r[0][3] > 200)
            pointer = ["qs", "-c", "achref-dashboard", "ipc", "call", "pointerTest"]
            command(*pointer, "enter")
            QTest.qWait(2700)
            assert mask() and mask()[0][3] > 200, "Shortcut closed a hovered dashboard"
            command(*pointer, "leave")
            expect(lambda r: r == [])
            QTest.qWait(500)
            command(*bridge, "notifyBanner")
            expect(lambda r: r and r[0][3] == 42)
            expect(lambda r: r == [])
            command("qs", "-c", "achref-dashboard", "ipc", "call", "dashboard", "popup",
                    "brightness", "Brightness", "", "0.5", "50%")
            expect(lambda r: r and r[0][3] == 42)
            expect(lambda r: r == [])
            print("Hidden Notch opened on shortcut, notification and brightness events")
        finally:
            proc.terminate()
            proc.wait(timeout=10)

    dashboard.write_text(original_dashboard)
    content.write_text(original)
    config.write_text(json.dumps({"showClock": False, "openOnHover": True}))
    wait_for(lambda: "org.achref.Notch" not in command("qdbus6").split(), "shortcut bridge to exit")
    with trace.open("w") as log:
        proc = subprocess.Popen(["qs", "-n", "-c", "achref-dashboard"], stdout=log, stderr=log,
                                env={**os.environ, "WAYLAND_DEBUG": "client"})
        try:
            expect(lambda r: r and r[0][3] == 3)
            print("Hidden hover target is three pixels high")
        finally:
            proc.terminate()
            proc.wait(timeout=10)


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
    shell = "theme/clean-shell"
    assert backend.desktop_status()["shell"]["style"]
    backend.apply_custom(shell, {"style": False, "alternative": True}, print)
    assert backend.desktop_status()["shell"] == {"style": False, "switcher": True, "alternative": True}
    backend.apply_custom(shell, {"style": True}, print)
    legacy = backend.load_state()
    legacy[PACK]["optional"].remove(shell)
    legacy[PACK]["required"].append(shell)
    backend.save_state(legacy)
    cache = backend._item_cache(shell)
    (cache / "selection.py").unlink()
    (cache / "uninstall.sh").write_text("exit 1")
    backend.uninstall(shell, print)
    assert not any(backend.desktop_status()["shell"].values())
    assert shell not in backend.load_state()[PACK]["components"]
    for folder in ("plasma/desktoptheme", "kwin/tabbox"):
        assert not (HOME / ".local/share" / folder / STYLE).exists()
    backend.uninstall(PACK, print)
    assert backend.desktop_status()["desktop"] == blue.as_uri()
    backend.install(PACK, print, optional=[], settings={"desktop": "", "automatic": False})
    assert shell not in backend.load_state()
    assert not any(backend.desktop_status()["shell"].values())
    backend.uninstall(PACK, print)
    assert login.read_bytes() == b"unchanged private login snapshot"
    package = HOME / ".local/share/wallpapers/Amy-Dark and Light-Wallpaper"
    extra = package / "contents/images/my-photo.jpg"
    extra.write_bytes(b"my picture")
    backend.uninstall("wall/amy-dark-light", print)
    assert extra.read_bytes() == b"my picture"
    assert backend.desktop_status()["desktop"] == blue.as_uri()
    settings = json.loads((HOME / ".config/kde-setup/desktop-appearance.json").read_text())
    assert settings == {"accent": "#9b59b6", "panelOpacity": 0.88}
    # Standalone switch, with the complete theme removed.
    records = backend.load_state()
    backend.set_wallpaper_colors(True)
    wait_for(lambda: synced(2), "standalone wallpaper colors")
    backend.set_wallpaper_colors(False)
    wait_for(lambda: probe() == "#9b59b6", "standalone fixed colors")
    assert setting("AccentColor") == "18,52,86"
    assert backend.desktop_status()["desktop"] == blue.as_uri()
    assert login.read_bytes() == b"unchanged private login snapshot"
    assert backend.load_state() == records
    check_notch_fullscreen()
    print("Clean Desktop private Plasma test passed.")


if __name__ == "__main__":
    exercise()

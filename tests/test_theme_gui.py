"""Offscreen end-to-end test of the theme tab and its separate apply actions."""
import importlib.util
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

PROJECT = Path(__file__).resolve().parents[1]
CLEAN = "theme/clean-desktop"


class TestThemeGui(unittest.TestCase):
    @unittest.skipUnless(importlib.util.find_spec("PyQt6") and
                         Path("/usr/lib/qt6/qml/org/kde/kirigami/qmldir").is_file(), "Requires PyQt6 and Kirigami")
    def test_review_and_customization(self):
        with tempfile.TemporaryDirectory(prefix="setup-store-gui-", dir="/tmp") as home:
            env = {
                "LANG": "C.UTF-8", "HOME": home, "XDG_RUNTIME_DIR": home,
                "PATH": "/usr/bin:/usr/lib/qt6/bin", "PYTHONPATH": str(PROJECT), "PYTHONDONTWRITEBYTECODE": "1",
                "DBUS_SESSION_BUS_ADDRESS": f"unix:path={home}/no-session",
                "DBUS_SYSTEM_BUS_ADDRESS": f"unix:path={home}/no-system",
                "SETUP_STORE_LOCAL_REPO": str(PROJECT), "QT_QPA_PLATFORM": "offscreen",
                "QT_QUICK_BACKEND": "software", "QT_FORCE_STDERR_LOGGING": "1",
                "QT_QUICK_CONTROLS_STYLE": "org.kde.desktop",
            }
            p = subprocess.run([sys.executable, __file__, "--exercise"], cwd=PROJECT, env=env,
                               capture_output=True, text=True, timeout=40)
            self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
            self.assertNotRegex(p.stderr, r"(/store/.*\.qml:\d+|ReferenceError|TypeError|Binding loop)")


def exercise():
    from PyQt6 import sip
    from PyQt6.QtCore import QObject, QUrl
    from PyQt6.QtGui import QIcon
    from PyQt6.QtQml import QQmlApplicationEngine, QQmlExpression
    from PyQt6.QtQuick import QQuickWindow
    from PyQt6.QtTest import QTest
    from PyQt6.QtWidgets import QApplication
    from store import backend
    from store.app import Store

    assert backend.HOME.parent == Path("/tmp") and backend.HOME.name.startswith("setup-store-gui-")
    app = QApplication([])
    QIcon.setThemeName("breeze")
    store = Store()
    errors = []
    store.errorOccurred.connect(errors.append)
    engine = QQmlApplicationEngine()
    engine.rootContext().setContextProperty("store", store)
    engine.load(QUrl.fromLocalFile(str(PROJECT / "store/Main.qml")))
    root = engine.rootObjects()[0]
    assert isinstance(root, QQuickWindow)

    def child(name):
        obj = root.findChild(QObject, name)
        # Repeater delegates belong to the visual tree.
        todo = [root.contentItem()]
        while obj is None and todo:
            item = todo.pop()
            if item.objectName() == name:
                return item
            todo.extend(item.childItems())
        assert obj is not None, name
        return obj

    def js(code, obj=root):
        expr = QQmlExpression(engine.contextForObject(obj), obj, code)
        value, _ = expr.evaluate()
        assert not expr.hasError(), expr.error().toString()
        return value

    def wait():
        for _ in range(250):
            QTest.qWait(35)
            assert not errors, errors
            if not store.job and not store.loading:
                QTest.qWait(150)
                return
        raise AssertionError("Store job did not finish")

    try:
        with patch.object(backend, "detect_hardware", return_value=dict.fromkeys(backend.HARDWARE, False)), \
             patch.object(backend, "install") as install, patch.object(backend, "apply_custom") as apply:
            store.refresh()
            wait()
            assert js("themes.length") == 1
            # The standalone switch works on a fresh profile with no installed items.
            def change_mode(enabled):
                prefs = backend.CONFIG_FILE.parent / "kdeglobals"
                prefs.parent.mkdir(parents=True, exist_ok=True)
                prefs.write_text("[General]\naccentColorFromWallpaper=" + str(enabled).lower() + "\n")

            js("filter = 'appearance'")
            wait()
            switch = child("desktopColorControl").findChild(QObject, "followWallpaper")
            assert switch.property("visible") and not switch.property("checked")
            with patch.object(backend, "set_wallpaper_colors", side_effect=change_mode), \
                 patch.object(backend, "catalog", side_effect=AssertionError("Unexpected catalog refresh")):
                for target in (True, False, True):
                    js("click()", switch)
                    wait()
                    assert store.wallpaperColors == target and switch.property("checked") == target
            assert not install.called and not apply.called and not backend.STATE_FILE.exists()
            js("click()", child("openCleanDesktop"))
            wait()
            page = child("themePage")
            assert js("plan.rows.length", page) == 26
            assert js("plan.optional.includes('theme/clean-shell')", page)
            js("click()", child("previewSwitcher"))
            wait()
            assert js("item && item.model.count === 3", child("switcherPreview"))
            js("click()", child("previewSwitcher"))
            assert not js("plan.optional.includes('theme/notch-login')", page)
            assert not js("plan.optional.includes('setup/achref-panels')", page)
            assert js("plan.pending.length", page) == 14
            js("click()", child("selectAllCompatible"))
            wait()
            assert js("plan.optional.includes('theme/notch-login')", page)
            assert not js("plan.optional.includes('app/battery')", page)
            js("click()", child("select-theme/notch-login"))
            wait()
            assert not js("plan.optional.includes('theme/notch-login')", page)
            js("extras = []; preview = 1; picture = ''", page)
            js("click()", child("themeReviewButton"))
            wait()
            review = child("themeReview")
            assert review.property("visible")
            js("close()", review)
            wait()
            assert not install.called and not apply.called
            js("click()", child("themeReviewButton"))
            wait()
            js("customFooterActions[0].trigger()", review)
            wait()
            assert install.call_count == 1
            assert install.call_args.args[0] == CLEAN
            assert install.call_args.kwargs["optional"] == []
            assert install.call_args.kwargs["settings"] == {"desktop": "", "automatic": True, "variant": "light"}
            assert install.call_args.kwargs["token"]
            js("logDialog.close()")

            # A simulated installed profile exercises both controls without
            # running an installer, touching SDDM or contacting the real bus.
            backend.save_state({item["id"]: {"name": item["name"], "tree": item["tree"],
                                              "version": item["version"]} for item in store.items})
            store.refresh()
            wait()
            root.resize(680, 500)
            wait()
            assert not js("wide", page)
            assert not root.grabWindow().isNull()
            js("openAppearance(itemFor('theme/clean-shell'))")
            wait()
            assert js("contentItem.contentY > 0", page)
            js("click()", child("shell-switcher"))
            js("click()", child("applyShell"))
            wait()
            assert apply.call_args.args[:2] == ("theme/clean-shell", {"switcher": True})
            apply.reset_mock()
            js("logDialog.close()")
            js("openAppearance(itemFor('app/dashboard'))")
            wait()
            editor = child("appearanceEditor")
            js("click()", child("notchVisibilityTab"))
            wait()
            js("click()", child("notchPreset1"))
            assert js("!values.showClock && values.showMedia && !values.showTimer", editor)
            js("click()", child("notch-openOnHover"))
            js("click()", child("notch-useShortcut"))
            assert js("!values.openOnHover && values.useShortcut", editor)
            js("click()", child("notchPreset2"))
            assert js("!values.showMedia && values.showNotifications && values.useShortcut", editor)
            js("close()", editor)
            wait()
            for component in ("setup/achref", "fx/seamless-slide"):
                js(f"openAppearance(itemFor('{component}'))")
                wait()
                js("click()", child("playMotionSample"))
                wait()
                js("close()", child("appearanceEditor"))
                wait()
            js("click()", child("editLoginPicture"))
            wait()
            assert js("login", child("appearanceEditor"))
            js("close()", child("appearanceEditor"))
            wait()
            picture = backend.HOME / "desktop #1.webp"
            picture.write_bytes((PROJECT / "items/theme/clean-desktop/light.webp").read_bytes())
            js(f"picture = '{picture}'", page)
            js("click()", child("applyDesktop"))
            wait()
            assert apply.call_count == 1
            assert apply.call_args.args[0] == CLEAN
            assert apply.call_args.args[1]["desktop"] == str(picture)
            assert "background" not in apply.call_args.args[1]
    finally:
        root.close()
        sip.delete(engine)
        app.processEvents()


if __name__ == "__main__":
    if "--exercise" in sys.argv:
        exercise()
    else:
        unittest.main()

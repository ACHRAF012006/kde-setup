"""Exercise the real QML views against a private copy of the working catalog."""
from __future__ import annotations

import importlib.util
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from .support import PROJECT, SYSTEM


@unittest.skipUnless(importlib.util.find_spec("PyQt6") and
                     Path("/usr/lib/qt6/qml/org/kde/kirigami/qmldir").exists(),
                     "Requires PyQt6 and Kirigami")
class MarketplaceGui(unittest.TestCase):
    def test_browse_review_and_publish_draft(self):
        with tempfile.TemporaryDirectory(prefix="setup-store-qml-") as home:
            runtime = Path(home) / "run"
            runtime.mkdir(mode=0o700)
            env = {
                "LANG": "C.UTF-8", "PATH": os.environ["PATH"], "HOME": home,
                "XDG_RUNTIME_DIR": str(runtime), "XDG_SESSION_TYPE": "wayland",
                "DBUS_SESSION_BUS_ADDRESS": f"unix:path={runtime}/no-session-bus",
                "DBUS_SYSTEM_BUS_ADDRESS": f"unix:path={runtime}/no-system-bus",
                "SETUP_STORE_LOCAL_REPO": str(PROJECT), "QT_QPA_PLATFORM": "offscreen",
                "QT_FORCE_STDERR_LOGGING": "1", "QT_QUICK_BACKEND": "software",
                "QT_QUICK_CONTROLS_STYLE": "org.kde.desktop", "PYTHONDONTWRITEBYTECODE": "1",
            }
            if os.environ.get("STORE_TEST_SCREENSHOTS"):
                env["STORE_TEST_SCREENSHOTS"] = os.environ["STORE_TEST_SCREENSHOTS"]
            result = subprocess.run([sys.executable, "-m", __name__], env=env, cwd=PROJECT, text=True,
                                    timeout=60, capture_output=True)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertNotRegex(result.stderr, r"(/store/.*\.qml:\d+|ReferenceError|TypeError|Binding loop)")


def exercise():
    from PyQt6 import sip
    from PyQt6.QtCore import QObject, QUrl
    from PyQt6.QtGui import QIcon
    from PyQt6.QtQml import QQmlApplicationEngine, QQmlExpression
    from PyQt6.QtQuick import QQuickWindow
    from PyQt6.QtTest import QTest
    from PyQt6.QtWidgets import QApplication
    from store import backend, marketplace, transaction
    from store.app import Store

    if not (__debug__ and backend.LOCAL_REPO and backend.HOME.parent == Path(tempfile.gettempdir())
            and backend.HOME.name.startswith("setup-store-qml-") and backend.DATA_DIR.is_relative_to(backend.HOME)):
        raise RuntimeError("Refusing to run outside the temporary QML profile.")
    app = QApplication([])
    app.setApplicationName("setup-store")
    QIcon.setThemeName("breeze")
    store = Store()
    errors = []
    store.errorOccurred.connect(errors.append)
    engine = QQmlApplicationEngine()
    engine.rootContext().setContextProperty("store", store)
    engine.load(QUrl.fromLocalFile(str(PROJECT / "store/Main.qml")))
    try:
        root = engine.rootObjects()[0]
        assert isinstance(root, QQuickWindow)
        context = engine.contextForObject(root)

        def js(code):
            expression = QQmlExpression(context, root, code)
            value, _ = expression.evaluate()
            assert not expression.hasError(), expression.error().toString()
            return value

        def wait_until(ready):
            for _ in range(300):
                QTest.qWait(30)
                assert not errors, errors
                if ready():
                    return
            raise RuntimeError("QML did not reach the requested state")

        def shot(name):
            QTest.qWait(80)
            if output := os.environ.get("STORE_TEST_SCREENSHOTS"):
                QTest.qWait(350)
                assert root.grabWindow().save(str(Path(output) / (name + ".png")))

        with patch.object(marketplace, "detect_system", return_value=SYSTEM), \
             patch.object(backend, "detect_hardware", return_value={}):
            store.refresh()
            wait_until(lambda: not store.loading)
            assert js("themeCount") >= 1 and js("componentCount") >= 19
            assert js("spotlights.length === 1 && catalogRows.every(item => !item.isPack)")
            shot("discover")
            js('navigate("themes")')
            assert js("shownItems.every(item => item.isPack)")
            shot("themes")
            theme = 'itemFor("setup/achref")'
            js(f"openDetails({theme}, 1)")
            assert js("selected.previews.length") >= 4
            shot("details")
            assert js("detailsLoader.item.saveView().photo === 1")
            choose = root.findChild(QObject, "chooseComponents")
            assert choose and choose.property("visible")
            choose.clicked.emit()
            shot("members")
            js('detailsLoader.item.toggle("app/dashboard", true)')
            js('openDetails(itemFor("app/dashboard"))')
            assert js("selected.id === 'app/dashboard'")
            js("back()")
            wait_until(lambda: js("detailsLoader.item.options.includes('app/dashboard')"))
            assert js("detailsLoader.item.saveView().photo === 1 && detailsLoader.item.saveView().y > 0")
            js('review(["setup/achref"], {"setup/achref":["app/dashboard"]}, "install")')
            wait_until(lambda: js("!!(reviewDialog.plan.rows || reviewDialog.plan.error)"))
            plan = json.loads(js("JSON.stringify(reviewDialog.plan)"))
            assert not plan.get("confirmation") and len(plan["rows"]) == 12, plan
            assert js("reviewDialog.canApply")
            shot("review")
            js("reviewDialog.close()")
            assert not backend.STATE_FILE.exists()
            js(f"viewMembers({theme})")
            assert js("shownItems.length === 18 && shownItems.every(item => !item.isPack)")
            js('categoryFilter = "ks"')
            assert js("shownItems.length") == 2
            shot("components")
            js('authorFilter = "achref"')
            assert js("shownItems.length") == 1
            js('compatibilityFilter = "no"')
            assert js("!shownItems.length")
            js("clearFilters()")
            js('searchBox.text = "glass menus"')
            assert js("shownItems.some(i => i.id === 'style/liquid-glass')")
            js("clearFilters()")
            root.resize(650, 560)
            js('openDetails(itemFor("fx/liquid-glass"))')
            shot("narrow")
            js("back()")
            js('navigate("installed")')
            assert js("!shownItems.length")
            shot("empty")
            root.resize(1210, 800)
            js("publishDialog.open()")
            QTest.qWait(300)
            js(f"publishDialog.edit({theme})")
            js("publishDialog.check()")
            draft = json.loads(js("JSON.stringify(publishDialog.draft)"))
            assert draft.get("id"), draft
            assert js("publishDialog.requiredIds.length === 10 && publishDialog.optionalIds.length === 8")
            shot("publish")
            js('publishDialog.requirements = {"fx/aura-glow":"1.0.1", "app/sound-panel":">=1"}')
            assert js('publishDialog.values.required.includes("fx/aura-glow==1.0.1")')
            assert js('publishDialog.values.optional.includes("app/sound-panel>=1")')
            js("publishDialog.check()")
            assert js("!!publishDialog.draft.id")
            js("publishDialog.close()")
            js('openAppearance(itemFor("app/dashboard"))')
            wait_until(lambda: js("!!dashboardEditor.item?.valid"))
            shot("dashboard")
            js("appearanceDialog.close()")
            QTest.qWait(250)
            js('openAppearance(itemFor("theme/notch-login"))')
            wait_until(lambda: js("!!loginEditor.item?.loadedScene"))
            js("editorTabs.setCurrentIndex(1)")
            js("loginEditor.item.loadedScene.playPreview()")
            shot("login")
            js("appearanceDialog.close()")
            QTest.qWait(250)
            js('openAppearance(itemFor("integration/clean-desktop"))')
            assert js("appearanceDialog.values.motion === 'balanced'")
            shot("customize")
            js("appearanceDialog.close()")
            js('navigate("discover")')
            js("downloadAllDialog.open()")
            wait_until(lambda: js("downloadAllDialog.chosen.length > 0"))
            assert js("downloadAllDialog.chosen.every(i => !i.manual && !i.isPack && !i.confirmation)")
            shot("bulk")
            js("downloadAllDialog.close()")
            # A retired layout needs its own acknowledgement, in addition to replacement.
            backend.save_state({"setup/liquid-glass": {
                "kind": "theme-pack", "dependencies": ["layout/liquid-glass"]},
                "layout/liquid-glass": {"managed": True, "confirmation": "Replace panels"}})
            store.refresh()
            wait_until(lambda: not store.loading)
            assert js("themeCount === 1 && itemFor('setup/achref').switchable")
            for accept in (True, False):
                js('review(["setup/achref"], {}, "install")')
                wait_until(lambda: js("!!(reviewDialog.plan.rows || reviewDialog.plan.error)"))
                assert js("reviewDialog.replacing && !!reviewDialog.plan.confirmation")
                layout = root.findChild(QObject, "confirmLayout")
                approval = root.findChild(QObject, "confirmReplacement")
                assert layout and approval and not js("reviewDialog.canApply")
                assert not layout.property("checked") and not approval.property("checked")
                if accept:
                    assert approval.setProperty("checked", True)
                    assert not js("reviewDialog.canApply")
                    assert layout.setProperty("checked", True) and js("reviewDialog.canApply")
                    shot("replace")
                js("reviewDialog.close()")
            assert "layout/liquid-glass" in backend.load_state()
            # Exercise old records and the cross-view update indicators without installing anything.
            backend.save_state({"fx/aura-glow": {"tree": "old", "version": "0.8"},
                                "setup/achref": {"tree": js(theme + ".tree"), "version": "1.0.0",
                                                       "kind": "theme-pack", "dependencies": ["fx/aura-glow"]}})
            store.refresh()
            wait_until(lambda: not store.loading)
            assert js("installedCount === 2 && updateCount === 2")
            js('navigate("updates")')
            assert js("safeUpdates.length === 2")
            shot("updates")
            js('navigate("components")')
            js('statusFilter = "updates"')
            assert js('shownItems.length === 1 && shownItems[0].id === "fx/aura-glow"')
            js('navigate("installed")')
            js('openDetails(itemFor("fx/aura-glow"))')
            assert js('selected.themes.includes("Clean Glass — Achref Edition")')
            shot("installed")
            target = backend.HOME / "test-interruption"
            target.write_bytes(b"original")
            journal = transaction.Journal(backend.DATA_DIR, lambda _: None)
            journal.__enter__()  # Leave the preimage journal in place, as after a crash.
            journal.write(target, b"partial")
            store.stateChanged.emit()
            assert js("store.recoveryRequired")
            js("recoveryDialog.open()")
            shot("recovery")
            js("recoveryDialog.customFooterActions[0].trigger()")
            wait_until(lambda: not store.job and not store.loading and not store.recoveryRequired)
            assert target.read_bytes() == b"original"
            root.close()
    finally:
        sip.delete(engine)


if __name__ == "__main__":
    exercise()

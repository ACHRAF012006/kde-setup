"""Setup Store GUI: PyQt6 + Kirigami (QML)."""
from __future__ import annotations

import os
import sys
import threading
from pathlib import Path

from PyQt6.QtCore import QObject, QUrl, pyqtProperty, pyqtSignal, pyqtSlot
from PyQt6.QtGui import QGuiApplication, QIcon
from PyQt6.QtQml import QQmlApplicationEngine

from . import backend


class Store(QObject):
    itemsChanged = pyqtSignal()
    stateChanged = pyqtSignal()
    logLine = pyqtSignal(str)
    errorOccurred = pyqtSignal(str)
    jobFinished = pyqtSignal(str, bool)
    scriptLoaded = pyqtSignal(str, str)

    _itemsReady = pyqtSignal(list)
    _loadFailed = pyqtSignal(str)
    _jobDone = pyqtSignal(str, bool, str)

    def __init__(self) -> None:
        super().__init__()
        self._items: list = []
        self._loading = False
        self._job = ""
        self._itemsReady.connect(self._onItems)
        self._loadFailed.connect(self._onLoadFailed)
        self._jobDone.connect(self._onJobDone)

    # ---------------------------------------------------------- properties
    @pyqtProperty("QVariantList", notify=itemsChanged)
    def items(self) -> list:
        return self._items

    @pyqtProperty(bool, notify=stateChanged)
    def loading(self) -> bool:
        return self._loading

    @pyqtProperty(str, notify=stateChanged)
    def job(self) -> str:
        return self._job

    @pyqtProperty(str, constant=True)
    def repo(self) -> str:
        return backend.repo_slug()

    @pyqtProperty("QVariantList", constant=True)
    def categories(self) -> list:
        cats = [{"key": k, "label": v[0], "icon": v[1]} for k, v in backend.CATEGORIES.items()]
        return cats + [{"key": "other", "label": backend.OTHER[0], "icon": backend.OTHER[1]}]

    # ---------------------------------------------------------- catalog
    @pyqtSlot()
    def refresh(self) -> None:
        if self._loading:
            return
        self._loading = True
        self.stateChanged.emit()

        def work() -> None:
            try:
                self._itemsReady.emit(backend.catalog())
            except Exception as e:  # network, git...
                self._loadFailed.emit(str(e))

        threading.Thread(target=work, daemon=True).start()

    def _onItems(self, items: list) -> None:
        self._items = items
        self._loading = False
        self.itemsChanged.emit()
        self.stateChanged.emit()

    def _onLoadFailed(self, msg: str) -> None:
        self._loading = False
        self.stateChanged.emit()
        self.errorOccurred.emit(msg)

    # ---------------------------------------------------------- jobs
    def _start(self, branch: str, fn) -> None:
        if self._job:
            self.errorOccurred.emit("Wait for the current installation to finish.")
            return
        self._job = branch
        self.stateChanged.emit()

        def work() -> None:
            try:
                fn(self.logLine.emit)
                self._jobDone.emit(branch, True, "")
            except Exception as e:
                self.logLine.emit(f"✗ {e}")
                self._jobDone.emit(branch, False, str(e))

        threading.Thread(target=work, daemon=True).start()

    def _onJobDone(self, branch: str, ok: bool, msg: str) -> None:
        self._job = ""
        self.stateChanged.emit()
        self.jobFinished.emit(branch, ok)
        if not ok:
            self.errorOccurred.emit(msg)
        self.refresh()

    @pyqtSlot(str)
    def install(self, branch: str) -> None:
        self._start(branch, lambda log: backend.install(branch, log, gui=True))

    @pyqtSlot(str)
    def uninstall(self, branch: str) -> None:
        self._start(branch, lambda log: backend.uninstall(branch, log))

    @pyqtSlot(str, str)
    def loadScript(self, branch: str, sha: str) -> None:
        threading.Thread(
            target=lambda: self.scriptLoaded.emit(branch, backend.install_script(branch, sha)),
            daemon=True,
        ).start()


def main() -> int:
    os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "org.kde.desktop")
    app = QGuiApplication(sys.argv)
    app.setApplicationName("setup-store")
    app.setApplicationDisplayName("Setup Store")
    app.setDesktopFileName("setup-store")
    app.setWindowIcon(QIcon.fromTheme("plasmadiscover", QIcon.fromTheme("system-software-install")))

    store = Store()
    engine = QQmlApplicationEngine()
    engine.rootContext().setContextProperty("store", store)
    engine.load(QUrl.fromLocalFile(str(Path(__file__).with_name("Main.qml"))))
    if not engine.rootObjects():
        return 1
    store.refresh()
    return app.exec()

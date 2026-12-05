"""Setup Store GUI: PyQt6 + Kirigami (QML)."""
from __future__ import annotations

import os
import shutil
import subprocess
import sys
import threading
from pathlib import Path

from PyQt6.QtCore import QObject, QUrl, pyqtProperty, pyqtSignal, pyqtSlot
from PyQt6.QtGui import QIcon
from PyQt6.QtQml import QQmlApplicationEngine
from PyQt6.QtWidgets import QApplication

from . import backend


class Store(QObject):
    itemsChanged = pyqtSignal()
    stateChanged = pyqtSignal()
    githubChanged = pyqtSignal()
    logLine = pyqtSignal(str)
    errorOccurred = pyqtSignal(str)
    jobFinished = pyqtSignal(str, bool)
    scriptLoaded = pyqtSignal(str, str)

    _itemsReady = pyqtSignal(list)
    _loadFailed = pyqtSignal(str)
    _jobDone = pyqtSignal(str, bool, str)
    _githubReady = pyqtSignal(dict)

    def __init__(self) -> None:
        super().__init__()
        self._items: list = []
        self._loading = False
        self._job = ""
        self._github: dict = {"ready": False, "login": "", "mode": "", "message": "Checking GitHub…"}
        self._itemsReady.connect(self._onItems)
        self._loadFailed.connect(self._onLoadFailed)
        self._jobDone.connect(self._onJobDone)
        self._githubReady.connect(self._onGithub)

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

    @pyqtProperty("QVariantList", constant=True)
    def kinds(self) -> list:
        return [{"key": k, "label": v["label"]} for k, v in backend.KINDS.items()]

    @pyqtProperty("QVariantMap", notify=githubChanged)
    def github(self) -> dict:
        return self._github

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
    def _start(self, label: str, fn) -> None:
        if self._job:
            self.errorOccurred.emit("Wait for the current job to finish.")
            return
        self._job = label
        self.stateChanged.emit()

        def work() -> None:
            try:
                fn(self.logLine.emit)
                self._jobDone.emit(label, True, "")
            except Exception as e:
                self.logLine.emit(f"✗ {e}")
                self._jobDone.emit(label, False, str(e))

        threading.Thread(target=work, daemon=True).start()

    def _onJobDone(self, label: str, ok: bool, msg: str) -> None:
        self._job = ""
        self.stateChanged.emit()
        self.jobFinished.emit(label, ok)
        if not ok:
            self.errorOccurred.emit(msg)
        self.refresh()

    @pyqtSlot(str)
    def install(self, item_id: str) -> None:
        self._start(item_id, lambda log: backend.install(item_id, log, gui=True))

    @pyqtSlot(str)
    def uninstall(self, item_id: str) -> None:
        self._start(item_id, lambda log: backend.uninstall(item_id, log))

    @pyqtSlot(str)
    def loadScript(self, item_id: str) -> None:
        threading.Thread(target=lambda: self.scriptLoaded.emit(item_id, backend.install_script(item_id)),
                         daemon=True).start()

    # ---------------------------------------------------------- publishing
    @pyqtSlot()
    def checkGithub(self) -> None:
        threading.Thread(target=lambda: self._githubReady.emit(backend.github_status()), daemon=True).start()

    def _onGithub(self, status: dict) -> None:
        self._github = status
        self.githubChanged.emit()

    @pyqtSlot()
    def signIn(self) -> None:
        """Open a terminal running the GitHub sign-in (it needs a browser and a one-time code)."""
        script = ("gh auth login --hostname github.com --git-protocol https --web && gh auth setup-git; "
                  "echo; read -rp 'Press Enter to close…'")
        if not shutil.which("gh"):
            script = ("echo 'Installing the GitHub CLI…'; sudo pacman -S --needed github-cli && " + script)
        for term in (["konsole", "-e"], ["kitty"], ["alacritty", "-e"], ["xterm", "-e"]):
            if shutil.which(term[0]):
                subprocess.Popen(term + ["bash", "-c", script])
                return
        self.errorOccurred.emit("No terminal found. Run: gh auth login --web && gh auth setup-git")

    @pyqtSlot(str, result="QVariantList")
    def sources(self, kind: str) -> list:
        return backend.local_sources(kind)

    @pyqtSlot(str, str, str, str, str)
    def publish(self, kind: str, path: str, name: str, description: str, version: str) -> None:
        self._start("publish", lambda log: backend.publish(kind, path, name, description, version, log))


def main() -> int:
    os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "org.kde.desktop")
    # QApplication (not QGuiApplication): widget styles such as Darkly crash without it
    app = QApplication(sys.argv)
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
    store.checkGithub()
    return app.exec()

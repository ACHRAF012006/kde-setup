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
    wallpaperColorsChanged = pyqtSignal()
    stateChanged = pyqtSignal()
    githubChanged = pyqtSignal()
    logLine = pyqtSignal(str)
    errorOccurred = pyqtSignal(str)
    jobFinished = pyqtSignal(str, bool)
    scriptLoaded = pyqtSignal(str, str)

    _itemsReady = pyqtSignal(list, dict)
    _loadFailed = pyqtSignal(str)
    _jobDone = pyqtSignal(str, bool, str)
    _githubReady = pyqtSignal(dict)
    _appUpdateReady = pyqtSignal(dict)
    appUpdateChanged = pyqtSignal()
    restartReady = pyqtSignal()

    def __init__(self) -> None:
        super().__init__()
        self._items: list = []
        self._desktop = {}
        self._wallpaper_colors = False
        self.readWallpaperColors()
        self._loading = False
        self._job = ""
        self._github: dict = {"ready": False, "login": "", "mode": "", "message": "Checking GitHub…"}
        self._itemsReady.connect(self._onItems)
        self._loadFailed.connect(self._onLoadFailed)
        self._jobDone.connect(self._onJobDone)
        self._githubReady.connect(self._onGithub)
        self._appUpdate: dict = {"available": False, "checking": False, "current": backend.app_version(),
                                 "latest": "", "message": ""}
        self._appUpdateReady.connect(self._onAppUpdate)
        self.restart_requested = False

    # ---------------------------------------------------------- properties
    @pyqtProperty("QVariantList", notify=itemsChanged)
    def items(self) -> list:
        return self._items

    @pyqtProperty(bool, notify=wallpaperColorsChanged)
    def wallpaperColors(self) -> bool:
        return self._wallpaper_colors

    @pyqtSlot()
    def readWallpaperColors(self) -> None:
        prefs = backend.plasma_preferences()
        self._wallpaper_colors = prefs.get("General", "accentColorFromWallpaper", fallback="false") == "true"
        self.wallpaperColorsChanged.emit()

    @pyqtSlot(bool)
    def setWallpaperColors(self, enabled: bool) -> None:
        self._start("wallpaper colors", lambda log: backend.set_wallpaper_colors(enabled))

    @pyqtProperty("QVariantMap", notify=itemsChanged)
    def desktop(self) -> dict:
        return self._desktop

    @pyqtSlot(str, result=str)
    def fileUrl(self, path: str) -> str:
        return QUrl.fromLocalFile(path).toString() if path else ""

    @pyqtSlot(QUrl, result=str)
    def localPath(self, url: QUrl) -> str:
        return url.toLocalFile()

    @pyqtProperty(bool, notify=stateChanged)
    def loading(self) -> bool:
        return self._loading

    @pyqtProperty(str, notify=stateChanged)
    def job(self) -> str:
        return self._job

    @pyqtProperty(str, constant=True)
    def repo(self) -> str:
        return backend.repo_slug()

    @pyqtProperty(bool, constant=True)
    def localCatalog(self) -> bool:
        return bool(backend.LOCAL_REPO)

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

    @pyqtProperty("QVariantMap", notify=appUpdateChanged)
    def appUpdate(self) -> dict:
        return self._appUpdate

    # ---------------------------------------------------------- the app itself
    @pyqtSlot()
    def checkAppUpdate(self) -> None:
        if self._appUpdate.get("checking"):
            return
        self._appUpdate = {**self._appUpdate, "checking": True}
        self.appUpdateChanged.emit()

        def work() -> None:
            try:
                status = backend.app_update_status()
            except Exception as e:
                status = {"available": False, "message": f"Couldn't check for app updates: {e}"}
            self._appUpdateReady.emit(status)

        threading.Thread(target=work, daemon=True).start()

    def _onAppUpdate(self, status: dict) -> None:
        self._appUpdate = {**self._appUpdate, **status, "checking": False}
        self.appUpdateChanged.emit()

    @pyqtSlot()
    def selfUpdate(self) -> None:
        def work(log) -> None:
            if backend.self_update(log):
                log("Restarting Setup Store…")
                self.restartReady.emit()

        self._start("self-update", work)

    @pyqtSlot()
    def restart(self) -> None:
        self.restart_requested = True
        QApplication.instance().quit()

    # ---------------------------------------------------------- catalog
    @pyqtSlot()
    def refresh(self) -> None:
        if self._loading:
            return
        self._loading = True
        self.stateChanged.emit()

        def work() -> None:
            try:
                self._itemsReady.emit(backend.catalog(), backend.desktop_status())
            except Exception as e:  # network, git...
                self._loadFailed.emit(str(e))

        threading.Thread(target=work, daemon=True).start()

    def _onItems(self, items: list, desktop: dict) -> None:
        self._items = items
        self._desktop = desktop
        self.readWallpaperColors()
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
        if label == "wallpaper colors":
            self.readWallpaperColors()
        else:
            self.refresh()

    @pyqtSlot(str)
    def install(self, item_id: str) -> None:
        self._start(item_id, lambda log: backend.install(item_id, log, gui=True))

    @pyqtSlot(str, "QStringList", bool, result="QVariantMap")
    def themePlan(self, item_id: str, selected: list, defaults: bool) -> dict:
        try:
            return backend.theme_plan(self._items, item_id, self.hardware, None if defaults else selected)
        except backend.StoreError as exc:
            return {"rows": [], "optional": [], "pending": [], "problems": [str(exc)], "packages": []}

    @pyqtSlot(str, "QStringList", "QVariantMap", str)
    def installTheme(self, item_id: str, optional: list, settings: dict, token: str) -> None:
        self._start(item_id, lambda log: backend.install(item_id, log, gui=True, optional=optional,
                                                         settings=settings, token=token))

    @pyqtSlot(str)
    def forceInstall(self, item_id: str) -> None:
        self._start(item_id, lambda log: backend.install(item_id, log, gui=True, force=True))

    @pyqtSlot(str)
    def reapplyWifi(self, item_id: str) -> None:
        self._start(item_id, lambda log: backend.reapply_wifi(item_id, log))

    @pyqtSlot("QStringList")
    def installAll(self, item_ids: list) -> None:
        ids = list(item_ids)
        if ids:
            self._start("all", lambda log: backend.install_all(ids, log, gui=True))

    @pyqtSlot(str)
    def uninstall(self, item_id: str) -> None:
        self._start(item_id, lambda log: backend.uninstall(item_id, log))

    @pyqtProperty("QVariantMap", constant=True)
    def hardware(self) -> dict:
        """Hardware capabilities detected when the Store opens."""
        if not hasattr(self, "_hw"):
            self._hw = backend.detect_hardware()
        return self._hw

    @pyqtProperty("QVariantMap", constant=True)
    def hardwareLabels(self) -> dict:
        return dict(backend.HARDWARE)

    @pyqtProperty(str, constant=True)
    def picturesDir(self) -> str:
        from PyQt6.QtCore import QStandardPaths
        return QUrl.fromLocalFile(QStandardPaths.writableLocation(QStandardPaths.StandardLocation.PicturesLocation)).toString()

    @pyqtSlot(str, result="QVariantMap")
    def customValues(self, item_id: str) -> dict:
        return backend.custom_values(item_id)

    @pyqtSlot(str, "QVariantMap")
    def applyCustom(self, item_id: str, values: dict) -> None:
        vals = {k: v for k, v in dict(values).items()}
        self._start(item_id, lambda log: backend.apply_custom(item_id, vals, log))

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
    if not backend.LOCAL_REPO:
        store.checkGithub()
        store.checkAppUpdate()
    code = app.exec()
    if store.restart_requested:
        # start the updated code in place of this process
        os.execve(sys.executable, [sys.executable, "-m", "store"],
                  {**os.environ, "PYTHONPATH": str(backend.APP_DIR)})
    return code

"""Setup Store GUI: PyQt6 + Kirigami (QML)."""
from __future__ import annotations

import json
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
    planReady = pyqtSignal(int, "QVariantMap")
    _reviewed = pyqtSignal(int, dict)

    _itemsReady = pyqtSignal(list)
    _loadFailed = pyqtSignal(str)
    _jobDone = pyqtSignal(str, bool, str)
    _githubReady = pyqtSignal(dict)
    _appUpdateReady = pyqtSignal(dict)
    appUpdateChanged = pyqtSignal()
    restartReady = pyqtSignal()

    def __init__(self) -> None:
        super().__init__()
        self._items: list = []
        self._request = 0
        self._plan = {}
        self._reviewed.connect(self._onReview)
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

    @pyqtProperty(bool, notify=stateChanged)
    def recoveryRequired(self) -> bool:
        return not self._job and (backend.DATA_DIR / "transaction/undo.json").is_file()

    @pyqtSlot()
    def recoverInstallation(self):
        from .engine import rollback
        self._start("recovery", rollback)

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

    @pyqtSlot("QStringList", "QVariantMap", str, result=int)
    def preview(self, ids, selections, operation):
        self._request += 1
        number, items = self._request, self._items
        self._plan = {}

        def work():
            try:
                plan = backend.preview(ids, selections, operation, items=items)
            except Exception as error:
                plan = {"error": str(error)}
            self._reviewed.emit(number, plan)

        threading.Thread(target=work, daemon=True).start()
        return number

    def _onReview(self, number, plan):
        if number == self._request:
            self._plan = plan
            self.planReady.emit(number, plan)

    @pyqtSlot(int, bool, bool)
    def confirmPlan(self, number, confirmed, replace_conflicts=False):
        if number != self._request or not self._plan.get("changes"):
            self.errorOccurred.emit("Review these changes again.")
            return
        plan, self._plan = self._plan, {}
        label = plan["roots"][0] if len(plan["roots"]) == 1 else "all"
        self._start(label, lambda log: backend.execute_plan(
            plan, log, gui=True, confirmed=confirmed, replace_conflicts=replace_conflicts))

    @pyqtSlot(str)
    def install(self, item_id: str) -> None:
        self._start(item_id, lambda log: backend.install(item_id, log, gui=True))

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

    @pyqtSlot("QVariantMap", result="QVariantMap")
    def checkDraft(self, values):
        from .publishing import prepare
        try:
            login = self._github.get("login") or "local"
            draft = prepare(login, self._items, **values)
            return {"id": draft.key, "manifest": json.dumps(draft.manifest, ensure_ascii=False, indent=2)}
        except (KeyError, ValueError, OSError, TypeError, backend.StoreError) as error:
            return {"error": str(error)}

    @pyqtSlot(str, str, str, "QStringList", "QStringList", str)
    def publishTheme(self, name, description, version, required, optional, preview):
        self._start("publish", lambda log: backend.publish_theme(
            name, description, version, required, optional, preview, log))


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
    # Destroy bindings while their Python context object is still alive.
    from PyQt6 import sip
    sip.delete(engine)
    if store.restart_requested:
        # start the updated code in place of this process
        os.execve(sys.executable, [sys.executable, "-m", "store"],
                  {**os.environ, "PYTHONPATH": str(backend.APP_DIR)})
    return code

"""Forward KWin fullscreen changes and Plasma OSD signals to the Notch."""

import json
import os
import sys
from pathlib import Path

from PyQt6.QtCore import QCoreApplication, QObject, QSocketNotifier, pyqtClassInfo, pyqtSlot
from PyQt6.QtDBus import QDBusConnection, QDBusInterface, QDBusMessage


@pyqtClassInfo("D-Bus Interface", "org.achref.Notch.Fullscreen")
class Fullscreen(QObject):
    @pyqtSlot()
    def notifyBanner(self):
        print(json.dumps({"banner": True}), flush=True)

    @pyqtSlot(str)
    def toggleNotch(self, output):
        print(json.dumps({"toggle": output}), flush=True)

    @pyqtSlot(str)
    def switchDesktop(self, direction):
        print(json.dumps({"desktop": direction}), flush=True)

    @pyqtSlot(str)
    def setOutput(self, output):
        print(json.dumps(output), flush=True)


class SystemOsd(QObject):
    @pyqtSlot(bool)
    def prepareForSleep(self, sleeping):
        if not sleeping:
            print(json.dumps({"resume": True}), flush=True)

    @pyqtSlot(str, int, int, str)
    def progress(self, icon, percent, maximum, text):
        print(json.dumps({"osd": True, "icon": icon, "text": text,
                          "percent": percent, "maximum": maximum}), flush=True)

    @pyqtSlot(str, str)
    def message(self, icon, text):
        self.progress(icon, -1, 0, text)


def main():
    app = QCoreApplication(sys.argv)
    # A terminated Quickshell must not leave the bus name held across restarts.
    parent_fd = os.pidfd_open(os.getppid())
    parent = QSocketNotifier(parent_fd, QSocketNotifier.Type.Read, app)
    parent.activated.connect(lambda *_: app.quit())
    bus = QDBusConnection.sessionBus()
    bridge = Fullscreen()
    if not bus.registerService("org.achref.Notch"):
        return 1
    if not bus.registerObject("/Fullscreen", bridge, QDBusConnection.RegisterOption.ExportAllSlots):
        return 1

    osd = SystemOsd()
    system = QDBusConnection.systemBus()
    system.connect("org.freedesktop.login1", "/org/freedesktop/login1",
                   "org.freedesktop.login1.Manager", "PrepareForSleep", osd.prepareForSleep)
    service = "org.kde.plasmashell"
    path = "/org/kde/osdService"
    interface = "org.kde.osdService"
    bus.connect(service, path, interface, "osdProgress", osd.progress)
    bus.connect(service, path, interface, "osdText", osd.message)

    scripting = QDBusInterface("org.kde.KWin", "/Scripting", "org.kde.kwin.Scripting", bus)
    plugin = "achref-notch-fullscreen"
    scripting.call("unloadScript", plugin)
    result = scripting.call("loadScript", str(Path(__file__).with_suffix(".js")), plugin)
    if result.type() != QDBusMessage.MessageType.ReplyMessage or result.arguments()[0] < 0:
        print("Could not load the KWin fullscreen script", file=sys.stderr)
        return 1
    shortcut = "achref-notch-shortcut"
    scripting.call("unloadScript", shortcut)
    try:
        settings = json.loads(Path(__file__).with_name("config.json").read_text())
    except (OSError, ValueError):
        settings = {}
    if settings.get("useShortcut") is True:
        scripting.call("loadScript", str(Path(__file__).with_name("shortcut.js")), shortcut)
    scripting.call("start")
    return app.exec()


if __name__ == "__main__":
    sys.exit(main())

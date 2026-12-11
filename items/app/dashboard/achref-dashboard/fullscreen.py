"""Forward KWin fullscreen changes to the dashboard over stdout."""

import json
import sys
from pathlib import Path

from PyQt6.QtCore import QCoreApplication, QObject, pyqtClassInfo, pyqtSlot
from PyQt6.QtDBus import QDBusConnection, QDBusInterface, QDBusMessage


@pyqtClassInfo("D-Bus Interface", "org.achref.Notch.Fullscreen")
class Fullscreen(QObject):
    @pyqtSlot(str)
    def setOutput(self, output):
        print(json.dumps(output), flush=True)


def main():
    app = QCoreApplication(sys.argv)
    bus = QDBusConnection.sessionBus()
    bridge = Fullscreen()
    if not bus.registerService("org.achref.Notch"):
        return 1
    if not bus.registerObject("/Fullscreen", bridge, QDBusConnection.RegisterOption.ExportAllSlots):
        return 1

    scripting = QDBusInterface("org.kde.KWin", "/Scripting", "org.kde.kwin.Scripting", bus)
    plugin = "achref-notch-fullscreen"
    scripting.call("unloadScript", plugin)
    result = scripting.call("loadScript", str(Path(__file__).with_suffix(".js")), plugin)
    if result.type() != QDBusMessage.MessageType.ReplyMessage or result.arguments()[0] < 0:
        print("Could not load the KWin fullscreen script", file=sys.stderr)
        return 1
    scripting.call("start")
    return app.exec()


if __name__ == "__main__":
    sys.exit(main())

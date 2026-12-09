// Sound Mixer's page in the tray panel: devices and apps.
import QtQuick
import qs

Item {
    readonly property string title: "Sound"
    readonly property string glyph: Theme.iVolHigh
    readonly property var settings: ["kcmshell6", "kcm_pulseaudio"]
    implicitHeight: content.implicitHeight
    AudioPage { id: content; width: parent.width }
}

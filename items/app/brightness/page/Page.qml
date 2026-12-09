// Brightness's page in the tray panel: screens and night light.
import QtQuick
import qs

Item {
    readonly property string title: "Brightness"
    readonly property string glyph: Theme.icon(0xF00DF)
    readonly property var settings: ["systemsettings", "kcm_nightlight"]
    implicitHeight: content.implicitHeight
    BrightnessPage { id: content; width: parent.width }
    Component.onCompleted: Bright.active = true
    Component.onDestruction: Bright.active = false
}

// Bluetooth's page in the tray panel.
import QtQuick
import qs

Item {
    readonly property string title: "Bluetooth"
    readonly property string glyph: Theme.icon(0xF00AF)
    readonly property var settings: ["systemsettings", "kcm_bluetooth"]
    implicitHeight: content.implicitHeight
    BluetoothPage { id: content; width: parent.width }
}

// Battery's page in the tray panel: battery, power mode, keep awake, device batteries.
import QtQuick
import qs

Item {
    readonly property string title: Power.hasBattery ? "Battery" : "Power"
    readonly property string glyph: Power.hasBattery ? Theme.icon(0xF0079) : Theme.icon(0xF0425)
    readonly property var settings: ["systemsettings", "kcm_powerdevilprofilesconfig"]
    implicitHeight: content.implicitHeight
    BatteryPage { id: content; width: parent.width }
}

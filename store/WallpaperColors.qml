import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2

RowLayout {
    id: control
    required property var catalog
    Layout.fillWidth: true

    QQC2.Switch {
        objectName: "followWallpaper"
        Accessible.name: title.text
        enabled: control.catalog.job === ""
        checked: control.catalog.wallpaperColors
        onToggled: control.catalog.setWallpaperColors(checked)
    }
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 2
        QQC2.Label {
            id: title
            Layout.fillWidth: true
            text: "Match colors to desktop wallpaper"
            font.bold: true
            wrapMode: Text.WordWrap
        }
        QQC2.Label {
            Layout.fillWidth: true
            opacity: 0.78
            text: control.catalog.wallpaperColors
                ? "Plasma follows the main display’s wallpaper. Turn off to return to fixed colors."
                : "Use the wallpaper’s accent in Plasma and compatible panels. No theme installation needed."
            wrapMode: Text.WordWrap
        }
    }
}

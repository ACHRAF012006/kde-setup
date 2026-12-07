import QtQuick
import QtQuick.Effects

// Round profile picture, or the first letter of the name on an accent circle
Item {
    id: a
    property string source: Stats.avatar
    property string name: Stats.fullName || Stats.userName

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        gradient: Gradient {
            GradientStop { position: 0; color: Theme.accent }
            GradientStop { position: 1; color: Qt.darker(Theme.accent, 1.6) }
        }
        visible: img.status !== Image.Ready
        Txt {
            anchors.centerIn: parent
            text: (a.name || "?").charAt(0).toUpperCase()
            font.pixelSize: a.width * 0.42
            font.weight: Font.Bold
        }
    }
    Image {
        id: img
        anchors.fill: parent
        source: a.source
        fillMode: Image.PreserveAspectCrop
        visible: false
        sourceSize: Qt.size(width * 2, height * 2)
    }
    MultiEffect {
        anchors.fill: parent
        source: img
        visible: img.status === Image.Ready
        maskEnabled: true
        maskSource: mask
    }
    Item {
        id: mask
        anchors.fill: parent
        layer.enabled: true
        visible: false
        Rectangle { anchors.fill: parent; radius: width / 2 }
    }
}

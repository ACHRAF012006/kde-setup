import QtQuick
import QtQuick.Effects

// Rounded album cover with a music-note placeholder
Item {
    id: art
    property real radius: Theme.radiusSmall

    Rectangle {
        anchors.fill: parent
        radius: art.radius
        color: Theme.accentSoft
        Icon { anchors.centerIn: parent; text: Theme.iMusic; size: parent.width * 0.4; color: Theme.accent }
    }
    Image {
        id: img
        anchors.fill: parent
        source: Media.art
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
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
        Rectangle { anchors.fill: parent; radius: art.radius }
    }
}

import QtQuick
import QtQuick.Effects

// Rounded album cover with a music-note placeholder
Item {
    id: art
    property real radius: Theme.radiusSmall
    property bool clickToRaise: false     // click brings the playing app to the front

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

    Rectangle {
        anchors.fill: parent
        anchors.margins: 1
        radius: Math.max(0, art.radius - 1)
        visible: img.status === Image.Ready
        color: "transparent"
        border.color: Qt.rgba(1, 1, 1, 0.10)
        border.width: 1
    }

    MouseArea {
        id: raiseArea
        anchors.fill: parent
        enabled: art.clickToRaise && Media.canRaise
        hoverEnabled: true
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: Media.raise()
    }
    // a gentle lift on hover, like a button
    states: State {
        when: !Theme.reduceMotion && raiseArea.enabled && raiseArea.containsMouse
        PropertyChanges { art.scale: raiseArea.pressed ? 0.97 : 1.04 }
    }
    transitions: Transition { NumberAnimation { property: "scale"; duration: Theme.animFast; easing.type: Easing.OutCubic } }
}

import QtQuick

Rectangle {
    id: card
    default property alias content: inner.data
    property int padding: Theme.pad
    property bool hoverable: false
    readonly property alias hovered: hover.hovered

    radius: Theme.radiusSmall
    color: hoverable && hover.hovered ? Theme.cardHover : Theme.card
    border.width: 1
    border.color: hoverable && hover.hovered ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35) : Theme.border
    Behavior on color { ColorAnimation { duration: Theme.animFast } }
    Behavior on border.color { ColorAnimation { duration: Theme.animFast } }

    HoverHandler { id: hover }

    // entrance: cards with order >= 0 fade and rise in one after another when the panel opens
    property int order: -1
    transform: Translate { id: lift }
    function syncEntrance() {
        if (Ui.shown && !Theme.reduceMotion) {
            enter.restart()
        } else {
            enter.stop()
            opacity = Ui.shown ? 1 : 0
            lift.y = Theme.reduceMotion ? 0 : 16
        }
    }

    Connections {
        target: Ui
        enabled: card.order >= 0
        function onShownChanged() { card.syncEntrance() }
    }
    Connections {
        target: Theme
        enabled: card.order >= 0
        function onReduceMotionChanged() { card.syncEntrance() }
    }
    Component.onCompleted: if (order >= 0) syncEntrance()
    SequentialAnimation {
        id: enter
        PauseAnimation { duration: 40 + Math.max(0, card.order) * 45 }
        ParallelAnimation {
            NumberAnimation { target: card; property: "opacity"; to: 1; duration: 260; easing.type: Easing.OutCubic }
            NumberAnimation { target: lift; property: "y"; to: 0; duration: 380; easing.type: Easing.OutBack; easing.overshoot: 1.2 }
        }
    }

    Item {
        id: inner
        anchors.fill: parent
        anchors.margins: card.padding
    }
}

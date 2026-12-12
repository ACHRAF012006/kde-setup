import QtQuick

// Pill-shaped switch between a few options, with a sliding highlight (like the dashboard tabs)
Rectangle {
    id: seg
    property var model: []               // [{ name, icon }]
    property int current: 0
    signal picked(int index)

    implicitHeight: 34
    radius: Theme.radiusSmall
    color: Theme.card
    border.width: 1
    border.color: Theme.border
    readonly property real itemWidth: (width - 8) / Math.max(1, model.length)

    Rectangle {
        x: 4 + seg.current * seg.itemWidth
        y: 4
        width: seg.itemWidth
        height: parent.height - 8
        radius: Theme.radiusSmall - 4
        color: Theme.accentSoft
        border.width: 1
        border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45)
        Behavior on x { NumberAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }
    }
    Row {
        x: 4
        height: parent.height
        Repeater {
            model: seg.model
            Item {
                required property var modelData
                required property int index
                readonly property bool on: seg.current === index
                width: seg.itemWidth
                height: seg.height
                Row {
                    anchors.centerIn: parent
                    spacing: 7
                    Icon { visible: !!modelData.icon; text: modelData.icon || ""; size: 14; height: 18; color: on ? Theme.accentInk : Theme.subtext }
                    Txt { text: modelData.name; height: 18; color: on ? Theme.text : Theme.subtext; font.weight: on ? Font.DemiBold : Font.Normal }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { seg.current = index; seg.picked(index) }
                }
            }
        }
    }
}

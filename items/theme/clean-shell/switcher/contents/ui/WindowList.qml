pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PC3

Item {
    id: root
    property alias model: list.model
    property alias currentIndex: list.currentIndex
    signal chosen(int index)
    readonly property int gap: Kirigami.Units.smallSpacing
    readonly property int rowHeight: Math.max(title.implicitHeight, Kirigami.Units.iconSizes.medium) + 4 * gap
    implicitWidth: Kirigami.Units.gridUnit * 24
    implicitHeight: headingRow.height + gap + rowHeight * Math.max(1, Math.min(8, list.count))

    RowLayout {
        id: headingRow
        width: parent.width
        height: title.implicitHeight + 3 * root.gap
        PC3.Label {
            id: title
            Layout.leftMargin: root.gap
            Layout.fillWidth: true
            text: list.count ? qsTr("Windows") : qsTr("No open windows")
            font.bold: true
        }
        PC3.Label {
            Layout.rightMargin: root.gap
            visible: list.count > 0
            text: (list.currentIndex + 1) + " / " + list.count
            color: Kirigami.Theme.linkColor
        }
    }

    ListView {
        id: list
        anchors.top: headingRow.bottom
        anchors.topMargin: root.gap
        anchors.bottom: parent.bottom
        width: parent.width
        clip: true
        focus: true
        boundsBehavior: Flickable.StopAtBounds
        keyNavigationEnabled: false
        highlightMoveDuration: 0
        delegate: Rectangle {
            id: entry
            required property var model
            required property int index
            readonly property bool selected: ListView.isCurrentItem
            readonly property color accent: Kirigami.Theme.highlightColor
            width: list.width
            height: root.rowHeight - root.gap
            radius: 2 * root.gap
            color: Qt.alpha(accent, selected ? 0.21 : hover.hovered ? 0.10 : 0)
            border.color: selected ? Qt.alpha(accent, 0.68) : "transparent"
            Accessible.name: captionLabel.text
            Accessible.role: Accessible.ListItem
            Accessible.selected: selected
            HoverHandler { id: hover }
            TapHandler {
                onTapped: {
                    list.currentIndex = entry.index
                    root.chosen(entry.index)
                }
            }
            RowLayout {
                anchors.fill: parent
                anchors.margins: 2 * root.gap
                spacing: 2 * root.gap
                Kirigami.Icon {
                    source: entry.model.icon
                    Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
                    Layout.preferredHeight: Layout.preferredWidth
                    opacity: entry.model.minimized ? 0.6 : 1
                }
                PC3.Label {
                    id: captionLabel
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: entry.model.caption
                    textFormat: Text.PlainText
                    elide: Text.ElideMiddle
                    font.bold: entry.selected
                }
                Kirigami.Icon {
                    visible: entry.model.minimized
                    source: "window-minimize-symbolic"
                    Accessible.name: qsTr("Minimized")
                    Layout.preferredWidth: Kirigami.Units.iconSizes.small
                    Layout.preferredHeight: Layout.preferredWidth
                }
            }
        }
        spacing: root.gap
    }

    Keys.onPressed: event => {
        const n = list.count
        if (!n) return
        switch (event.key) {
        case Qt.Key_Home: list.currentIndex = 0; break
        case Qt.Key_End: list.currentIndex = n - 1; break
        case Qt.Key_Left:
        case Qt.Key_Up: list.currentIndex = (list.currentIndex + n - 1) % n; break
        case Qt.Key_Right:
        case Qt.Key_Down: list.currentIndex = (list.currentIndex + 1) % n; break
        default: return
        }
        event.accepted = true
    }
}

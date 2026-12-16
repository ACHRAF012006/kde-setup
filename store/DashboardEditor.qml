pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import "../items/app/dashboard/achref-dashboard/DashboardLayout.js" as LayoutSpec

ColumnLayout {
    id: editor
    required property var values
    signal changed(string key, var value)
    property int selected: 0
    readonly property var layout: values.cardLayout || ({})
    readonly property var tabs: values.dashboardTabs || ({})
    readonly property var card: LayoutSpec.cards[selected]
    readonly property var box: LayoutSpec.geometry(layout, card)
    readonly property bool valid: LayoutSpec.valid(layout)
        && LayoutSpec.tabs.some(entry => tabs[entry.key] !== false)

    function updateBox(field, value) {
        const current = {x: box.x, y: box.y, w: box.w, h: box.h}
        current[field] = value
        const next = Object.assign({}, layout)
        next[card.key] = current
        changed("cardLayout", next)
    }

    spacing: Kirigami.Units.largeSpacing

    RowLayout {
        Layout.fillWidth: true
        Kirigami.Heading { level: 3; text: "Dashboard layout"; Layout.fillWidth: true }
        QQC2.Button { text: "Classic"; onClicked: editor.changed("cardLayout", {}) }
        QQC2.Button { text: "Mirrored"; onClicked: editor.changed("cardLayout", LayoutSpec.mirrored()) }
    }

    GridLayout {
        Layout.fillWidth: true
        columns: width >= Kirigami.Units.gridUnit * 26 ? 2 : 1
        columnSpacing: Kirigami.Units.largeSpacing * 2
        rowSpacing: Kirigami.Units.largeSpacing

        Rectangle {
            id: canvas
            Layout.fillWidth: true
            Layout.preferredHeight: width * LayoutSpec.height / LayoutSpec.width
            Layout.alignment: Qt.AlignTop
            Layout.minimumWidth: 200
            radius: Kirigami.Units.smallSpacing
            color: Kirigami.Theme.backgroundColor
            border.color: Kirigami.Theme.disabledTextColor
            clip: true
            readonly property real ratio: width / LayoutSpec.width

            Repeater {
                model: LayoutSpec.cards
                delegate: QQC2.AbstractButton {
                    id: cardButton
                    required property var modelData
                    required property int index
                    readonly property var box: LayoutSpec.geometry(editor.layout, modelData)
                    x: box.x * canvas.ratio
                    y: box.y * canvas.ratio
                    width: box.w * canvas.ratio
                    height: box.h * canvas.ratio
                    text: modelData.label
                    onClicked: editor.selected = index
                    contentItem: QQC2.Label {
                        text: cardButton.text
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                    }
                    background: Rectangle {
                        radius: Kirigami.Units.smallSpacing
                        color: editor.selected === cardButton.index
                            ? Qt.tint(Kirigami.Theme.alternateBackgroundColor, Qt.alpha(Kirigami.Theme.highlightColor, 0.24))
                            : Kirigami.Theme.alternateBackgroundColor
                        border.width: 1
                        border.color: cardButton.visualFocus ? Kirigami.Theme.textColor
                            : editor.selected === cardButton.index ? Kirigami.Theme.highlightColor : Qt.alpha(Kirigami.Theme.textColor, 0.14)
                    }
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.preferredWidth: 290
            Layout.alignment: Qt.AlignTop
            RowLayout {
                Layout.fillWidth: true
                QQC2.Label { text: "Card" }
                QQC2.ComboBox {
                    Layout.fillWidth: true
                    Accessible.name: "Dashboard card"
                    model: LayoutSpec.cards
                    textRole: "label"
                    currentIndex: editor.selected
                    onActivated: editor.selected = currentIndex
                }
            }

            GridLayout {
                columns: 2
                Layout.fillWidth: true
                Repeater {
                    model: [
                        { key: "x", name: "Left position", min: 0, max: LayoutSpec.width - 140 },
                        { key: "y", name: "Top position", min: 0, max: LayoutSpec.height - 70 },
                        { key: "w", name: "Width", min: 140, max: LayoutSpec.width },
                        { key: "h", name: "Height", min: 70, max: LayoutSpec.height }
                    ]
                    ColumnLayout {
                        id: coordinate
                        required property var modelData
                        Layout.fillWidth: true
                        QQC2.Label { text: coordinate.modelData.name }
                        QQC2.SpinBox {
                            Layout.fillWidth: true
                            Accessible.name: coordinate.modelData.name
                            editable: true
                            stepSize: 10
                            from: coordinate.modelData.min
                            to: coordinate.modelData.max
                            value: editor.box[coordinate.modelData.key]
                            onValueModified: editor.updateBox(coordinate.modelData.key, value)
                        }
                    }
                }
            }

            QQC2.Label { text: "Dashboard size · " + Math.round(Number(editor.values.dashboardScale) * 100) + "%" }
            QQC2.Slider {
                Layout.fillWidth: true
                Accessible.name: "Dashboard size"
                from: 0.75
                to: 1.15
                stepSize: 0.05
                value: Number(editor.values.dashboardScale)
                onMoved: editor.changed("dashboardScale", Math.round(value * 100) / 100)
            }
        }
    }

    QQC2.Label {
        Layout.fillWidth: true
        visible: !LayoutSpec.valid(editor.layout)
        text: "Keep every card inside the layout and leave room between cards."
        wrapMode: Text.WordWrap
        color: Kirigami.Theme.negativeTextColor
    }

    Kirigami.Heading { level: 3; text: "Visible tabs" }
    Flow {
        Layout.fillWidth: true
        Layout.preferredHeight: implicitHeight
        spacing: Kirigami.Units.smallSpacing
        Repeater {
            model: LayoutSpec.tabs
            QQC2.CheckBox {
                required property var modelData
                text: modelData.label
                checked: editor.tabs[modelData.key] !== false
                onToggled: {
                    const next = Object.assign({}, editor.tabs)
                    next[modelData.key] = checked
                    editor.changed("dashboardTabs", next)
                }
            }
        }
    }
    QQC2.Label {
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        text: LayoutSpec.tabs.some(entry => editor.tabs[entry.key] !== false)
            ? "The Timer tab appears when the Timer item is installed."
            : "Keep at least one tab visible."
    }
}

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// Keep the whole desktop in frame, including panels on either edge.
Controls.AbstractButton {
    id: card
    required property var entry
    property bool featured: false
    readonly property bool stacked: width < Kirigami.Units.gridUnit * 34
    readonly property int inset: Math.round(Kirigami.Units.gridUnit * 1.25)
    readonly property bool dark: Kirigami.Theme.backgroundColor.hslLightness < 0.5
    readonly property color ink: dark ? "#f6f5ff" : "#191b3a"
    readonly property int lightIndex: entry.previews.findIndex(image => /\blight\b/i.test(image.label))
    readonly property int darkIndex: entry.previews.findIndex(image => /\bdark\b/i.test(image.label))
    readonly property bool hasVariants: lightIndex >= 0 && darkIndex >= 0 && darkIndex !== lightIndex
    property bool showDark: dark
    readonly property int previewIndex: hasVariants ? (showDark ? darkIndex : lightIndex) : 0
    implicitHeight: layout.implicitHeight + inset * 2
    padding: inset
    hoverEnabled: true
    activeFocusOnTab: true
    Accessible.name: entry.name
    background: Rectangle {
        radius: 17
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: card.dark ? "#252339" : "#e8ebff" }
            GradientStop { position: 1; color: card.dark ? "#393455" : "#d5d6f3" }
        }
        border.color: card.visualFocus || card.hovered ? Kirigami.Theme.highlightColor : Qt.alpha(card.ink, 0.09)
        border.width: card.visualFocus ? 2 : 1
    }
    contentItem: GridLayout {
        id: layout
        columns: card.stacked ? 1 : 2
        columnSpacing: card.inset
        rowSpacing: card.inset
        ColumnLayout {
            Layout.fillWidth: true
            Layout.preferredWidth: card.stacked ? layout.width : layout.width * 0.44
            Layout.alignment: Qt.AlignVCenter
            spacing: Kirigami.Units.mediumSpacing
            RowLayout {
                Layout.fillWidth: true
                Kirigami.Icon {
                    source: card.featured ? "favorite" : "preferences-desktop-theme-global"
                    implicitWidth: 18
                    implicitHeight: 18
                    isMask: true
                    color: card.dark ? "#c4bbff" : "#5953a3"
                }
                Controls.Label {
                    text: card.featured ? "FEATURED THEME" : "COMPLETE THEME"
                    color: card.dark ? "#c4bbff" : "#5953a3"
                    font.pixelSize: Math.round(Kirigami.Units.gridUnit * 0.66)
                    font.letterSpacing: 1.3
                    font.weight: Font.DemiBold
                }
            }
            Controls.Label {
                Layout.fillWidth: true
                text: card.entry.name
                textFormat: Text.PlainText
                font.pixelSize: Math.round(Kirigami.Units.gridUnit * (card.stacked ? 1.25 : 1.45))
                font.weight: Font.DemiBold
                wrapMode: Text.WordWrap
                color: card.ink
            }
            Controls.Label {
                Layout.fillWidth: true
                text: card.entry.summary || card.entry.description
                textFormat: Text.PlainText
                wrapMode: Text.WordWrap
                maximumLineCount: 3
                elide: Text.ElideRight
                color: card.ink
                opacity: 0.87
            }
            Controls.Label {
                Layout.fillWidth: true
                text: [card.entry.author, card.entry.version ? "v" + card.entry.version : "",
                       card.entry.requires.length + card.entry.optional.length + " components"].filter(Boolean).join("  ·  ")
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                color: card.ink
                opacity: 0.76
                font: Kirigami.Theme.smallFont
            }
            Controls.Label {
                Layout.fillWidth: true
                text: (card.entry.switchable ? "Switch available" : card.entry.compatible ? card.entry.compatibilityLabel || "Compatible" : "Compatibility issue")
                    + (card.entry.updateAvailable ? "  ·  Update available" : card.entry.installed ? "  ·  Installed" : "")
                color: card.ink
                font: Kirigami.Theme.smallFont
                wrapMode: Text.WordWrap
            }
            RowLayout {
                Layout.topMargin: Kirigami.Units.mediumSpacing
                spacing: Kirigami.Units.smallSpacing
                Controls.Button {
                    id: explore
                    text: "Explore theme"
                    icon.name: "go-next"
                    highlighted: true
                    onClicked: card.clicked()
                }
                Controls.ToolButton {
                    visible: card.hasVariants
                    text: card.showDark ? "Preview light" : "Preview dark"
                    icon.name: card.showDark ? "weather-clear" : "weather-clear-night"
                    display: layout.width < 820 && !card.stacked ? Controls.AbstractButton.IconOnly
                                                                  : Controls.AbstractButton.TextBesideIcon
                    Controls.ToolTip.visible: hovered
                    Controls.ToolTip.text: text
                    onClicked: card.showDark = !card.showDark
                }
            }
        }
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredWidth: card.stacked ? layout.width : layout.width * 0.56
            Layout.preferredHeight: width * Math.max(0.52, Math.min(0.67,
                desktop.implicitWidth > 0 ? desktop.implicitHeight / desktop.implicitWidth : 0.625))
            Layout.alignment: Qt.AlignVCenter
            radius: 10
            color: Qt.alpha(card.ink, 0.06)
            border.color: Qt.alpha(card.ink, 0.13)
            Image {
                id: desktop
                anchors.fill: parent
                anchors.margins: 2
                asynchronous: true
                sourceSize.width: 1440
                source: card.entry.previews[card.previewIndex]?.url || card.entry.screenshot
                fillMode: Image.PreserveAspectFit
                Accessible.name: card.entry.previews[card.previewIndex]?.label || ""
            }
            Kirigami.Icon {
                anchors.centerIn: parent
                source: card.entry.icon
                visible: desktop.status !== Image.Ready
                width: Kirigami.Units.iconSizes.huge
                height: width
            }
        }
    }
}

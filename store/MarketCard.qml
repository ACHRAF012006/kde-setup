pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami

Controls.AbstractButton {
    id: card
    required property var entry
    property bool gallery: false
    property bool library: false
    property bool busy: false
    signal manage()
    signal customize()
    signal reapplyWifi()
    hoverEnabled: true
    activeFocusOnTab: true
    padding: Kirigami.Units.largeSpacing * 1.3
    Accessible.name: entry.name + " • " + statusText.text
    background: Rectangle {
        radius: 13
        color: Kirigami.Theme.backgroundColor
        Kirigami.Theme.colorSet: Kirigami.Theme.View
        border.width: card.visualFocus ? 2 : 1
        border.color: card.hovered || card.visualFocus ? Kirigami.Theme.highlightColor
            : Qt.alpha(Kirigami.Theme.textColor, 0.14)
    }
    contentItem: ColumnLayout {
        spacing: Kirigami.Units.mediumSpacing
        Rectangle {
            visible: card.gallery
            Layout.fillWidth: true
            Layout.preferredHeight: Kirigami.Units.gridUnit * 6.5
            radius: 8
            clip: true
            color: Qt.alpha(Kirigami.Theme.highlightColor, 0.07)
            Image {
                id: preview
                anchors.fill: parent
                source: card.gallery ? card.entry.screenshot : ""
                sourceSize.width: 720
                fillMode: card.entry.previews[0]?.thumbnail === "fit" ? Image.PreserveAspectFit : Image.PreserveAspectCrop
                verticalAlignment: card.entry.previews[0]?.thumbnail === "top" ? Image.AlignTop : Image.AlignVCenter
                mipmap: true
                asynchronous: true
            }
            Kirigami.Icon {
                visible: preview.status !== Image.Ready
                source: card.entry.icon
                fallback: "package-x-generic"
                anchors.centerIn: parent
                width: Kirigami.Units.iconSizes.huge
                height: width
            }
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.largeSpacing
            Kirigami.Icon {
                visible: !card.gallery
                source: card.entry.icon
                fallback: "package-x-generic"
                implicitWidth: Kirigami.Units.iconSizes.medium
                implicitHeight: implicitWidth
            }
            ColumnLayout {
                spacing: 2
                Layout.fillWidth: true
                Kirigami.Heading {
                    Layout.fillWidth: true
                    text: card.entry.name
                    textFormat: Text.PlainText
                    level: 3
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    Controls.ToolTip.text: text
                    Controls.ToolTip.visible: truncated && card.hovered
                }
                Controls.Label {
                    Layout.fillWidth: true
                    text: [card.entry.author || card.entry.source || "Main catalog",
                          card.entry.installedVersion && card.entry.installedVersion !== card.entry.version
                              ? card.entry.installedVersion + " → " + card.entry.version
                              : (card.entry.version ? "v" + card.entry.version : ""),
                          card.entry.categoryLabel].filter(Boolean).join("  ·  ")
                    textFormat: Text.PlainText
                    font: Kirigami.Theme.smallFont
                    opacity: 0.73
                    elide: Text.ElideRight
                }
            }
        }
        Controls.Label {
            Layout.fillWidth: true
            Layout.fillHeight: true
            text: card.library && (card.entry.themes || []).length
                  ? "Used by " + card.entry.themes.join(", ")
                  : card.entry.summary || card.entry.description
            textFormat: Text.PlainText
            maximumLineCount: 2
            elide: Text.ElideRight
            wrapMode: Text.WordWrap
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            Kirigami.Icon {
                source: !card.entry.compatible ? "dialog-warning" : card.entry.updateAvailable ? "update-none"
                        : card.entry.installed ? "emblem-checked" : "computer"
                implicitWidth: Kirigami.Units.iconSizes.small
                implicitHeight: implicitWidth
                color: statusText.color
                isMask: true
            }
            Controls.Label {
                id: statusText
                Layout.fillWidth: true
                font: Kirigami.Theme.smallFont
                color: !card.entry.compatible || card.entry.updateAvailable ? Kirigami.Theme.neutralTextColor
                       : card.entry.installed ? Kirigami.Theme.positiveTextColor : Kirigami.Theme.textColor
                opacity: card.entry.compatible && !card.entry.installed ? 0.76 : 1
                text: [card.entry.rebuild ? "Rebuild" : card.entry.updateAvailable ? "Update"
                           : card.entry.installed ? "Installed" : "",
                       card.entry.switchable ? "Replaces items" : !card.entry.compatible ? "Unsupported" : card.entry.compatibilityLabel || "Compatible"].filter(Boolean).join("  ·  ")
                elide: Text.ElideRight
            }
            Controls.Button {
                visible: card.entry.installed && card.entry.path === "app/fix-laptop-wifi-5ghz"
                enabled: !card.busy
                text: "Reapply"
                onClicked: card.reapplyWifi()
            }
            Controls.Button {
                visible: card.entry.installed && card.entry.customize.length > 0 && !card.entry.updateAvailable
                         && card.entry.path !== "app/fix-laptop-wifi-5ghz"
                text: "Customize"
                enabled: !card.busy
                onClicked: card.customize()
            }
            Controls.Button {
                visible: !card.entry.installed || card.entry.updateAvailable
                text: card.entry.isPack || !card.entry.compatible ? "Details"
                    : card.entry.rebuild ? "Rebuild" : card.entry.updateAvailable ? "Update" : "Install"
                enabled: !card.busy
                onClicked: card.entry.isPack || !card.entry.compatible ? card.clicked() : card.manage()
            }
        }
    }
}

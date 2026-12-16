pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami

Kirigami.Dialog {
    id: dialog
    objectName: "reviewDialog"
    required property var app
    required property var backend
    property int request: -1
    property string operation
    property var plan: ({})
    readonly property bool remove: operation === "remove"
    readonly property bool replacing: (plan.replacements || []).length > 0
    readonly property bool canApply: !!plan.changes && !plan.error && dialog.backend.job === ""
                                     && (!replacing || replaceConsent.checked)
                                     && (!plan.confirmation || consent.checked)
    title: remove ? "Review removal" : replacing ? "Review replacements" : "Review installation"
    maximumWidth: Kirigami.Units.gridUnit * 39
    preferredWidth: Kirigami.Units.gridUnit * 36
    padding: Kirigami.Units.largeSpacing * 1.5
    standardButtons: Kirigami.Dialog.Cancel
    function review(ids, selection, action) {
        plan = ({})
        replaceConsent.checked = false
        consent.checked = false
        operation = action
        request = dialog.backend.preview(ids, selection, action)
        open()
    }
    Connections {
        target: dialog.backend
        function onPlanReady(number, result) {
            if (number === dialog.request) dialog.plan = result
        }
    }
    customFooterActions: Kirigami.Action {
        text: dialog.remove ? "Uninstall" : dialog.replacing ? "Replace and install" : dialog.operation === "force" ? "Force install"
            : dialog.operation === "rebuild" ? "Rebuild" : "Apply changes"
        icon.name: dialog.remove ? "edit-delete" : "dialog-ok-apply"
        enabled: dialog.canApply
        onTriggered: {
            dialog.close()
            dialog.app.openLog()
            dialog.backend.confirmPlan(dialog.request, consent.checked, replaceConsent.checked)
        }
    }
    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing
        Controls.BusyIndicator {
            Layout.alignment: Qt.AlignHCenter
            running: !dialog.plan.error && !dialog.plan.rows
            visible: running
        }
        Controls.Label {
            Layout.fillWidth: true
            visible: !dialog.plan.error
            text: !dialog.plan.rows ? "Checking dependencies and packages…"
                : !dialog.plan.changes ? "Everything is up to date."
                : dialog.remove ? "Only the items marked Remove will be uninstalled. Detach updates a theme’s optional selection."
                : dialog.replacing ? "Some installed items conflict with this selection. Check the removals below. Shared and independently installed components are kept unless they conflict."
                : "Check the changes and publishers before continuing. Only install items from sources you trust."
            wrapMode: Text.Wrap
        }
        Kirigami.InlineMessage {
            Layout.fillWidth: true
            visible: !!dialog.plan.error
            type: Kirigami.MessageType.Error
            text: dialog.plan.error || ""
        }
        Info { label: "Install with pacman (administrator approval)"; entries: dialog.plan.pacman || [] }
        Info { label: "Build from the AUR"; entries: dialog.plan.aur || [] }
        Kirigami.InlineMessage {
            Layout.fillWidth: true
            visible: (dialog.plan.warnings || []).length > 0
            type: Kirigami.MessageType.Warning
            text: (dialog.plan.warnings || []).join("\n")
        }
        Controls.CheckBox {
            id: replaceConsent
            objectName: "confirmReplacement"
            Layout.fillWidth: true
            visible: dialog.replacing
            text: "I approve removal of the items marked Remove, including "
                  + (dialog.plan.replacements || []).join(", ") + "."
            contentItem: Controls.Label {
                leftPadding: replaceConsent.indicator.width + replaceConsent.spacing
                text: replaceConsent.text
                color: Kirigami.Theme.negativeTextColor
                font.weight: Font.DemiBold
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
            }
        }
        Controls.CheckBox {
            id: consent
            objectName: "confirmLayout"
            Layout.fillWidth: true
            visible: !!dialog.plan.confirmation
            text: dialog.plan.confirmation || ""
            contentItem: Controls.Label {
                leftPadding: consent.indicator.width + consent.spacing
                text: consent.text
                font.weight: Font.DemiBold
                textFormat: Text.PlainText
                wrapMode: Text.WordWrap
            }
        }
        Kirigami.Separator { visible: !!dialog.plan.rows; Layout.fillWidth: true }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            Repeater {
                model: dialog.plan.rows || []
                delegate: Controls.ItemDelegate {
                    id: row
                    required property var modelData
                    Layout.fillWidth: true
                    Accessible.name: modelData.name + " · " + modelData.action
                    readonly property bool inspectable: !dialog.remove && modelData.action !== "Remove"
                    hoverEnabled: inspectable
                    focusPolicy: inspectable ? Qt.StrongFocus : Qt.NoFocus
                    onClicked: if (inspectable) dialog.app.showScript(modelData.id)
                    contentItem: RowLayout {
                        spacing: Kirigami.Units.largeSpacing
                        Controls.Label {
                            text: row.modelData.action
                            Layout.preferredWidth: Kirigami.Units.gridUnit * 5.5
                            font.weight: Font.DemiBold
                            color: row.modelData.action === "Remove" ? Kirigami.Theme.negativeTextColor
                                : ["Update", "Rebuild"].includes(row.modelData.action) ? Kirigami.Theme.neutralTextColor
                                : Kirigami.Theme.textColor
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Controls.Label {
                                Layout.fillWidth: true
                                text: row.modelData.name
                                textFormat: Text.PlainText
                                wrapMode: Text.Wrap
                            }
                            Controls.Label {
                                Layout.fillWidth: true
                                text: [row.modelData.optional ? "Optional" : "", row.modelData.id, row.modelData.reason].filter(Boolean).join("  ·  ")
                                textFormat: Text.PlainText
                                font: Kirigami.Theme.smallFont
                                opacity: 0.75
                                wrapMode: Text.Wrap
                            }
                        }
                        Controls.Label {
                            text: row.modelData.installedVersion && row.modelData.action === "Update"
                                  ? row.modelData.installedVersion + " → " + row.modelData.version
                                  : row.modelData.version
                            textFormat: Text.PlainText
                            font: Kirigami.Theme.smallFont
                        }
                    }
                }
            }
        }
        Controls.Label {
            Layout.fillWidth: true
            text: "Select a change above to inspect its script or recipe."
            font: Kirigami.Theme.smallFont
            visible: !dialog.remove && !!dialog.plan.changes
            wrapMode: Text.WordWrap
        }
        Info { label: "Packages already installed"; entries: dialog.plan.present || [] }
    }
    component Info: ColumnLayout {
        required property string label
        required property var entries
        Layout.fillWidth: true
        visible: entries.length > 0
        spacing: 2
        Controls.Label { text: parent.label; font.weight: Font.DemiBold; Layout.fillWidth: true; wrapMode: Text.WordWrap }
        Controls.Label { text: parent.entries.join(", "); Layout.fillWidth: true; wrapMode: Text.Wrap }
    }
}

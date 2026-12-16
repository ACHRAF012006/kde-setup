pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import QtQuick.Dialogs as Dialogs
import org.kde.kirigami as Kirigami

Kirigami.Dialog {
    id: dialog
    objectName: "publishDialog"
    required property var app
    required property var backend
    title: "Publish to Setup Store"
    maximumWidth: Kirigami.Units.gridUnit * 40
    preferredWidth: Kirigami.Units.gridUnit * 38
    padding: Kirigami.Units.largeSpacing * 1.5
    standardButtons: Kirigami.Dialog.Cancel

    property var sources: []
    property var roles: ({})
    property var requirements: ({})
    property string preview: ""
    property var draft: ({})
    readonly property bool theme: kind.currentValue === "theme-pack"
    readonly property var candidates: dialog.backend.items.filter(i => !i.isPack && !i.removed && !i.invalid)
    readonly property var editable: dialog.backend.items.filter(i => i.isPack && !i.removed
        && i.source && i.source === dialog.backend.github.login)
    readonly property var requiredIds: Object.keys(roles).filter(id => roles[id] === 1)
    readonly property var optionalIds: Object.keys(roles).filter(id => roles[id] === 2)
    readonly property var values: ({
        kind: kind.currentValue || "",
        name: nameField.text, version: version.text, description: description.text,
        source_path: !theme && sources[source.currentIndex] ? sources[source.currentIndex].path : "",
        required: theme ? requiredIds.map(id => componentEdge(id)) : [],
        optional: theme ? optionalIds.map(id => componentEdge(id)) : [],
        preview: theme ? preview : ""
    })
    onValuesChanged: draft = ({})
    function componentEdge(id) {
        const spec = (requirements[id] || "").trim()
        return id + (/^[0-9]/.test(spec) ? "==" : "") + spec
    }
    function reloadSources() {
        if (!kind.currentValue) return
        sources = dialog.backend.sources(kind.currentValue)
        source.currentIndex = sources.length ? 0 : -1
        nameField.text = sources.length ? sources[0].name : ""
        description.text = ""
        version.text = ""
        preview = ""
        draft = ({})
    }
    function edit(item) {
        nameField.text = item?.name || ""
        description.text = item?.description || ""
        version.text = item?.version || ""
        const picks = {}
        for (const id of item?.requires || []) picks[id] = 1
        for (const id of item?.optional || []) picks[id] = 2
        roles = picks
        requirements = item?.constraints || {}
        preview = ""
    }
    function check() { draft = dialog.backend.checkDraft(values) }
    onOpened: {
        if (!dialog.backend.localCatalog) dialog.backend.checkGithub()
        if (!nameField.text) reloadSources()
    }
    customFooterActions: [
        Kirigami.Action {
            text: "Sign in"
            icon.name: "im-user"
            visible: !dialog.backend.localCatalog && !dialog.backend.github.ready && !dialog.backend.github.login
            onTriggered: dialog.backend.signIn()
        },
        Kirigami.Action {
            text: "Check again"
            icon.name: "view-refresh"
            visible: !dialog.backend.localCatalog && !dialog.backend.github.ready
            onTriggered: dialog.backend.checkGithub()
        },
        Kirigami.Action {
            text: "Check draft"
            icon.name: "checkmark"
            enabled: !dialog.backend.loading && dialog.backend.job === ""
            onTriggered: dialog.check()
        },
        Kirigami.Action {
            text: "Publish"
            icon.name: "cloud-upload"
            visible: !dialog.backend.localCatalog && dialog.backend.github.ready
            enabled: !dialog.backend.localCatalog && dialog.backend.github.ready && dialog.backend.job === "" && !!dialog.draft.id
            onTriggered: {
                const data = dialog.values
                dialog.close()
                dialog.app.openLog()
                if (dialog.theme)
                    dialog.backend.publishTheme(data.name, data.description, data.version, data.required, data.optional, data.preview)
                else
                    dialog.backend.publish(data.kind, data.source_path, data.name, data.description, data.version)
            }
        }
    ]

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing
        Kirigami.InlineMessage {
            Layout.fillWidth: true
            visible: true
            text: dialog.backend.localCatalog ? "Local preview. Check a draft without signing in or pushing to GitHub."
                                     : dialog.backend.github.message
            type: dialog.backend.localCatalog || dialog.backend.github.ready ? Kirigami.MessageType.Information : Kirigami.MessageType.Warning
        }
        RowLayout {
            Layout.fillWidth: true
            Controls.ComboBox {
                id: kind
                objectName: "publishKind"
                Layout.fillWidth: true
                model: dialog.backend.kinds
                textRole: "label"
                valueRole: "key"
                Accessible.name: "Publication type"
                onActivated: dialog.reloadSources()
            }
            Controls.ComboBox {
                visible: dialog.theme && dialog.editable.length > 0
                Layout.fillWidth: true
                textRole: "name"
                model: [{name: "New theme"}].concat(dialog.editable)
                Accessible.name: "Edit an existing release"
                onActivated: index => dialog.edit(dialog.editable[index - 1])
            }
            Controls.ComboBox {
                id: source
                visible: !dialog.theme
                Layout.fillWidth: true
                Layout.maximumWidth: Kirigami.Units.gridUnit * 19
                model: dialog.sources
                textRole: "label"
                enabled: dialog.sources.length > 0
                displayText: enabled ? currentText : "No local items found"
                Accessible.name: "Source on this computer"
                onActivated: nameField.text = dialog.sources[currentIndex].name
            }
            Controls.Button {
                visible: kind.currentValue === "wallpaper" || dialog.theme
                icon.name: "document-open"
                text: dialog.theme ? "Cover image…" : "Image…"
                onClicked: picker.open()
            }
        }
        Controls.Label {
            visible: dialog.theme && dialog.preview.length > 0
            Layout.fillWidth: true
            text: dialog.preview
            elide: Text.ElideMiddle
        }
        RowLayout {
            Layout.fillWidth: true
            Controls.TextField {
                id: nameField
                objectName: "publishName"
                Layout.fillWidth: true
                placeholderText: "Name"
                Accessible.name: placeholderText
            }
            Controls.TextField {
                id: version
                Layout.preferredWidth: Kirigami.Units.gridUnit * 9
                placeholderText: "Version • 1.0"
                Accessible.name: "Version"
            }
        }
        Controls.ScrollView {
            Layout.fillWidth: true
            Layout.preferredHeight: Kirigami.Units.gridUnit * 3.5
            Controls.TextArea {
                id: description
                placeholderText: "Describe the appearance and any additional steps"
                Accessible.name: "Description"
                wrapMode: Text.Wrap
            }
        }
        RowLayout {
            visible: dialog.theme
            Layout.fillWidth: true
            Kirigami.Heading {
                level: 4
                Layout.fillWidth: true
                text: dialog.requiredIds.length + " required   ·   " + dialog.optionalIds.length + " optional"
            }
            Kirigami.SearchField {
                id: query
                placeholderText: "Find a component"
                Layout.preferredWidth: Kirigami.Units.gridUnit * 15
            }
        }
        Controls.ScrollView {
            visible: dialog.theme
            Layout.fillWidth: true
            Layout.preferredHeight: Kirigami.Units.gridUnit * 13
            contentWidth: availableWidth
            clip: true
            ListView {
                id: choices
                objectName: "publishChoices"
                model: dialog.candidates.filter(i => (i.name + " " + i.id + " " + i.author).toLowerCase().includes(query.text.trim().toLowerCase()))
                delegate: RowLayout {
                    id: choice
                    required property var modelData
                    readonly property string key: modelData.id
                    width: choices.width - Kirigami.Units.largeSpacing * 1.7
                    height: Kirigami.Units.gridUnit * 2.6
                    Kirigami.Icon {
                        source: choice.modelData.icon
                        fallback: "package-x-generic"
                        implicitWidth: Kirigami.Units.iconSizes.smallMedium
                        implicitHeight: implicitWidth
                    }
                    ColumnLayout {
                        spacing: 0
                        Layout.fillWidth: true
                        Controls.Label {
                            Layout.fillWidth: true
                            text: choice.modelData.name
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                        }
                        Controls.Label {
                            Layout.fillWidth: true
                            font: Kirigami.Theme.smallFont
                            opacity: 0.72
                            text: choice.key + "   ·   " + choice.modelData.version
                            elide: Text.ElideRight
                        }
                    }
                    Controls.TextField {
                        visible: !!dialog.roles[choice.key]
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 6
                        placeholderText: ">=1.0"
                        text: dialog.requirements[choice.key] || ""
                        Accessible.name: "Version requirement for " + choice.modelData.name
                        Controls.ToolTip.visible: hovered
                        Controls.ToolTip.text: "Leave empty or use a range such as >=1.0,<2"
                        onTextEdited: dialog.requirements = Object.assign({}, dialog.requirements, {[choice.key]: text.trim()})
                    }
                    Controls.ComboBox {
                        model: ["Omit", "Required", "Optional"]
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 7
                        currentIndex: dialog.roles[choice.key] || 0
                        Accessible.name: choice.modelData.name
                        onActivated: index => dialog.roles = Object.assign({}, dialog.roles, {[choice.key]: index})
                    }
                }
                Kirigami.PlaceholderMessage {
                    anchors.centerIn: parent
                    visible: choices.count === 0
                    text: "No matching components"
                    icon.name: "edit-find"
                }
            }
        }
        Kirigami.InlineMessage {
            Layout.fillWidth: true
            visible: !!dialog.draft.error || !!dialog.draft.id
            type: dialog.draft.error ? Kirigami.MessageType.Error : Kirigami.MessageType.Positive
            text: dialog.draft.error || ("Validated " + (dialog.draft.id || ""))
            actions: Kirigami.Action {
                visible: !!dialog.draft.id
                text: "View metadata"
                icon.name: "text-plain"
                onTriggered: manifest.open()
            }
        }
    }
    Dialogs.FileDialog {
        id: picker
        title: dialog.theme ? "Choose a theme preview" : "Choose a wallpaper"
        nameFilters: dialog.theme ? ["Images (*.png *.jpg *.jpeg *.webp)"] : ["Images (*.png *.jpg *.jpeg *.webp *.avif)"]
        onAccepted: {
            const path = decodeURIComponent(selectedFile.toString().replace("file://", ""))
            if (dialog.theme) {
                dialog.preview = path
                return
            }
            const base = path.split("/").pop()
            dialog.sources = [{label: base, path: path, name: base.replace(/\.[^.]+$/, "")}].concat(dialog.sources)
            source.currentIndex = 0
            nameField.text = dialog.sources[0].name
        }
    }
    Kirigami.Dialog {
        id: manifest
        title: "Generated store.json"
        preferredWidth: Kirigami.Units.gridUnit * 32
        preferredHeight: Kirigami.Units.gridUnit * 22
        standardButtons: Kirigami.Dialog.Close
        Controls.ScrollView {
            Controls.TextArea {
                readOnly: true
                text: dialog.draft.manifest || ""
                font.family: "monospace"
                wrapMode: Text.WrapAnywhere
                background: null
            }
        }
    }
}

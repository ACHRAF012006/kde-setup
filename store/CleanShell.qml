pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

ColumnLayout {
    id: editor
    required property var app
    required property var shell
    required property var activeRoles
    required property bool ready
    required property bool wide
    property var draft: activeRoles
    onActiveRolesChanged: draft = activeRoles
    spacing: Kirigami.Units.largeSpacing

    Kirigami.Heading { level: 2; text: "Clean Shell" }
    GridLayout {
        Layout.fillWidth: true
        columns: editor.wide ? 2 : 1
        columnSpacing: Kirigami.Units.largeSpacing
        ColumnLayout {
            Layout.fillWidth: true
            Layout.preferredWidth: 340
            Image {
                visible: !play.checked
                Layout.fillWidth: true
                Layout.preferredHeight: width * 420 / 824
                source: editor.shell?.previews?.[0]?.url || Qt.resolvedUrl("../items/theme/clean-shell/preview.png")
                fillMode: Image.PreserveAspectFit
                asynchronous: true
            }
            ListModel {
                id: windows
                ListElement { caption: "Home — Dolphin"; icon: "system-file-manager"; minimized: false }
                ListElement { caption: "Setup Store"; icon: "preferences-desktop-theme"; minimized: false }
                ListElement { caption: "Notes — Kate"; icon: "accessories-text-editor"; minimized: true }
            }
            Loader {
                id: sample
                objectName: "switcherPreview"
                Layout.fillWidth: true
                readonly property var windowList: item
                Layout.preferredHeight: windowList?.implicitHeight || 180
                visible: active
                active: play.checked
                Component.onCompleted: setSource(Qt.resolvedUrl("../items/theme/clean-shell/switcher/contents/ui/WindowList.qml"), {model: windows})
                Timer {
                    interval: 1350
                    repeat: true
                    running: sample.visible && !!sample.item
                    onTriggered: sample.windowList.currentIndex = (sample.windowList.currentIndex + 1) % windows.count
                }
            }
            QQC2.Button {
                id: play
                objectName: "previewSwitcher"
                checkable: true
                icon.name: checked ? "media-playback-stop" : "media-playback-start"
                text: checked ? "Show panel preview" : "Preview Alt+Tab"
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            Layout.preferredWidth: 280
            QQC2.Label {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                text: editor.shell?.installed
                    ? "Turn off a style to restore your previous choice or the Plasma default. Panel positions stay unchanged."
                    : "Install Clean Shell to choose where to use it. Installing it separately keeps your current styles."
            }
            Repeater {
                model: editor.shell?.installed ? [
                    {key: "style", label: "Plasma style and panels"},
                    {key: "switcher", label: "Task switcher (Alt+Tab)"},
                    {key: "alternative", label: "Alternative task switcher"}
                ] : []
                QQC2.Switch {
                    required property var modelData
                    objectName: "shell-" + modelData.key
                    text: modelData.label
                    checked: !!editor.draft[modelData.key]
                    enabled: editor.ready
                    onClicked: {
                        const next = Object.assign({}, editor.draft)
                        next[modelData.key] = checked
                        editor.draft = next
                    }
                }
            }
            Flow {
                Layout.fillWidth: true
                Layout.preferredHeight: implicitHeight
                spacing: Kirigami.Units.smallSpacing
                QQC2.Button {
                    objectName: "applyShell"
                    visible: !!editor.shell?.installed
                    enabled: editor.ready && Object.keys(editor.draft).some(k => editor.draft[k] !== editor.activeRoles[k])
                    text: "Apply styles"
                    icon.name: "dialog-ok-apply"
                    onClicked: {
                        const changes = {}
                        for (const key of Object.keys(editor.draft))
                            if (editor.draft[key] !== editor.activeRoles[key]) changes[key] = editor.draft[key]
                        editor.app.applyDesktop(editor.shell.id, changes)
                    }
                }
                QQC2.Button {
                    enabled: editor.ready
                    text: editor.shell?.installed ? "Remove Clean Shell" : "Install Clean Shell"
                    icon.name: editor.shell?.installed ? "edit-delete" : "download"
                    onClicked: editor.shell.installed ? editor.app.startUninstall(editor.shell) : editor.app.startInstall(editor.shell)
                }
            }
        }
    }
}

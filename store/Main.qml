import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

Kirigami.ApplicationWindow {
    id: root
    title: "Setup Store"
    width: 1100
    height: 720
    minimumWidth: 640
    minimumHeight: 420

    property string filter: "all"          // all | installed | updates | <category key>
    property string search: ""
    property var selected: null            // item shown in the details dialog
    property string logText: ""

    readonly property var shownItems: store.items.filter(function (i) {
        if (filter === "installed" && !i.installed) return false;
        if (filter === "updates" && !i.updateAvailable) return false;
        if (filter !== "all" && filter !== "installed" && filter !== "updates" && i.category !== filter) return false;
        if (search.length === 0) return true;
        const q = search.toLowerCase();
        return i.name.toLowerCase().indexOf(q) !== -1 || i.description.toLowerCase().indexOf(q) !== -1
            || i.branch.toLowerCase().indexOf(q) !== -1;
    })
    readonly property int updateCount: store.items.filter(i => i.updateAvailable).length
    readonly property int installedCount: store.items.filter(i => i.installed).length

    function countIn(key) { return store.items.filter(i => i.category === key).length; }
    function itemFor(branch) { return store.items.find(i => i.branch === branch) || null; }
    function openDetails(item) { selected = item; detailsDialog.open(); }
    function startInstall(item) { logText = ""; logDialog.open(); store.install(item.branch); }
    function startUninstall(item) { logText = ""; logDialog.open(); store.uninstall(item.branch); }

    Connections {
        target: store
        function onLogLine(line) { root.logText += line + "\n"; }
        function onErrorOccurred(msg) { errorBanner.text = msg; errorBanner.visible = true; }
        function onItemsChanged() { if (root.selected) root.selected = root.itemFor(root.selected.branch); }
        function onScriptLoaded(branch, text) { scriptDialog.text = text; }
    }

    pageStack.initialPage: Kirigami.Page {
        title: "Setup Store"
        padding: 0

        actions: [
            Kirigami.Action {
                icon.name: "view-refresh"
                text: "Refresh"
                enabled: !store.loading
                onTriggered: store.refresh()
            },
            Kirigami.Action {
                icon.name: "internet-services"
                text: "Repository"
                onTriggered: Qt.openUrlExternally("https://github.com/" + store.repo)
            }
        ]

        RowLayout {
            anchors.fill: parent
            spacing: 0

            // ------------------------------------------------ sidebar
            Rectangle {
                Layout.fillHeight: true
                Layout.preferredWidth: Kirigami.Units.gridUnit * 13
                color: Kirigami.Theme.backgroundColor
                Kirigami.Theme.colorSet: Kirigami.Theme.View

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: Kirigami.Units.smallSpacing
                    spacing: 2

                    Kirigami.SearchField {
                        Layout.fillWidth: true
                        Layout.margins: Kirigami.Units.smallSpacing
                        onTextChanged: root.search = text
                    }

                    SideEntry { key: "all"; label: "All"; iconName: "view-list-icons"; count: store.items.length }

                    Kirigami.ListSectionHeader { text: "Categories"; Layout.fillWidth: true }
                    Repeater {
                        model: store.categories.filter(c => root.countIn(c.key) > 0)
                        delegate: SideEntry {
                            required property var modelData
                            key: modelData.key; label: modelData.label; iconName: modelData.icon
                            count: root.countIn(modelData.key)
                        }
                    }

                    Kirigami.ListSectionHeader { text: "Library"; Layout.fillWidth: true }
                    SideEntry { key: "installed"; label: "Installed"; iconName: "checkmark"; count: root.installedCount }
                    SideEntry { key: "updates"; label: "Updates"; iconName: "update-none"; count: root.updateCount; highlightCount: root.updateCount > 0 }

                    Item { Layout.fillHeight: true }

                    QQC2.Label {
                        Layout.fillWidth: true
                        Layout.margins: Kirigami.Units.smallSpacing
                        text: store.repo
                        opacity: 0.6
                        font: Kirigami.Theme.smallFont
                        elide: Text.ElideMiddle
                    }
                }
            }
            Kirigami.Separator { Layout.fillHeight: true }

            // ------------------------------------------------ content
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                Kirigami.InlineMessage {
                    id: errorBanner
                    Layout.fillWidth: true
                    Layout.margins: Kirigami.Units.smallSpacing
                    type: Kirigami.MessageType.Error
                    showCloseButton: true
                    visible: false
                }

                Kirigami.InlineMessage {
                    Layout.fillWidth: true
                    Layout.margins: Kirigami.Units.smallSpacing
                    visible: store.job !== "" && !logDialog.visible
                    type: Kirigami.MessageType.Information
                    text: "Installing " + store.job + "…"
                    actions: Kirigami.Action { text: "Show log"; icon.name: "view-list-text"; onTriggered: logDialog.open() }
                }

                QQC2.ScrollView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    GridView {
                        id: grid
                        clip: true
                        model: root.shownItems
                        readonly property int columns: Math.max(1, Math.floor(width / (Kirigami.Units.gridUnit * 17)))
                        cellWidth: Math.floor(width / columns)
                        cellHeight: Kirigami.Units.gridUnit * 9
                        topMargin: Kirigami.Units.largeSpacing
                        leftMargin: 0

                        delegate: Item {
                            id: cell
                            required property var modelData
                            width: grid.cellWidth
                            height: grid.cellHeight

                            ItemCard {
                                anchors.fill: parent
                                anchors.margins: Kirigami.Units.largeSpacing / 1.5
                                item: cell.modelData
                            }
                        }
                    }
                }

                Kirigami.PlaceholderMessage {
                    Layout.alignment: Qt.AlignCenter
                    Layout.bottomMargin: parent.height / 3
                    visible: root.shownItems.length === 0
                    icon.name: store.loading ? "view-refresh" : "edit-none"
                    text: store.loading ? "Scanning the store…"
                         : root.filter === "updates" ? "Everything is up to date"
                         : root.search ? "Nothing matches “" + root.search + "”" : "Nothing here yet"
                }
            }
        }
    }

    // ---------------------------------------------------- components
    component SideEntry: QQC2.ItemDelegate {
        id: entry
        readonly property var app: QQC2.ApplicationWindow.window
        property string key
        property string label
        property string iconName
        property int count
        property bool highlightCount: false
        Layout.fillWidth: true
        highlighted: app.filter === key
        onClicked: app.filter = key
        contentItem: RowLayout {
            spacing: Kirigami.Units.smallSpacing
            Kirigami.Icon { source: entry.iconName; implicitWidth: Kirigami.Units.iconSizes.smallMedium; implicitHeight: implicitWidth }
            QQC2.Label { text: entry.label; Layout.fillWidth: true; elide: Text.ElideRight }
            QQC2.Label {
                text: entry.count
                visible: entry.count > 0
                opacity: entry.highlightCount ? 1 : 0.6
                color: entry.highlightCount ? Kirigami.Theme.highlightColor : Kirigami.Theme.textColor
                font.bold: entry.highlightCount
            }
        }
    }

    component ActionButton: QQC2.Button {
        readonly property var app: QQC2.ApplicationWindow.window
        property var item
        readonly property bool working: store.job === (item ? item.branch : "")
        enabled: item && store.job === ""
        icon.name: working ? "" : item.updateAvailable ? "update-none" : item.installed ? "edit-delete" : "download"
        text: working ? "Working…" : item.updateAvailable ? "Update" : item.installed ? "Uninstall" : "Install"
        onClicked: item.installed && !item.updateAvailable ? app.startUninstall(item) : app.startInstall(item)
    }

    component ItemCard: Kirigami.AbstractCard {
        id: card
        readonly property var app: QQC2.ApplicationWindow.window
        property var item
        showClickFeedback: true
        onClicked: app.openDetails(item)

        contentItem: RowLayout {
            spacing: Kirigami.Units.largeSpacing

            Kirigami.Icon {
                Layout.alignment: Qt.AlignTop
                source: card.item.icon
                implicitWidth: Kirigami.Units.iconSizes.large
                implicitHeight: implicitWidth
                fallback: "package-x-generic"
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 2
                RowLayout {
                    Kirigami.Heading { level: 4; text: card.item.name; Layout.fillWidth: true; elide: Text.ElideRight }
                    Kirigami.Icon {
                        visible: card.item.installed
                        source: card.item.updateAvailable ? "update-none" : "checkmark"
                        color: card.item.updateAvailable ? Kirigami.Theme.neutralTextColor : Kirigami.Theme.positiveTextColor
                        implicitWidth: Kirigami.Units.iconSizes.small; implicitHeight: implicitWidth
                    }
                }
                QQC2.Label {
                    text: card.item.categoryLabel + (card.item.version ? "  ·  " + card.item.version : "")
                    opacity: 0.6
                    font: Kirigami.Theme.smallFont
                }
                QQC2.Label {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    text: card.item.description
                    wrapMode: Text.WordWrap
                    elide: Text.ElideRight
                    maximumLineCount: 2
                    opacity: 0.85
                }
                ActionButton { item: card.item; Layout.alignment: Qt.AlignRight }
            }
        }
    }

    // ---------------------------------------------------- dialogs
    Kirigami.Dialog {
        id: detailsDialog
        title: root.selected ? root.selected.name : ""
        preferredWidth: Kirigami.Units.gridUnit * 30
        padding: Kirigami.Units.largeSpacing * 2
        standardButtons: Kirigami.Dialog.NoButton

        readonly property var it: root.selected || ({ branch: "", sha: "", homepage: "", installed: false, updateAvailable: false })

        customFooterActions: [
            Kirigami.Action {
                text: "Install script"; icon.name: "text-x-script"
                onTriggered: { scriptDialog.text = "Loading…"; scriptDialog.open(); store.loadScript(detailsDialog.it.branch, detailsDialog.it.sha); }
            },
            Kirigami.Action {
                text: "Website"; icon.name: "internet-services"
                visible: detailsDialog.it.homepage !== ""
                onTriggered: Qt.openUrlExternally(detailsDialog.it.homepage)
            },
            Kirigami.Action {
                text: "Uninstall"; icon.name: "edit-delete"
                visible: detailsDialog.it.installed && detailsDialog.it.updateAvailable
                enabled: store.job === ""
                onTriggered: root.startUninstall(detailsDialog.it)
            },
            Kirigami.Action {
                readonly property var it: detailsDialog.it
                text: it.updateAvailable ? "Update" : it.installed ? "Uninstall" : "Install"
                icon.name: it.updateAvailable ? "update-none" : it.installed ? "edit-delete" : "download"
                enabled: store.job === ""
                onTriggered: it.installed && !it.updateAvailable ? root.startUninstall(it) : root.startInstall(it)
            }
        ]

        ColumnLayout {
            spacing: Kirigami.Units.largeSpacing
            visible: root.selected !== null

            RowLayout {
                spacing: Kirigami.Units.largeSpacing
                Kirigami.Icon {
                    source: root.selected ? root.selected.icon : ""
                    fallback: "package-x-generic"
                    implicitWidth: Kirigami.Units.iconSizes.huge; implicitHeight: implicitWidth
                }
                ColumnLayout {
                    Kirigami.Heading { text: root.selected ? root.selected.name : ""; level: 2 }
                    QQC2.Label {
                        opacity: 0.7
                        text: root.selected ? [root.selected.categoryLabel,
                                                root.selected.version ? "v" + root.selected.version : "",
                                                root.selected.author ? "by " + root.selected.author : "",
                                                root.selected.license].filter(s => s).join("  ·  ") : ""
                    }
                    QQC2.Label {
                        visible: root.selected && root.selected.installed
                        text: root.selected && root.selected.updateAvailable ? "Update available" : "Installed"
                        color: root.selected && root.selected.updateAvailable ? Kirigami.Theme.neutralTextColor : Kirigami.Theme.positiveTextColor
                    }
                }
            }

            QQC2.Label {
                Layout.fillWidth: true
                Layout.preferredWidth: Kirigami.Units.gridUnit * 26
                text: root.selected ? root.selected.description : ""
                wrapMode: Text.WordWrap
            }

            Image {
                Layout.fillWidth: true
                Layout.preferredHeight: status === Image.Ready ? width * sourceSize.height / Math.max(1, sourceSize.width) : 0
                visible: source != ""
                source: root.selected ? root.selected.screenshot : ""
                fillMode: Image.PreserveAspectFit
            }

            Kirigami.FormLayout {
                Layout.fillWidth: true
                QQC2.Label {
                    Kirigami.FormData.label: "Also installs:"
                    Layout.maximumWidth: Kirigami.Units.gridUnit * 18
                    visible: root.selected && root.selected.requires.length > 0
                    text: root.selected ? root.selected.requires.map(b => { const d = root.itemFor(b); return d ? d.name : b; }).join(", ") : ""
                    wrapMode: Text.WordWrap
                }
                QQC2.Label {
                    Kirigami.FormData.label: "Packages:"
                    Layout.maximumWidth: Kirigami.Units.gridUnit * 18
                    visible: root.selected && (root.selected.pacman.length + root.selected.aur.length) > 0
                    text: root.selected ? root.selected.pacman.concat(root.selected.aur.map(a => a + " (AUR)")).join(", ") : ""
                    wrapMode: Text.WordWrap
                }
                QQC2.Label {
                    Kirigami.FormData.label: "Branch:"
                    text: root.selected ? root.selected.branch : ""
                    font.family: "monospace"
                }
            }
        }
    }

    Kirigami.Dialog {
        id: logDialog
        title: store.job ? "Installing…" : "Done"
        preferredWidth: Kirigami.Units.gridUnit * 36
        preferredHeight: Kirigami.Units.gridUnit * 24
        standardButtons: store.job ? Kirigami.Dialog.NoButton : Kirigami.Dialog.Close

        QQC2.ScrollView {
            id: logScroll
            QQC2.TextArea {
                readOnly: true
                text: root.logText
                font.family: "monospace"
                wrapMode: Text.WrapAnywhere
                background: null
                onTextChanged: cursorPosition = length
            }
        }
    }

    Kirigami.Dialog {
        id: scriptDialog
        property string text: ""
        title: "install.sh"
        preferredWidth: Kirigami.Units.gridUnit * 40
        preferredHeight: Kirigami.Units.gridUnit * 28
        standardButtons: Kirigami.Dialog.Close
        QQC2.ScrollView {
            QQC2.TextArea {
                readOnly: true
                text: scriptDialog.text
                font.family: "monospace"
                background: null
            }
        }
    }
}

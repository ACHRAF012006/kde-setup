import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import QtQuick.Dialogs as Dialogs
import org.kde.kirigami as Kirigami

Kirigami.ApplicationWindow {
    id: root
    title: "Setup Store"
    onActiveChanged: if (active && store) store.readWallpaperColors()
    width: 1100
    height: 720
    minimumWidth: 640
    minimumHeight: 420

    property string filter: "all"          // all | installed | updates | community | <category key>
    property string search: ""
    property var selected: null            // item shown in the details dialog
    property string logText: ""
    property string jobResult: ""
    property bool manualAppCheck: false

    property string publisherFilter: ""
    property bool compatibleOnly: false
    property string sortOrder: "featured"
    property string themeId: "theme/clean-desktop"
    readonly property var themes: store.items.filter(i => i.kind === "theme-pack" && !i.removed)

    readonly property var publishers: [{label: "All publishers", value: ""}, {label: "Main catalog", value: "main"}]
        .concat([...new Set(store.items.map(item => item.source).filter(Boolean))].sort()
            .map(source => ({label: source, value: "user/" + source})))

    readonly property var shownItems: store.items.filter(function (i) {
        if (filter === "themes") return i.kind === "theme-pack" && !i.removed
        if (filter === "installed" && !i.installed) return false
        if (filter === "updates" && !i.updateAvailable) return false
        if (filter === "community" && !i.community) return false
        if (filter === "appearance" && (!canCustomize(i) || i.id === "theme/clean-shell" || i.id === "theme/clean-desktop")) return false
        if (["all", "installed", "updates", "community", "appearance"].indexOf(filter) === -1
            && (i.category !== filter || i.kind === "theme-pack")) return false
        if (filter !== "appearance" && publisherFilter && publisherFilter !== (i.source ? "user/" + i.source : "main")) return false
        if (filter !== "appearance" && compatibleOnly && !supported(i)) return false
        const haystack = [i.name, i.description, i.path, i.author, i.source, i.categoryLabel].join(" ").toLowerCase()
        return search.toLowerCase().trim().split(/\s+/).every(word => haystack.includes(word))
    }).sort((left, right) => {
        if (filter === "appearance") {
            const weight = item => item.path === "app/dashboard" ? 2 : item.path === "theme/notch-login" ? 1 : 0
            if (weight(left) !== weight(right)) return weight(right) - weight(left)
        }
        const byName = left.name.localeCompare(right.name)
        if (sortOrder === "featured" && filter === "all" && !search.trim() && !publisherFilter) {
            const media = entry => Number(!!entry.screenshot) + Number(!!loginPreviewOption(entry))
            return media(right) - media(left) || byName
        }
        if (sortOrder === "updates")
            return Number(right.updateAvailable) - Number(left.updateAvailable) || byName
        if (sortOrder === "installed")
            return Number(right.installed) - Number(left.installed) || byName
        return byName
    })
    readonly property var featuredItem: filter === "all" && sortOrder === "featured"
        && !search.trim() && !publisherFilter
        ? (themes[0] || shownItems.find(item => !!item.screenshot && !!loginPreviewOption(item))) : null
    readonly property var catalogRows: featuredItem ? shownItems.filter(item => item.id !== featuredItem.id) : shownItems
    readonly property bool galleryView: filter === "all" && sortOrder === "featured" && !search.trim() && !publisherFilter
    readonly property bool darkSurfaces: Kirigami.Theme.backgroundColor.r + Kirigami.Theme.backgroundColor.g
        + Kirigami.Theme.backgroundColor.b < 1.5
    readonly property color imageOutline: darkSurfaces ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.10)
    readonly property int updateCount: store.items.filter(i => i.updateAvailable).length
    readonly property int installedCount: store.items.filter(i => i.installed).length
    readonly property int communityCount: store.items.filter(i => i.community).length

    function activeSection() {
        if (filter === "all") return "Discover"
        if (filter === "themes") return "Themes"
        if (filter === "installed") return "Installed"
        if (filter === "updates") return "Updates"
        if (filter === "community") return "Community"
        if (filter === "appearance") return "Customize desktop"
        const category = store.categories.find(entry => entry.key === filter)
        return category ? category.label : "Discover"
    }
    function clearFilters() {
        searchBox.clear()
        publisherFilter = ""
        compatibleOnly = false
    }
    function countIn(key) { return store.items.filter(i => i.category === key && i.kind !== "theme-pack").length; }
    function itemFor(id) { return store.items.find(i => i.id === id) || null; }
    function openDetails(item) {
        if (!item) return
        if (item.kind === "theme-pack" && !item.removed) {
            themeId = item.id
            filter = "themes"
            return
        }
        selected = item
        detailsDialog.open()
    }
    function showScript(id) {
        scriptDialog.text = "Loading…"
        scriptDialog.open()
        store.loadScript(id)
    }
    function applyDesktop(id, settings) {
        logText = ""
        logDialog.open()
        store.applyCustom(id, settings)
    }
    function installTheme(id, plan, settings) {
        logText = ""
        logDialog.open()
        store.installTheme(id, plan.optional, settings, plan.token)
    }
    function missingHardware(item) {
        return (item.hardware || []).filter(h => !store.hardware[h])
    }
    function supported(item) { return missingHardware(item).length === 0 }
    function forceInstall(item) { reviewDialog.review(item, "force") }
    function canReapplyWifi(item) { return item.installed && item.path === "app/fix-laptop-wifi-5ghz" }
    function reapplyWifi(item) { logText = ""; logDialog.open(); store.reapplyWifi(item.id); }
    function startInstall(item) {
        if (item.kind === "theme-pack") openDetails(item)
        else reviewDialog.review(item, "install")
    }
    function startUninstall(item) { reviewDialog.review(item, "remove") }
    function canCustomize(item) {
        return !!item && item.installed && (item.kind === "theme-pack" && !item.removed
            || item.id === "theme/clean-shell" || item.path === "ks/on-demand-desktops" || (item.customize || []).length > 0)
    }
    function appearanceValues(item) {
        const saved = store.customValues(item.id)
        const values = {}
        for (const option of item.customize || [])
            values[option.key] = saved[option.key] !== undefined ? saved[option.key] : (option.default ?? "")
        if (item.id === "theme/clean" && store.desktop.clean)
            values.variant = store.desktop.dark ? "dark" : "light"
        if (item.path === "app/dashboard" && saved.quietVolume === true && saved.volumeSound === undefined
                && values.volumeSound !== undefined) values.volumeSound = "mute"
        return values
    }
    function loginPreviewOption(item) {
        return item.path === "theme/notch-login"
            ? (item.customize || []).find(option => option.preview === "loginAnimation") : undefined
    }
    function openAppearance(item) {
        if (item.id === "theme/clean-shell") {
            openDetails(itemFor("theme/clean-desktop"))
            Qt.callLater(() => themesPage.item?.showShell())
            return
        }
        if (item.kind === "theme-pack") {
            openDetails(item)
            return
        }
        if (item.path === "ks/on-demand-desktops") {
            desktopsDialog.open()
            return
        }
        appearanceDialog.load(item)
        appearanceDialog.open()
    }

    Kirigami.Dialog {
        id: desktopsDialog
        title: "Customize On-demand Desktops"
        preferredWidth: Kirigami.Units.gridUnit * 30
        padding: Kirigami.Units.largeSpacing * 2
        standardButtons: Kirigami.Dialog.Close
        ColumnLayout {
            spacing: Kirigami.Units.largeSpacing
            QQC2.Label {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                text: "Ctrl+Meta+Right creates a desktop at the end of the row. Leave an empty desktop to remove it, or rename it to keep it."
            }
            Repeater {
                model: ["widget/workspace-counter", "fx/seamless-slide", "app/dashboard"]
                delegate: RowLayout {
                    required property string modelData
                    readonly property var entry: {
                        const community = root.itemFor("@mili-fid/" + modelData)
                        return community && community.installed ? community : root.itemFor(modelData)
                    }
                    Layout.fillWidth: true
                    visible: !!entry
                    QQC2.Label {
                        Layout.fillWidth: true
                        text: parent.entry ? parent.entry.name : ""
                    }
                    QQC2.Button {
                        readonly property var app: parent.entry
                        enabled: !!app && store.job === ""
                        text: !app || !app.installed ? "Install…" : app.updateAvailable ? "Update…" : "Customize…"
                        onClicked: {
                            desktopsDialog.close()
                            if (app.installed && !app.updateAvailable) root.openAppearance(app)
                            else root.startInstall(app)
                        }
                    }
                }
            }
        }
    }
    // everything in the current view that isn't installed yet or has an update
    readonly property var pendingItems: shownItems.filter(i => i.kind !== "theme-pack" && (!i.installed || i.updateAvailable))

    Connections {
        target: store
        function onStateChanged() { if (store.job) root.jobResult = "" }
        function onJobFinished(label, ok) {
            root.jobResult = ok ? "Completed" : "Action failed"
            if (ok && !logDialog.visible) root.showPassiveNotification(root.jobResult)
        }
        function onLogLine(line) { root.logText += line + "\n"; }
        function onErrorOccurred(msg) { errorBanner.text = msg; errorBanner.visible = true; }
        function onItemsChanged() { if (root.selected) root.selected = root.itemFor(root.selected.id); }
        function onScriptLoaded(id, text) { scriptDialog.text = text; }
        function onRestartReady() { restartTimer.start(); }
        function onAppUpdateChanged() {
            if (root.manualAppCheck && !store.appUpdate.checking) {
                root.manualAppCheck = false;
                if (!store.appUpdate.available) root.showPassiveNotification(store.appUpdate.message);
            }
        }
    }

    function startSelfUpdate() { logText = ""; logDialog.open(); store.selfUpdate(); }

    Shortcut { sequences: [StandardKey.Find]; onActivated: searchBox.forceActiveFocus() }

    Timer { id: restartTimer; interval: 1500; onTriggered: store.restart() }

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
                icon.name: "download"
                visible: root.filter !== "themes"
                text: root.pendingItems.length ? "Download all (" + root.pendingItems.length + ")" : "Download all"
                tooltip: "Choose one publisher to install or update its items"
                enabled: store.job === "" && !store.loading && root.pendingItems.length > 0
                onTriggered: downloadAllDialog.open()
            },
            Kirigami.Action {
                icon.name: "cloud-upload"
                text: "Publish"
                visible: !store.localCatalog
                onTriggered: publishDialog.open()
            },
            Kirigami.Action {
                visible: !store.localCatalog
                icon.name: store.appUpdate.available ? "update-high" : "system-software-update"
                text: store.appUpdate.available ? "Update app" : "Check for app update"
                tooltip: store.appUpdate.message || ("Setup Store " + store.appUpdate.current)
                displayHint: store.appUpdate.available ? Kirigami.DisplayHint.KeepVisible : Kirigami.DisplayHint.AlwaysHide
                enabled: store.job === "" && !store.appUpdate.checking
                onTriggered: {
                    if (store.appUpdate.available) root.startSelfUpdate()
                    else {
                        root.manualAppCheck = true
                        store.checkAppUpdate()
                    }
                }
            },
            Kirigami.Action {
                icon.name: "internet-services"
                text: "Repository"
                visible: !store.localCatalog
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

                QQC2.ScrollView {
                    id: navScroll
                    anchors.fill: parent
                    anchors.margins: Kirigami.Units.smallSpacing
                    contentWidth: availableWidth
                    QQC2.ScrollBar.horizontal.policy: QQC2.ScrollBar.AlwaysOff
                    ColumnLayout {
                        width: navScroll.availableWidth
                        spacing: 2

                        Kirigami.SearchField {
                            id: searchBox
                            placeholderText: "Search items"
                            Accessible.name: "Search items"
                            Layout.fillWidth: true
                            Layout.margins: Kirigami.Units.smallSpacing
                            onTextChanged: {
                                root.search = text
                                if (text && root.filter === "themes") root.filter = "all"
                            }
                        }

                        SideEntry { key: "all"; label: "Discover"; iconName: "view-list-icons"; count: store.items.length }
                        SideEntry { key: "themes"; objectName: "themesTab"; label: "Themes"; iconName: "preferences-desktop-theme-global"; count: root.themes.length }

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
                        SideEntry { key: "appearance"; label: "Customize"; iconName: "preferences-desktop-theme"; count: store.items.filter(root.canCustomize).length }
                        SideEntry { key: "installed"; label: "Installed"; iconName: "checkmark"; count: root.installedCount }
                        SideEntry { key: "updates"; label: "Updates"; iconName: "update-none"; count: root.updateCount; highlightCount: root.updateCount > 0 }
                        SideEntry { key: "community"; label: "Community"; iconName: "system-users"; count: root.communityCount; visible: root.communityCount > 0 }

                        QQC2.Label {
                            Layout.fillWidth: true
                            Layout.margins: Kirigami.Units.smallSpacing
                            text: (store.localCatalog ? "Local catalog" : store.repo) + (store.appUpdate.current ? "  ·  " + store.appUpdate.current : "")
                            opacity: 0.6
                            font: Kirigami.Theme.smallFont
                            elide: Text.ElideMiddle
                        }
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
                    visible: store.appUpdate.available && store.job !== "self-update"
                    type: Kirigami.MessageType.Positive
                    text: "A new version of Setup Store is available. " + store.appUpdate.message
                    actions: Kirigami.Action {
                        text: "Update and restart"; icon.name: "update-high"
                        enabled: store.job === ""
                        onTriggered: root.startSelfUpdate()
                    }
                }

                Kirigami.InlineMessage {
                    Layout.fillWidth: true
                    Layout.margins: Kirigami.Units.smallSpacing
                    visible: !store.appUpdate.available && !store.appUpdate.checking && store.appUpdate.message !== ""
                             && store.appUpdate.message !== "Setup Store is up to date." && store.job === ""
                    type: Kirigami.MessageType.Warning
                    text: store.appUpdate.message
                    showCloseButton: true
                }

                Kirigami.InlineMessage {
                    Layout.fillWidth: true
                    Layout.margins: Kirigami.Units.smallSpacing
                    visible: store.job !== "" && !logDialog.visible
                    type: Kirigami.MessageType.Information
                    text: (store.job === "publish" ? "Publishing" : store.job === "all" ? "Downloading everything" : store.job === "self-update" ? "Updating Setup Store" : "Working on " + store.job) + "…"
                    actions: Kirigami.Action { text: "Show log"; icon.name: "view-list-text"; onTriggered: logDialog.open() }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.margins: Kirigami.Units.largeSpacing
                    spacing: Kirigami.Units.smallSpacing

                    RowLayout {
                        Layout.fillWidth: true
                        Kirigami.Heading { text: root.activeSection(); level: 1; Layout.fillWidth: true }
                        QQC2.Label {
                            visible: root.filter !== "themes"
                            text: root.shownItems.length === 1 ? "1 item" : root.shownItems.length + " items"
                            opacity: 0.8
                        }
                        QQC2.ComboBox {
                            visible: root.filter === "themes" && root.themes.length > 1
                            model: root.themes
                            textRole: "name"
                            valueRole: "id"
                            currentIndex: Math.max(0, root.themes.findIndex(t => t.id === root.themeId))
                            onActivated: root.themeId = currentValue
                        }
                    }
                    QQC2.Button {
                        objectName: "openCleanDesktop"
                        visible: root.filter === "appearance" && !!root.itemFor("theme/clean-desktop")
                        text: "Customize Clean Desktop"
                        icon.name: "preferences-desktop-theme-global"
                        onClicked: root.openDetails(root.itemFor("theme/clean-desktop"))
                    }
                    WallpaperColors {
                        objectName: "desktopColorControl"
                        visible: root.filter === "appearance"
                        catalog: store
                    }
                    Flow {
                        Layout.fillWidth: true
                        Layout.preferredHeight: implicitHeight
                        spacing: Kirigami.Units.smallSpacing
                        visible: root.filter !== "appearance" && root.filter !== "themes"
                        QQC2.ComboBox {
                            model: root.publishers
                            textRole: "label"
                            valueRole: "value"
                            currentIndex: Math.max(0, indexOfValue(root.publisherFilter))
                            Accessible.name: "Publisher filter"
                            onActivated: root.publisherFilter = currentValue
                        }
                        QQC2.ComboBox {
                            model: [{label: "Featured", value: "featured"}, {label: "Name", value: "name"},
                                    {label: "Updates first", value: "updates"},
                                    {label: "Installed first", value: "installed"}]
                            textRole: "label"
                            valueRole: "value"
                            Accessible.name: "Sort items"
                            onActivated: root.sortOrder = currentValue
                        }
                        QQC2.CheckBox {
                            text: "Compatible only"
                            checked: root.compatibleOnly
                            onToggled: root.compatibleOnly = checked
                        }
                    }
                }

                Loader {
                    id: themesPage
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    active: root.filter === "themes" && root.themes.length > 0
                    visible: active
                    sourceComponent: ThemePage {
                        app: root
                        catalog: store
                        pack: root.themes.find(t => t.id === root.themeId) || root.themes[0] || null
                    }
                }

                QQC2.ScrollView {
                    visible: !themesPage.active
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    GridView {
                        id: grid
                        clip: true
                        model: root.catalogRows
                        currentIndex: -1
                        function positionAtCatalogStart() {
                            positionViewAtBeginning()
                            if (headerItem && headerItem.height > 0)
                                contentY = headerItem.y - topMargin
                        }
                        onModelChanged: Qt.callLater(positionAtCatalogStart)
                        Component.onCompleted: Qt.callLater(positionAtCatalogStart)
                        readonly property int columns: Math.max(1, Math.floor(width / (Kirigami.Units.gridUnit * 17)))
                        cellWidth: Math.floor(width / columns)
                        cellHeight: Kirigami.Units.gridUnit * (root.galleryView ? 15 : 8)
                        topMargin: Kirigami.Units.largeSpacing
                        leftMargin: 0

                        header: Item {
                            width: grid.width
                            height: root.featuredItem ? spotlight.implicitHeight + Kirigami.Units.largeSpacing : 0
                            visible: height > 0
                            onHeightChanged: Qt.callLater(grid.positionAtCatalogStart)

                            Rectangle {
                                id: spotlight
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.margins: Kirigami.Units.largeSpacing / 1.5
                                implicitHeight: featureLayout.implicitHeight + 28
                                height: implicitHeight
                                radius: 16
                                color: Kirigami.Theme.alternateBackgroundColor
                                border.color: root.imageOutline

                                GridLayout {
                                    id: featureLayout
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    anchors.margins: 14
                                    columns: width >= Kirigami.Units.gridUnit * 30 ? 2 : 1
                                    rowSpacing: 14
                                    columnSpacing: 18

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        Layout.minimumWidth: Kirigami.Units.gridUnit * 11
                                        Layout.alignment: Qt.AlignVCenter
                                        Kirigami.Heading {
                                            Layout.fillWidth: true
                                            text: root.featuredItem ? root.featuredItem.name : ""
                                            wrapMode: Text.WordWrap
                                            level: 2
                                        }
                                        QQC2.Label {
                                            Layout.fillWidth: true
                                            text: root.featuredItem?.kind === "theme-pack" ? root.featuredItem.description
                                                : "Preview the sign-in and unlock animations."
                                            wrapMode: Text.WordWrap
                                        }
                                        QQC2.Button {
                                            text: root.featuredItem?.kind === "theme-pack" ? "Explore theme" : "Play a preview"
                                            icon.name: root.featuredItem?.kind === "theme-pack" ? "go-next" : "media-playback-start"
                                            onClicked: {
                                                const item = root.featuredItem
                                                if (item.kind === "theme-pack") {
                                                    root.openDetails(item)
                                                    return
                                                }
                                                loginAnimationPreview.showSettings(root.appearanceValues(item),
                                                                                    root.loginPreviewOption(item).choices)
                                            }
                                        }
                                        QQC2.Button {
                                            text: "View details"
                                            visible: root.featuredItem?.kind !== "theme-pack"
                                            flat: true
                                            onClicked: root.openDetails(root.featuredItem)
                                        }
                                    }

                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.preferredWidth: featureLayout.columns === 2 ? featureLayout.width * 0.55 : featureLayout.width
                                        Layout.preferredHeight: Math.min(width * 9 / 16, Kirigami.Units.gridUnit * 13)
                                        radius: 10
                                        color: Kirigami.Theme.backgroundColor
                                        clip: true
                                        Image {
                                            anchors.fill: parent
                                            anchors.margins: 1
                                            source: root.featuredItem ? root.featuredItem.screenshot : ""
                                            fillMode: Image.PreserveAspectCrop
                                            sourceSize.width: 900
                                            asynchronous: true
                                        }
                                        Rectangle {
                                            anchors.fill: parent
                                            anchors.margins: 1
                                            radius: 9
                                            color: "transparent"
                                            border.color: root.imageOutline
                                        }
                                    }
                                }
                            }
                        }

                        Kirigami.PlaceholderMessage {
                            anchors.centerIn: parent
                            width: parent.width - Kirigami.Units.gridUnit * 4
                            visible: root.shownItems.length === 0
                            icon.name: store.loading ? "view-refresh" : "edit-none"
                            text: store.loading ? "Loading catalog…"
                                 : root.search || root.publisherFilter || root.compatibleOnly ? "No matching items"
                                 : root.filter === "appearance" ? "Installed items with customization options will appear here"
                                 : root.filter === "updates" ? "Everything is up to date" : "Nothing here yet"
                            helpfulAction: Kirigami.Action {
                                text: "Clear filters"
                                visible: !store.loading && !!(root.search || root.publisherFilter || root.compatibleOnly)
                                onTriggered: root.clearFilters()
                            }
                        }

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

            }
        }
    }

    // ---------------------------------------------------- components
    component SideEntry: QQC2.ItemDelegate {
        id: entry
        readonly property var app: root
        property string key
        property string label
        property string iconName
        property int count
        property bool highlightCount: false
        Layout.fillWidth: true
        readonly property bool selected: app.filter === key
        background: Rectangle {
            radius: 7
            color: entry.selected ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g,
                                               Kirigami.Theme.highlightColor.b, 0.16)
                : entry.hovered ? root.imageOutline : "transparent"
            border.color: entry.activeFocus ? Kirigami.Theme.highlightColor : "transparent"
        }
        onClicked: {
            if (key === "themes") app.clearFilters()
            app.filter = key
        }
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
        readonly property var app: root
        property var item
        readonly property bool working: store.job === (item ? item.id : "")
        enabled: item && store.job === "" && (app.supported(item) || (item.installed && !item.updateAvailable))
        icon.name: working ? "" : item.updateAvailable ? "update-none" : item.installed ? "edit-delete" : "download"
        text: working ? "Working…" : item.updateAvailable ? "Update" : item.installed ? "Uninstall" : "Install"
        onClicked: item.installed && !item.updateAvailable ? app.startUninstall(item) : app.startInstall(item)
    }

    component ItemCard: Kirigami.AbstractCard {
        id: card
        readonly property var app: root
        property var item
        showClickFeedback: true
        onClicked: app.openDetails(item)

        activeFocusOnTab: true
        Accessible.name: item ? item.name : ""

        contentItem: ColumnLayout {
            spacing: Kirigami.Units.smallSpacing

            Rectangle {
                Layout.fillWidth: true
                visible: root.galleryView
                Layout.preferredHeight: Kirigami.Units.gridUnit * 7
                radius: 9
                color: Kirigami.Theme.alternateBackgroundColor
                border.color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.10)
                clip: true

                Image {
                    id: thumbnail
                    anchors.fill: parent
                    anchors.margins: 1
                    source: card.item.screenshot || ""
                    sourceSize.width: 560
                    asynchronous: true
                    fillMode: Image.PreserveAspectCrop
                }
                Kirigami.Icon {
                    anchors.centerIn: parent
                    width: Kirigami.Units.iconSizes.huge
                    height: width
                    source: card.item.icon
                    fallback: "package-x-generic"
                    visible: thumbnail.status !== Image.Ready
                }
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 1
                    radius: 8
                    color: "transparent"
                    border.color: root.imageOutline
                    visible: thumbnail.status === Image.Ready
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Kirigami.Icon {
                    visible: !root.galleryView
                    source: card.item.icon
                    fallback: "package-x-generic"
                    implicitWidth: Kirigami.Units.iconSizes.medium
                    implicitHeight: implicitWidth
                }
                Kirigami.Heading {
                    level: 4
                    text: card.item.name
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }
                Kirigami.Icon {
                    visible: card.item.installed
                    source: card.item.updateAvailable ? "update-none" : "checkmark"
                    color: card.item.updateAvailable ? Kirigami.Theme.neutralTextColor : Kirigami.Theme.positiveTextColor
                    implicitWidth: Kirigami.Units.iconSizes.small
                    implicitHeight: implicitWidth
                }
            }
            QQC2.Label {
                Layout.fillWidth: true
                text: [card.item.categoryLabel, card.item.community ? card.item.source : "", card.item.version].filter(Boolean).join("  ·  ")
                opacity: 0.8
                font: Kirigami.Theme.smallFont
                elide: Text.ElideRight
            }
            QQC2.Label {
                Layout.fillWidth: true
                Layout.fillHeight: true
                text: !card.app.supported(card.item) ? "Not supported on this system"
                    : card.app.filter === "appearance" && card.item.path === "app/dashboard"
                        ? "Choose clock and date formats, volume feedback, dashboard cards and tabs."
                    : card.app.filter === "appearance" && card.item.path === "theme/notch-login"
                        ? "Preview and adjust wallpaper, clock, card placement, and sign-in animations."
                    : card.item.description
                wrapMode: Text.WordWrap
                elide: Text.ElideRight
                maximumLineCount: 2
            }
            RowLayout {
                Layout.fillWidth: true
                QQC2.Button {
                    text: card.item.kind === "theme-pack" && !card.item.removed ? "Manage theme"
                          : card.item.screenshot || (card.item.layoutPreviews || []).length
                          || card.app.loginPreviewOption(card.item) ? "Preview" : "Details"
                    flat: true
                    onClicked: card.app.openDetails(card.item)
                }
                Item { Layout.fillWidth: true }
                QQC2.Button {
                    visible: card.app.canReapplyWifi(card.item)
                    enabled: store.job === ""
                    icon.name: "view-refresh"
                    text: "Reapply"
                    onClicked: card.app.reapplyWifi(card.item)
                }
                QQC2.Button {
                    visible: card.item.kind !== "theme-pack" && card.app.canCustomize(card.item) && !card.app.canReapplyWifi(card.item) && !card.item.updateAvailable
                    enabled: store.job === ""
                    text: "Customize"
                    icon.name: "preferences-desktop-theme"
                    onClicked: card.app.openAppearance(card.item)
                }
                ActionButton {
                    visible: card.item.kind !== "theme-pack" && (!card.item.installed || card.item.updateAvailable)
                    item: card.item
                }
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

        readonly property var it: root.selected || ({ id: "", homepage: "", installed: false, updateAvailable: false })

        customFooterActions: [
            Kirigami.Action {
                text: "Customize…"; icon.name: "preferences-desktop-theme"
                visible: root.canCustomize(detailsDialog.it)
                enabled: store.job === ""
                onTriggered: { detailsDialog.close(); root.openAppearance(detailsDialog.it); }
            },
            Kirigami.Action {
                text: "Preview animation"; icon.name: "media-playback-start"
                visible: !!root.loginPreviewOption(detailsDialog.it)
                onTriggered: {
                    const item = detailsDialog.it
                    loginAnimationPreview.showSettings(root.appearanceValues(item), root.loginPreviewOption(item).choices)
                }
            },
            Kirigami.Action {
                text: "Install script"; icon.name: "text-x-script"
                onTriggered: root.showScript(detailsDialog.it.id)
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
                text: "Reapply"; icon.name: "view-refresh"
                visible: root.canReapplyWifi(detailsDialog.it)
                enabled: store.job === ""
                onTriggered: root.reapplyWifi(detailsDialog.it)
            },
            Kirigami.Action {
                text: "Reinstall"; icon.name: "view-refresh"
                visible: detailsDialog.it.installed && !detailsDialog.it.updateAvailable
                         && !detailsDialog.it.removed && root.supported(detailsDialog.it)
                enabled: store.job === ""
                onTriggered: root.startInstall(detailsDialog.it)
            },
            Kirigami.Action {
                text: "Force install"; icon.name: "dialog-warning"
                visible: !root.supported(detailsDialog.it)
                enabled: store.job === ""
                onTriggered: root.forceInstall(detailsDialog.it)
            },
            Kirigami.Action {
                readonly property var it: detailsDialog.it
                text: it.updateAvailable ? "Update" : it.installed ? "Uninstall" : "Install"
                icon.name: it.updateAvailable ? "update-none" : it.installed ? "edit-delete" : "download"
                enabled: store.job === "" && (root.supported(it) || (it.installed && !it.updateAvailable))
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
                    Kirigami.Heading { text: root.selected ? root.selected.categoryLabel : ""; level: 3 }
                    QQC2.Label {
                        opacity: 0.7
                        text: root.selected ? [root.selected.categoryLabel,
                                                root.selected.version ? "v" + root.selected.version : "",
                                                root.selected.author ? "by " + root.selected.author : "",
                                                root.selected.license].filter(s => s).join("  ·  ") : ""
                    }
                    QQC2.Label {
                        visible: root.selected && root.selected.installed
                        text: "Installed " + (root.selected?.installedVersion || "")
                            + (root.selected?.updateAvailable ? "  ·  Update available" : "")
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

            QQC2.Label {
                Layout.fillWidth: true
                visible: !root.supported(detailsDialog.it)
                text: "Not supported on this system · " + root.missingHardware(detailsDialog.it)
                      .map(h => store.hardwareLabels[h]).join(", ")
                wrapMode: Text.WordWrap
            }

            CatalogPreview {
                Layout.fillWidth: true
                images: detailsDialog.it.previews || []
                layouts: detailsDialog.it.layoutPreviews || []
            }

            Kirigami.FormLayout {
                Layout.fillWidth: true
                QQC2.Label {
                    Kirigami.FormData.label: "Included in:"
                    Layout.maximumWidth: Kirigami.Units.gridUnit * 18
                    visible: !!root.selected?.themes?.length
                    text: (root.selected?.themes || []).join(", ")
                    wrapMode: Text.WordWrap
                }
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
                    Kirigami.FormData.label: "From:"
                    text: root.selected ? (root.selected.source ? "user/" + root.selected.source : "main") + "  ·  " + root.selected.path : ""
                    font.family: "monospace"
                }
            }
        }
    }

    Kirigami.Dialog {
        id: reviewDialog
        objectName: "reviewDialog"
        property var item: null
        property string operation: "install"
        readonly property string verb: operation === "remove" ? "Uninstall"
            : operation === "force" ? "Force install"
            : item && item.updateAvailable ? "Update" : item && item.installed ? "Reinstall" : "Install"
        title: item ? verb + " " + item.name : verb
        preferredWidth: Kirigami.Units.gridUnit * 29
        standardButtons: Kirigami.Dialog.Cancel

        function review(entry, action) {
            item = entry
            operation = action
            open()
        }

        customFooterActions: Kirigami.Action {
            text: reviewDialog.verb
            icon.name: reviewDialog.operation === "remove" ? "edit-delete" : "download"
            enabled: !!reviewDialog.item && store.job === ""
            onTriggered: {
                const id = reviewDialog.item.id
                const action = reviewDialog.operation
                reviewDialog.close()
                detailsDialog.close()
                root.logText = ""
                logDialog.open()
                if (action === "force") store.forceInstall(id)
                else if (action === "remove") store.uninstall(id)
                else store.install(id)
            }
        }

        ColumnLayout {
            spacing: Kirigami.Units.smallSpacing
            QQC2.Label {
                Layout.fillWidth: true
                text: reviewDialog.item ? "Publisher: " + (reviewDialog.item.source || "Main catalog") : ""
                wrapMode: Text.WordWrap
            }
            QQC2.Label {
                Layout.fillWidth: true
                text: reviewDialog.operation === "remove"
                    ? reviewDialog.item?.kind === "theme-pack"
                        ? "Restore theme preferences where still active. The individual components stay installed. Remove them separately in Installed."
                        : reviewDialog.item?.id === "theme/clean-shell"
                            ? "Restore active Clean Shell styles and task switchers to their previous settings or Plasma defaults, then remove Clean Shell. Clean Desktop and your panel layout stay in place."
                        : reviewDialog.item?.themes?.length
                            ? "Used by " + reviewDialog.item.themes.join(", ") + ". Required components are protected. Removing an optional item also clears it from the theme selection."
                            : "The item’s uninstall script may change desktop settings."
                    : reviewDialog.item?.id === "theme/notch-login"
                        ? "This optional login and lock screen uses its own wallpaper. It requires administrator approval to set SDDM as the login manager and may enable fingerprint authentication."
                        : "Setup Store will run this item’s installation script."
                wrapMode: Text.WordWrap
            }
            QQC2.Label {
                Layout.fillWidth: true
                visible: text !== ""
                text: reviewDialog.item && reviewDialog.operation !== "remove"
                      && reviewDialog.item.requires.length
                    ? "Required items: " + reviewDialog.item.requires.map(id => root.itemFor(id)?.name || id).join(", ") : ""
                wrapMode: Text.WordWrap
            }
            QQC2.Label {
                Layout.fillWidth: true
                visible: text !== ""
                text: reviewDialog.item && reviewDialog.operation !== "remove"
                      && (reviewDialog.item.pacman.length || reviewDialog.item.aur.length)
                    ? "Packages: " + reviewDialog.item.pacman.concat(reviewDialog.item.aur.map(name => name + " (AUR)")).join(", ") : ""
                wrapMode: Text.WordWrap
            }
            Kirigami.InlineMessage {
                Layout.fillWidth: true
                type: Kirigami.MessageType.Warning
                visible: reviewDialog.operation === "force"
                text: reviewDialog.item ? root.missingHardware(reviewDialog.item)
                    .map(key => store.hardwareLabels[key]).join(" · ") : ""
            }
            QQC2.Button {
                visible: reviewDialog.operation !== "remove"
                flat: true
                text: "View install script"
                icon.name: "text-x-script"
                onClicked: {
                    scriptDialog.text = "Loading…"
                    scriptDialog.open()
                    store.loadScript(reviewDialog.item.id)
                }
            }
        }
    }

    Kirigami.Dialog {
        id: logDialog
        title: store.job ? "Working…" : root.jobResult || "Activity"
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
        id: publishDialog
        objectName: "publishDialog"
        title: "Publish to the store"
        preferredWidth: Kirigami.Units.gridUnit * 32
        padding: Kirigami.Units.largeSpacing * 2
        standardButtons: Kirigami.Dialog.NoButton
        property var srcList: []

        function reloadSources() {
            srcList = store.sources(kindBox.currentValue);
            sourceBox.currentIndex = srcList.length ? 0 : -1;
            nameField.text = srcList.length ? srcList[0].name : "";
        }
        onOpened: { store.checkGithub(); reloadSources(); }

        customFooterActions: [
            Kirigami.Action {
                text: "Sign in to GitHub"; icon.name: "im-user"
                visible: !store.github.ready
                onTriggered: store.signIn()
            },
            Kirigami.Action {
                text: "Check again"; icon.name: "view-refresh"
                visible: !store.github.ready
                onTriggered: store.checkGithub()
            },
            Kirigami.Action {
                text: "Publish"
                icon.name: "cloud-upload"
                enabled: store.github.ready && store.job === "" && sourceBox.currentIndex >= 0 && nameField.text.trim() !== ""
                onTriggered: {
                    const src = publishDialog.srcList[sourceBox.currentIndex];
                    root.logText = "";
                    publishDialog.close();
                    logDialog.open();
                    store.publish(kindBox.currentValue, src.path, nameField.text, descField.text, versionField.text);
                }
            }
        ]

        ColumnLayout {
            spacing: Kirigami.Units.largeSpacing

            Kirigami.InlineMessage {
                Layout.fillWidth: true
                Layout.preferredWidth: Kirigami.Units.gridUnit * 28
                visible: true
                type: store.github.ready ? Kirigami.MessageType.Information : Kirigami.MessageType.Warning
                text: store.github.message
            }

            Kirigami.FormLayout {
                Layout.fillWidth: true

                QQC2.ComboBox {
                    id: kindBox
                    Kirigami.FormData.label: "Type:"
                    model: store.kinds
                    textRole: "label"
                    valueRole: "key"
                    onActivated: publishDialog.reloadSources()
                }
                RowLayout {
                    Kirigami.FormData.label: "What:"
                    QQC2.ComboBox {
                        id: sourceBox
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 16
                        model: publishDialog.srcList
                        textRole: "label"
                        enabled: publishDialog.srcList.length > 0
                        displayText: publishDialog.srcList.length ? currentText : "Nothing of this type found"
                        onActivated: nameField.text = publishDialog.srcList[currentIndex].name
                    }
                    QQC2.Button {
                        visible: kindBox.currentValue === "wallpaper"
                        icon.name: "document-open"
                        text: "Image…"
                        onClicked: imagePicker.open()
                    }
                }
                QQC2.TextField {
                    id: nameField
                    Kirigami.FormData.label: "Name:"
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 16
                }
                QQC2.TextArea {
                    id: descField
                    Kirigami.FormData.label: "Description:"
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 16
                    Layout.preferredHeight: Kirigami.Units.gridUnit * 4
                    wrapMode: Text.WordWrap
                    placeholderText: "What it is and what it does"
                }
                QQC2.TextField {
                    id: versionField
                    Kirigami.FormData.label: "Version:"
                    placeholderText: "1.0"
                }
            }
        }

        Dialogs.FileDialog {
            id: imagePicker
            title: "Choose a wallpaper image"
            nameFilters: ["Images (*.png *.jpg *.jpeg *.webp *.avif)"]
            onAccepted: {
                const path = decodeURIComponent(selectedFile.toString().replace("file://", ""));
                const base = path.split("/").pop();
                publishDialog.srcList = [{ label: base, path: path, name: base.replace(/\.[^.]+$/, "") }].concat(publishDialog.srcList);
                sourceBox.currentIndex = 0;
                nameField.text = publishDialog.srcList[0].name;
            }
        }
    }

    // ---- Download all: what kind of PC is this? Then pick what to install.
    Kirigami.Dialog {
        id: downloadAllDialog
        objectName: "downloadAllDialog"
        title: "Download all"
        preferredWidth: Kirigami.Units.gridUnit * 30
        padding: Kirigami.Units.largeSpacing * 2
        standardButtons: Kirigami.Dialog.NoButton

        property var picked: ({})
        readonly property var publishers: [...new Set(root.pendingItems.map(i => i.source || ""))].sort()
        readonly property var publisherItems: root.pendingItems.filter(i => (i.source || "") === publisher.currentValue)
        readonly property var chosen: publisherItems.filter(i => root.supported(i) && picked[i.id] !== false)
        function toggle(id) {
            const p = Object.assign({}, picked)
            p[id] = picked[id] === false
            picked = p
        }
        onAboutToShow: picked = ({})

        customFooterActions: [
            Kirigami.Action {
                text: downloadAllDialog.chosen.length ? "Install " + downloadAllDialog.chosen.length : "Nothing to install"
                icon.name: "download"
                enabled: downloadAllDialog.chosen.length > 0 && store.job === ""
                onTriggered: {
                    const ids = downloadAllDialog.chosen.map(i => i.id)
                    downloadAllDialog.close()
                    root.logText = ""; logDialog.open()
                    store.installAll(ids)
                }
            }
        ]

        ColumnLayout {
            spacing: Kirigami.Units.largeSpacing

            Kirigami.Heading { level: 4; text: "Publisher" }
            QQC2.ComboBox {
                id: publisher
                Layout.fillWidth: true
                textRole: "label"
                valueRole: "source"
                model: downloadAllDialog.publishers.map(source => ({source, label: source || "Main catalog"}))
                onActivated: downloadAllDialog.picked = ({})
            }

            QQC2.ScrollView {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(list.implicitHeight, Kirigami.Units.gridUnit * 16)
                ColumnLayout {
                    id: list
                    width: parent.width
                    spacing: 0
                    Repeater {
                        model: downloadAllDialog.publisherItems
                        delegate: QQC2.CheckDelegate {
                            required property var modelData
                            readonly property var lacks: root.missingHardware(modelData)
                            Layout.fillWidth: true
                            icon.name: modelData.icon.indexOf("/") === -1 ? modelData.icon : ""
                            icon.source: modelData.icon.indexOf("/") !== -1 ? modelData.icon : ""
                            text: modelData.name + (modelData.installed ? "  (update)" : "")
                                  + (lacks.length ? "  · " + lacks.map(h => store.hardwareLabels[h]).join(", ") : "")
                            enabled: lacks.length === 0
                            checked: enabled && downloadAllDialog.picked[modelData.id] !== false
                            onClicked: downloadAllDialog.toggle(modelData.id)
                        }
                    }
                }
            }
        }
    }

    Kirigami.Dialog {
        id: loginAnimationPreview
        objectName: "loginAnimationPreview"
        title: "Sign-in animation preview"
        preferredWidth: Kirigami.Units.gridUnit * 34
        standardButtons: Kirigami.Dialog.Close

        property var choices: []
        property var settings: ({})
        function showSettings(values, styles) {
            choices = styles || []
            settings = Object.assign({unlockStyle: "notch"}, values)
            settings.background = store.fileUrl(settings.background || "")
            loadScreen()
            open()
        }
        function loadScreen() {
            previewScreen.source = ""
            previewScreen.setSource(Qt.resolvedUrl("../items/theme/notch-login/achref-notch/Main.qml"),
                                    { previewSettings: settings })
        }
        onClosed: previewScreen.source = ""

        customFooterActions: Kirigami.Action {
            text: "Play animation"
            icon.name: "media-playback-start"
            enabled: previewScreen.status === Loader.Ready
            onTriggered: previewScreen.item.playPreview()
        }

        ColumnLayout {
            Flow {
                Layout.fillWidth: true
                Layout.preferredHeight: implicitHeight
                spacing: Kirigami.Units.smallSpacing
                Repeater {
                    model: loginAnimationPreview.choices
                    delegate: QQC2.Button {
                        required property var modelData
                        text: modelData.label
                        checkable: true
                        checked: modelData.value === loginAnimationPreview.settings.unlockStyle
                        onClicked: {
                            loginAnimationPreview.settings = Object.assign({}, loginAnimationPreview.settings,
                                                                             {unlockStyle: modelData.value})
                            loginAnimationPreview.loadScreen()
                        }
                    }
                }
            }
            QQC2.Label {
                Layout.fillWidth: true
                text: loginAnimationPreview.choices.find(choice =>
                    choice.value === loginAnimationPreview.settings.unlockStyle)?.description || ""
                wrapMode: Text.WordWrap
                visible: text !== ""
            }
            Item {
                id: previewFrame
                Layout.fillWidth: true
                implicitHeight: width * 9 / 16
                clip: true
                Loader {
                    id: previewScreen
                    objectName: "loginPreviewScreen"
                    width: 1280
                    height: 720
                    transformOrigin: Item.TopLeft
                    scale: previewFrame.width / width
                    enabled: false
                }
                QQC2.Label {
                    anchors.centerIn: parent
                    visible: previewScreen.status === Loader.Error
                    text: "Preview unavailable"
                }
            }
        }
    }

    // ---- Item customization
    Kirigami.Dialog {
        id: appearanceDialog
        objectName: "appearanceEditor"
        property var it: null
        property var options: []
        property var values: ({})
        readonly property bool dashboard: !!it && it.path === "app/dashboard" && !it.source
            && options.some(option => option.key === "cardLayout")
        readonly property bool login: !!it && it.path === "theme/notch-login" && !it.source
        readonly property var visibleOptions: options.filter(option => {
            if (dashboard) {
                if (["cardLayout", "dashboardTabs", "dashboardScale"].includes(option.key)) return false
                const section = option.section === "visibility" ? 4 : option.section === "sound" ? 3 : option.section === "clock" ? 2 : 1
                return editorTabs.currentIndex === section
            }
            if (login) return (editorTabs.currentIndex === 1) === ["motion", "unlockStyle"].includes(option.key)
            return true
        })
        title: dashboard ? "Customize Notch" : login ? "Customize Login & Lock Screen"
            : it ? "Customize " + it.name : "Customize"
        preferredWidth: Kirigami.Units.gridUnit * (dashboard || login ? 43 : 30)
        preferredHeight: Kirigami.Units.gridUnit * 34
        padding: Kirigami.Units.largeSpacing * 2
        standardButtons: Kirigami.Dialog.NoButton

        function load(item) {
            it = item
            options = item.customize || []
            values = root.appearanceValues(item)
            editorTabs.setCurrentIndex(0)
        }
        function set(key, value) { const v = Object.assign({}, values); v[key] = value; values = v }
        function resetValues() { const v = {}; for (const o of options) v[o.key] = o.default !== undefined ? o.default : ""; values = v }

        customFooterActions: [
            Kirigami.Action {
                text: "Reset"; icon.name: "edit-undo"
                onTriggered: appearanceDialog.resetValues()
            },
            Kirigami.Action {
                text: "Apply"; icon.name: "dialog-ok-apply"
                enabled: store.job === "" && (!appearanceDialog.dashboard || (dashboardEditor.item && dashboardEditor.item.valid))
                onTriggered: {
                    const id = appearanceDialog.it.id, vals = appearanceDialog.values
                    appearanceDialog.close()
                    root.logText = ""; logDialog.open()
                    store.applyCustom(id, vals)
                }
            }
        ]

        ColumnLayout {
            spacing: Kirigami.Units.largeSpacing

            QQC2.TabBar {
                id: editorTabs
                objectName: "appearanceEditorTabs"
                Layout.fillWidth: true
                visible: appearanceDialog.dashboard || appearanceDialog.login
                QQC2.TabButton { text: appearanceDialog.dashboard ? "Layout & tabs" : "Scene" }
                QQC2.TabButton { text: appearanceDialog.dashboard ? "Appearance" : "Motion" }
                QQC2.TabButton {
                    text: "Clock & content"
                    visible: appearanceDialog.dashboard && appearanceDialog.options.some(o => o.section === "clock")
                }
                QQC2.TabButton {
                    text: "Sound"
                    visible: appearanceDialog.dashboard && appearanceDialog.options.some(o => o.section === "sound")
                }
                QQC2.TabButton {
                    objectName: "notchVisibilityTab"
                    text: "Visibility"
                    visible: appearanceDialog.dashboard && appearanceDialog.options.some(o => o.section === "visibility")
                }
            }

            Loader {
                id: dashboardEditor
                objectName: "dashboardEditor"
                Layout.fillWidth: true
                active: appearanceDialog.visible && appearanceDialog.dashboard
                visible: active && editorTabs.currentIndex === 0
                sourceComponent: DashboardEditor {
                    values: appearanceDialog.values
                    onChanged: (key, value) => appearanceDialog.set(key, value)
                }
            }

            Loader {
                Layout.fillWidth: true
                active: appearanceDialog.visible && ["setup/achref", "fx/seamless-slide"].includes(appearanceDialog.it?.id)
                visible: active
                sourceComponent: MotionPreview {
                    desktops: appearanceDialog.it?.id === "fx/seamless-slide"
                    settings: appearanceDialog.values
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                visible: appearanceDialog.dashboard && editorTabs.currentIndex === 4
                spacing: Kirigami.Units.largeSpacing
                QQC2.Label {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    text: "Volume, brightness, timer alarms and other system alerts appear briefly in every mode."
                }
                Flow {
                    Layout.fillWidth: true
                    Layout.preferredHeight: implicitHeight
                    spacing: Kirigami.Units.smallSpacing
                    Repeater {
                        model: ["Clock and activity", "Music only", "Alerts only"]
                        QQC2.Button {
                            required property int index
                            required property string modelData
                            objectName: "notchPreset" + index
                            text: modelData
                            highlighted: appearanceDialog.values.showClock === (index === 0)
                                && appearanceDialog.values.showMedia === (index !== 2)
                                && appearanceDialog.values.showTimer === (index === 0)
                            onClicked: appearanceDialog.values = Object.assign({}, appearanceDialog.values, {
                                showClock: index === 0, showMedia: index !== 2, showTimer: index === 0
                            })
                        }
                    }
                }
                Repeater {
                    model: appearanceDialog.dashboard && editorTabs.currentIndex === 4 ? appearanceDialog.visibleOptions : []
                    ColumnLayout {
                        required property var modelData
                        id: visibilityOption
                        Layout.fillWidth: true
                        spacing: 2
                        QQC2.Switch {
                            objectName: "notch-" + visibilityOption.modelData.key
                            text: visibilityOption.modelData.label
                            checked: appearanceDialog.values[visibilityOption.modelData.key] === true
                            onToggled: appearanceDialog.set(visibilityOption.modelData.key, checked)
                        }
                        QQC2.Label {
                            Layout.fillWidth: true
                            text: visibilityOption.modelData.help || ""
                            visible: !!text
                            wrapMode: Text.WordWrap
                            opacity: 0.75
                            font: Kirigami.Theme.smallFont
                        }
                    }
                }
                Kirigami.InlineMessage {
                    Layout.fillWidth: true
                    visible: !appearanceDialog.values.showClock && !appearanceDialog.values.openOnHover && !appearanceDialog.values.useShortcut
                    text: "While hidden, the dashboard will only open through a custom command or by clicking a pop-up."
                }
            }
            GridLayout {
                Layout.fillWidth: true
                visible: appearanceDialog.visibleOptions.length > 0 && !(appearanceDialog.dashboard && editorTabs.currentIndex === 4)
                columns: appearanceDialog.login && width >= Kirigami.Units.gridUnit * 29 ? 2 : 1
                columnSpacing: Kirigami.Units.largeSpacing * 2
                rowSpacing: Kirigami.Units.largeSpacing

                Loader {
                    id: loginEditor
                    objectName: "loginEditor"
                    Layout.fillWidth: true
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 21
                    Layout.alignment: Qt.AlignTop
                    active: appearanceDialog.visible && appearanceDialog.login
                    visible: active
                    sourceComponent: LoginScenePreview {
                        settings: Object.assign({}, appearanceDialog.values, {
                            background: store.fileUrl(appearanceDialog.values.background || "")
                        })
                        showPlayback: editorTabs.currentIndex === 1
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignTop
                    spacing: Kirigami.Units.largeSpacing
                    Repeater {
                        model: appearanceDialog.dashboard && editorTabs.currentIndex === 4 ? [] : appearanceDialog.visibleOptions
                        delegate: ColumnLayout {
                            id: field
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: Kirigami.Units.smallSpacing
                            QQC2.Label { text: appearanceDialog.login && field.modelData.key === "background" ? "Picture or looping video" : field.modelData.label }
                            Loader {
                                id: opt
                                readonly property var modelData: field.modelData
                                readonly property var value: appearanceDialog.values[modelData.key]
                                Layout.fillWidth: true
                                sourceComponent: modelData.type === "image" ? imageOpt
                                : modelData.type === "color" ? colorOpt
                                : modelData.type === "choice" ? choiceOpt
                                : modelData.type === "slider" ? sliderOpt
                                : modelData.type === "bool" ? boolOpt : textOpt

                                Component {
                                    id: imageOpt
                                    RowLayout {
                                        spacing: Kirigami.Units.smallSpacing
                                        Rectangle {
                                            Layout.preferredWidth: Kirigami.Units.gridUnit * 7
                                            Layout.preferredHeight: Kirigami.Units.gridUnit * 4
                                            radius: 4
                                            color: Kirigami.Theme.alternateBackgroundColor
                                            clip: true
                                            Image {
                                                anchors.fill: parent
                                                visible: opt.value !== ""
                                                source: /[.]mp4$/i.test(opt.value || "") ? "" : store.fileUrl(opt.value || "")
                                                cache: false
                                                sourceSize.width: 240
                                                fillMode: Image.PreserveAspectCrop
                                                asynchronous: true
                                            }
                                            QQC2.Label {
                                                anchors.fill: parent
                                                anchors.margins: 4
                                                visible: opt.value === "" || /[.]mp4$/i.test(opt.value || "")
                                                horizontalAlignment: Text.AlignHCenter
                                                verticalAlignment: Text.AlignVCenter
                                                wrapMode: Text.WordWrap
                                                text: opt.value ? "↻  MP4" : opt.modelData.emptyLabel || "Default"
                                                font: Kirigami.Theme.smallFont
                                                opacity: 0.7
                                            }
                                        }
                                        ColumnLayout {
                                            QQC2.Button {
                                                text: "Choose…"; icon.name: "document-open"
                                                onClicked: lookImagePicker.pick(opt.modelData.key)
                                            }
                                            QQC2.Button {
                                                text: opt.modelData.emptyLabel || "Default"
                                                icon.name: "edit-undo"
                                                flat: true
                                                visible: opt.value !== ""
                                                onClicked: appearanceDialog.set(opt.modelData.key, "")
                                            }
                                        }
                                    }
                                }
                                Component {
                                    id: colorOpt
                                    Flow {
                                        spacing: Kirigami.Units.smallSpacing
                                        Repeater {
                                            model: opt.modelData.swatches || ["#3daee9", "#1abc9c", "#27ae60", "#f67400", "#da4453", "#9b59b6", "#e91e63", "#ffffff"]
                                            Rectangle {
                                                required property string modelData
                                                implicitWidth: 22; implicitHeight: 22; radius: 11
                                                color: modelData
                                                border.width: String(opt.value).toLowerCase() === modelData.toLowerCase() ? 3 : 1
                                                border.color: String(opt.value).toLowerCase() === modelData.toLowerCase() ? Kirigami.Theme.textColor : Qt.rgba(0, 0, 0, 0.3)
                                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: appearanceDialog.set(opt.modelData.key, parent.modelData) }
                                            }
                                        }
                                        QQC2.ToolButton {
                                            icon.name: "color-picker"
                                            text: "Other…"
                                            display: QQC2.AbstractButton.IconOnly
                                            onClicked: lookColorPicker.pick(opt.modelData.key, opt.value)
                                        }
                                    }
                                }
                                Component {
                                    id: choiceOpt
                                    RowLayout {
                                        QQC2.ComboBox {
                                            Layout.fillWidth: true
                                            Accessible.name: opt.modelData.label
                                            model: opt.modelData.choices || []
                                            textRole: "label"
                                            valueRole: "value"
                                            currentIndex: Math.max(0, (opt.modelData.choices || []).findIndex(c => String(c.value) === String(opt.value)))
                                            onActivated: i => appearanceDialog.set(opt.modelData.key, opt.modelData.choices[i].value)
                                        }
                                        QQC2.Button {
                                            visible: !appearanceDialog.login && opt.modelData.preview === "loginAnimation" && appearanceDialog.it
                                                     && appearanceDialog.it.path === "theme/notch-login"
                                            text: "Preview…"
                                            icon.name: "media-playback-start"
                                            onClicked: loginAnimationPreview.showSettings(appearanceDialog.values, opt.modelData.choices)
                                        }
                                    }
                                }

                                Component {
                                    id: sliderOpt
                                    RowLayout {
                                        QQC2.Slider {
                                            Layout.fillWidth: true
                                            Accessible.name: opt.modelData.label
                                            from: opt.modelData.min !== undefined ? opt.modelData.min : 0
                                            to: opt.modelData.max !== undefined ? opt.modelData.max : 1
                                            value: Number(opt.value)
                                            // no stepSize: the desktop style draws tick marks for it; round instead
                                            onMoved: {
                                                const st = opt.modelData.step || 0.05
                                                appearanceDialog.set(opt.modelData.key, Math.round(Math.round(value / st) * st * 1000) / 1000)
                                            }
                                        }
                                        QQC2.Label {
                                            text: opt.modelData.percent ? Math.round(Number(opt.value) * 100) + "%" : String(opt.value)
                                            font.family: "monospace"
                                        }
                                    }
                                }
                                Component {
                                    id: boolOpt
                                    QQC2.Switch {
                                        Accessible.name: opt.modelData.label
                                        checked: opt.value === true || opt.value === "true"
                                        onToggled: appearanceDialog.set(opt.modelData.key, checked)
                                    }
                                }
                                Component {
                                    id: textOpt
                                    QQC2.TextField {
                                        Accessible.name: opt.modelData.label
                                        text: String(opt.value)
                                        onEditingFinished: appearanceDialog.set(opt.modelData.key, text)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            QQC2.Label {
                Layout.fillWidth: true
                Layout.maximumWidth: Kirigami.Units.gridUnit * 26
                visible: !!(appearanceDialog.it && appearanceDialog.it.customizeNote)
                text: appearanceDialog.it ? (appearanceDialog.it.customizeNote || "") : ""
                wrapMode: Text.WordWrap
                opacity: 0.7
                font: Kirigami.Theme.smallFont
            }
        }

        Dialogs.FileDialog {
            id: lookImagePicker
            property string key: ""
            function pick(k) { key = k; open() }
            title: appearanceDialog.login ? "Choose a picture or looping video" : "Choose a picture"
            nameFilters: appearanceDialog.login ? ["Pictures and videos (*.jpg *.jpeg *.png *.webp *.mp4 *.MP4)", "Looping video (*.mp4 *.MP4)"] : ["Pictures (*.jpg *.jpeg *.png *.webp)"]
            currentFolder: store.picturesDir
            onAccepted: appearanceDialog.set(key, store.localPath(selectedFile))
        }
        Dialogs.ColorDialog {
            id: lookColorPicker
            property string key: ""
            function pick(k, current) { key = k; selectedColor = current || "#3daee9"; open() }
            onAccepted: appearanceDialog.set(key, selectedColor.toString())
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

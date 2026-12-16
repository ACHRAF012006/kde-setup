import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import QtQuick.Dialogs as Dialogs
import org.kde.kirigami as Kirigami

Kirigami.ApplicationWindow {
    id: root
    title: "Setup Store"
    width: 1210
    height: 800
    minimumWidth: 640
    minimumHeight: 420

    property string filter: "discover"
    property string search: ""
    property var selected: null
    property var history: []
    property string memberFilter: ""
    property string logText: ""
    property string jobResult: ""
    property bool manualAppCheck: false
    property string publisherFilter: ""
    property string authorFilter: ""
    property string categoryFilter: ""
    property string statusFilter: ""
    property string compatibilityFilter: ""
    property string sortOrder: "featured"
    readonly property bool compact: width < 890
    readonly property bool galleryView: filter === "discover" && !search.trim()
    readonly property bool filtered: !!(search.trim() || publisherFilter || authorFilter || categoryFilter
                                       || statusFilter || compatibilityFilter || memberFilter)
    readonly property var publishers: [{label: "All publishers", value: ""}, {label: "Main catalog", value: "main"}]
        .concat([...new Set(store.items.map(item => item.source).filter(Boolean))].sort()
            .map(source => ({label: source, value: "user/" + source})))
    readonly property var authors: [{label: "All authors", value: ""}].concat(
        [...new Set(store.items.map(item => item.author).filter(Boolean))].sort()
            .map(name => ({label: name, value: name})))
    readonly property var categories: [{label: "All categories", value: ""}].concat(
        store.categories.filter(c => store.items.some(i => !i.isPack && c.key === i.category))
            .map(c => ({label: c.label, value: c.key})))
    readonly property int updateCount: store.items.filter(i => i.updateAvailable).length
    readonly property var safeUpdates: store.items.filter(i => i.updateAvailable && i.compatible
        && !i.confirmation && !i.needsLayoutReview).map(i => i.id)
    readonly property int installedCount: store.items.filter(i => i.installed).length
    readonly property int themeCount: store.items.filter(i => i.isPack && !i.removed).length
    readonly property int componentCount: store.items.filter(i => !i.isPack && !i.removed).length
    readonly property int communityCount: store.items.filter(i => i.community).length
    readonly property var bundle: memberFilter ? itemFor(memberFilter) : null
    readonly property var shownItems: store.items.filter(function(i) {
        if (filter === "installed" && !i.installed) return false
        if (filter === "updates" && !i.updateAvailable) return false
        if (filter === "community" && !i.community) return false
        if (filter === "appearance" && !canCustomize(i)) return false
        if (["discover", "components", "themes"].includes(filter) && i.removed) return false
        if (filter === "components" && i.isPack) return false
        if (filter === "themes" && !i.isPack) return false
        if (bundle && !bundle.requires.concat(bundle.optional).includes(i.id)) return false
        if (publisherFilter && publisherFilter !== (i.source ? "user/" + i.source : "main")) return false
        if (authorFilter && authorFilter !== i.author) return false
        if (categoryFilter && categoryFilter !== i.category) return false
        if (compatibilityFilter && (compatibilityFilter === "yes") !== supported(i)) return false
        if (statusFilter === "updates" && !i.updateAvailable) return false
        if (statusFilter === "yes" && !i.installed) return false
        if (statusFilter === "no" && i.installed) return false
        const haystack = [i.name, i.description, i.path, i.author, i.source, i.categoryLabel].join(" ").toLowerCase()
        return search.toLowerCase().trim().split(/\s+/).every(word => haystack.includes(word))
    }).sort((left, right) => {
        const byName = left.name.localeCompare(right.name)
        if (filter === "appearance") {
            const weight = item => item.path === "app/dashboard" ? 2 : item.path === "theme/notch-login" ? 1 : 0
            return weight(right) - weight(left) || byName
        }
        if (sortOrder === "updates")
            return Number(right.updateAvailable) - Number(left.updateAvailable) || byName
        if (sortOrder === "installed")
            return Number(right.installed) - Number(left.installed) || byName
        if (sortOrder === "featured") {
            const weight = item => (item.isPack ? 100 : 0) + (item.featured || 0) + (item.screenshot ? 1 : 0)
            return weight(right) - weight(left) || byName
        }
        return byName
    })
    readonly property var spotlights: filter === "themes" ? shownItems
        : galleryView ? shownItems.filter(i => i.isPack).slice(0, 1) : []
    readonly property var catalogRows: {
        if (!galleryView) return filter === "themes" ? [] : shownItems
        // Components can borrow the full theme's preview. Show a varied gallery
        // before repeating artwork that is already in the spotlight.
        const used = new Set(spotlights.length ? spotlights[0].previews.slice(0, 2).map(p => p.url) : [])
        const distinct = [], other = []
        for (const item of shownItems) {
            if (item.isPack) continue
            if (item.screenshot && !used.has(item.screenshot)) {
                distinct.push(item)
                used.add(item.screenshot)
            } else {
                other.push(item)
            }
        }
        return distinct.concat(other).slice(0, 9)
    }
    readonly property var pendingItems: shownItems.filter(i => !i.removed && (!i.installed || i.updateAvailable))

    function activeSection() {
        return ({"discover": search.trim() ? "Search results" : "Discover", "themes": "Complete Themes",
            "components": "Components", "installed": "Installed", "updates": "Updates",
            "appearance": "Customize desktop", "community": "Community"})[filter]
    }
    function clearFilters() {
        searchBox.clear()
        publisherFilter = authorFilter = categoryFilter = statusFilter = compatibilityFilter = memberFilter = ""
        sortOrder = "featured"
    }
    function navigate(key) {
        history = []
        selected = null
        clearFilters()
        filter = key
        if (key === "updates") sortOrder = "updates"
        grid.positionAtCatalogStart()
    }
    function viewMembers(item) {
        navigate("components")
        memberFilter = item.id
    }
    function itemFor(id) { return store.items.find(i => i.id === id) || null }
    function restoreView(view) {
        Qt.callLater(() => {
            if (view && selected?.id === view.id && detailsLoader.item)
                detailsLoader.item.restoreView(view)
        })
    }
    function openDetails(item, previewIndex) {
        if (!item) return
        if (selected && detailsLoader.item) history = history.concat([detailsLoader.item.saveView()])
        selected = item
        if (previewIndex !== undefined) restoreView({id: item.id, photo: previewIndex})
    }
    function back() {
        const previous = history[history.length - 1]
        selected = previous ? itemFor(previous.id) : null
        history = history.slice(0, -1)
        if (previous) restoreView(previous)
    }
    function supported(item) { return item.compatible }
    function openLog() { logText = ""; logDialog.open() }
    function review(ids, selection, action) { reviewDialog.review(ids, selection, action) }
    function canReapplyWifi(item) { return item.installed && item.path === "app/fix-laptop-wifi-5ghz" }
    function reapplyWifi(item) { openLog(); store.reapplyWifi(item.id) }
    function startInstall(item) {
        review([item.id], {}, item.forceable ? "force" : item.rebuild ? "rebuild"
             : item.installed && !item.updateAvailable ? "reinstall" : "install")
    }
    function startUninstall(item) { review([item.id], {}, "remove") }
    function previewLogin(item) { loginAnimationPreview.showSettings(appearanceValues(item), loginPreviewOption(item).choices) }
    function showScript(id) {
        scriptDialog.text = "Loading…"
        scriptDialog.open()
        store.loadScript(id)
    }
    function canCustomize(item) { return !!item && item.installed && (item.customize || []).length > 0 }
    function appearanceValues(item) {
        const saved = store.customValues(item.id)
        const values = {}
        for (const option of item.customize || [])
            values[option.key] = saved[option.key] !== undefined ? saved[option.key] : (option.default ?? "")
        return values
    }
    function loginPreviewOption(item) {
        return item.path === "theme/notch-login"
            ? (item.customize || []).find(option => option.preview === "loginAnimation") : undefined
    }
    function openAppearance(item) { appearanceDialog.load(item); appearanceDialog.open(); }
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

    Shortcut { sequences: [StandardKey.Find]; onActivated: (root.compact ? compactSearch : searchBox).forceActiveFocus() }
    Shortcut { sequences: [StandardKey.Back]; enabled: !!root.selected; onActivated: root.back() }

    Timer { id: restartTimer; interval: 1500; onTriggered: store.restart() }

    onClosing: close => {
        if (!store.job || store.job === "self-update") return
        close.accepted = false
        logDialog.open()
        showPassiveNotification("Wait for the current change to finish before closing Setup Store.")
    }

    pageStack.globalToolBar.style: Kirigami.ApplicationHeaderStyle.None
    pageStack.initialPage: Kirigami.Page {
        title: "Setup Store"
        padding: 0

        globalToolBarStyle: Kirigami.ApplicationHeaderStyle.None
        header: QQC2.ToolBar {
            implicitHeight: Kirigami.Units.gridUnit * 2.8
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Kirigami.Units.largeSpacing * 2
                anchors.rightMargin: Kirigami.Units.largeSpacing
                spacing: Kirigami.Units.mediumSpacing
                Kirigami.Icon {
                    source: "plasmadiscover"
                    fallback: "system-software-install"
                    Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                    Layout.preferredHeight: Layout.preferredWidth
                }
                QQC2.Label {
                    text: "Setup Store"
                    font.pixelSize: Kirigami.Units.gridUnit
                    font.weight: Font.DemiBold
                    Layout.fillWidth: true
                }
                QQC2.ToolButton {
                    icon.name: "view-refresh"
                    text: "Refresh"
                    display: root.compact ? QQC2.AbstractButton.IconOnly : QQC2.AbstractButton.TextBesideIcon
                    QQC2.ToolTip.visible: hovered && root.compact
                    QQC2.ToolTip.text: text
                    enabled: !store.loading && store.job === ""
                    onClicked: store.refresh()
                }
                QQC2.ToolButton {
                    icon.name: "download"
                    text: "Download all…"
                    QQC2.ToolTip.visible: hovered
                    QQC2.ToolTip.text: "Choose one publisher and review its items"
                    enabled: !store.job && !store.loading && root.pendingItems.length > 0
                    onClicked: downloadAllDialog.open()
                }
                QQC2.ToolButton {
                    objectName: "openPublish"
                    icon.name: "cloud-upload"
                    text: "Publish"
                    enabled: !store.loading && !store.job
                    onClicked: publishDialog.open()
                }
                QQC2.ToolButton {
                    visible: !store.localCatalog
                    icon.name: "application-menu"
                    text: "More"
                    display: QQC2.AbstractButton.IconOnly
                    onClicked: moreMenu.popup()
                    QQC2.Menu {
                        id: moreMenu
                        QQC2.MenuItem {
                            icon.name: "system-software-update"
                            text: store.appUpdate.available ? "Update app" : "Check for app update"
                            enabled: !store.job && !store.appUpdate.checking
                            onTriggered: {
                                if (store.appUpdate.available) root.startSelfUpdate()
                                else { root.manualAppCheck = true; store.checkAppUpdate() }
                            }
                        }
                        QQC2.MenuItem {
                            icon.name: "internet-services"
                            text: "Repository"
                            onTriggered: Qt.openUrlExternally("https://github.com/" + store.repo)
                        }
                    }
                }
            }
        }

        RowLayout {
            anchors.fill: parent
            spacing: 0

            // ------------------------------------------------ sidebar
            Rectangle {
                Layout.fillHeight: true
                Layout.preferredWidth: Kirigami.Units.gridUnit * (root.compact ? 3 : 12)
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
                            objectName: "searchField"
                            visible: !root.compact
                            placeholderText: "Search catalog"
                            Accessible.name: "Search catalog"
                            Layout.fillWidth: true
                            Layout.margins: Kirigami.Units.smallSpacing
                            onTextChanged: {
                                root.search = text
                                if (text && root.selected) { root.selected = null; root.history = [] }
                            }
                        }
                        Item { implicitHeight: Kirigami.Units.largeSpacing }
                        SideEntry { key: "discover"; label: "Discover"; iconName: "compass-symbolic" }
                        SideEntry { key: "themes"; label: "Complete Themes"; iconName: "color-management-symbolic"; count: root.themeCount }
                        SideEntry { key: "components"; label: "Components"; iconName: "view-list-icons-symbolic"; count: root.componentCount }
                        Item { implicitHeight: Kirigami.Units.smallSpacing }
                        Kirigami.Separator { Layout.fillWidth: true }
                        Item { implicitHeight: Kirigami.Units.smallSpacing }
                        SideEntry { key: "installed"; label: "Installed"; iconName: "checkmark"; count: root.installedCount }
                        SideEntry { key: "updates"; label: "Updates"; iconName: "system-software-update"; count: root.updateCount; highlightCount: root.updateCount > 0 }
                        Item { implicitHeight: Kirigami.Units.largeSpacing }
                        Kirigami.ListSectionHeader { text: "Tools"; visible: !root.compact; Layout.fillWidth: true }
                        SideEntry { key: "appearance"; label: "Customize"; iconName: "configure-symbolic"; count: store.items.filter(root.canCustomize).length }
                        SideEntry { key: "community"; label: "Community"; iconName: "system-users"; count: root.communityCount; visible: root.communityCount > 0 }
                        QQC2.Label {
                            Layout.fillWidth: true
                            Layout.margins: Kirigami.Units.smallSpacing
                            visible: !root.compact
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
                    objectName: "recoveryBanner"
                    Layout.fillWidth: true
                    Layout.margins: Kirigami.Units.smallSpacing
                    visible: store.recoveryRequired
                    type: Kirigami.MessageType.Warning
                    text: "An installation is unfinished. If no other copy of Setup Store is running, restore the saved files before making changes."
                    actions: Kirigami.Action {
                        text: "Review recovery"
                        icon.name: "edit-undo"
                        onTriggered: recoveryDialog.open()
                    }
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

                Kirigami.SearchField {
                    visible: root.compact
                    id: compactSearch
                    Layout.fillWidth: true
                    Layout.margins: Kirigami.Units.smallSpacing
                    placeholderText: "Search catalog"
                    text: searchBox.text
                    onTextEdited: searchBox.text = text
                    Accessible.name: "Search catalog"
                }
                Loader {
                    id: detailsLoader
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    active: !!root.selected
                    visible: active
                    sourceComponent: ItemDetails { app: root; backend: store; entry: root.selected || ({}) }
                }
                ColumnLayout {
                    visible: !root.selected
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: Kirigami.Units.largeSpacing
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: Kirigami.Units.largeSpacing * 1.7
                        Layout.leftMargin: Kirigami.Units.largeSpacing * 2
                        Layout.rightMargin: Kirigami.Units.largeSpacing * 2
                        spacing: Kirigami.Units.mediumSpacing
                        RowLayout {
                            Layout.fillWidth: true
                            QQC2.Label {
                                text: root.activeSection()
                                font.pixelSize: Kirigami.Units.gridUnit * 1.32
                                font.weight: Font.DemiBold
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }
                            QQC2.BusyIndicator {
                                running: store.loading
                                visible: running
                                implicitWidth: 24
                                implicitHeight: 24
                            }
                            QQC2.Label {
                                visible: !root.galleryView
                                text: root.shownItems.length === 1 ? "1 item" : root.shownItems.length + " items"
                                opacity: 0.7
                            }
                            QQC2.Button {
                                visible: root.filter === "updates" && root.updateCount > 0
                                text: "Update all"
                                enabled: store.job === "" && !store.loading && root.safeUpdates.length > 0
                                onClicked: root.review(root.safeUpdates, {}, "update-all")
                            }
                            QQC2.Button {
                                flat: true
                                visible: root.filtered
                                text: "Clear filters"
                                icon.name: "edit-clear"
                                onClicked: root.clearFilters()
                            }
                        }
                        QQC2.Button {
                            visible: !!root.bundle
                            text: root.bundle?.name || ""
                            icon.name: "go-previous"
                            flat: true
                            onClicked: root.openDetails(root.bundle)
                        }
                        QQC2.Label {
                            Layout.fillWidth: true
                            visible: root.filter === "updates" && root.updateCount > root.safeUpdates.length
                            text: "Review layout changes and compatibility issues individually. Update all skips these items."
                            wrapMode: Text.Wrap
                            color: Kirigami.Theme.neutralTextColor
                        }
                        Flow {
                            visible: !["discover", "appearance"].includes(root.filter)
                            Layout.fillWidth: true
                            Layout.preferredHeight: implicitHeight
                            spacing: Kirigami.Units.mediumSpacing
                            FilterBox {
                                visible: root.filter === "components"
                                model: root.categories
                                value: root.categoryFilter
                                Accessible.name: "Category"
                                onActivated: root.categoryFilter = currentValue
                            }
                            FilterBox {
                                visible: root.filter === "components"
                                model: [{label: "Any status", value: ""}, {label: "Installed", value: "yes"},
                                        {label: "Not installed", value: "no"}, {label: "Updates available", value: "updates"}]
                                value: root.statusFilter
                                Accessible.name: "Installation status"
                                onActivated: root.statusFilter = currentValue
                            }
                            FilterBox {
                                model: [{label: "All systems", value: ""}, {label: "Compatible", value: "yes"},
                                        {label: "Unsupported", value: "no"}]
                                value: root.compatibilityFilter
                                Accessible.name: "Compatibility"
                                onActivated: root.compatibilityFilter = currentValue
                            }
                            FilterBox {
                                model: root.authors
                                value: root.authorFilter
                                Accessible.name: "Author"
                                onActivated: root.authorFilter = currentValue
                            }
                            FilterBox {
                                model: root.publishers
                                value: root.publisherFilter
                                Accessible.name: "Publisher"
                                onActivated: root.publisherFilter = currentValue
                            }
                            FilterBox {
                                model: [{label: "Featured", value: "featured"}, {label: "Name", value: "name"},
                                        {label: "Updates first", value: "updates"}, {label: "Installed first", value: "installed"}]
                                value: root.sortOrder
                                Accessible.name: "Sort items"
                                onActivated: root.sortOrder = currentValue
                            }
                        }
                    }
                    QQC2.ScrollView {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.leftMargin: Kirigami.Units.largeSpacing * 1.3
                        Layout.rightMargin: Kirigami.Units.largeSpacing * 1.3
                        GridView {
                            id: grid
                            objectName: "catalogGrid"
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
                            readonly property int columns: Math.max(1, Math.floor(width / (Kirigami.Units.gridUnit * 15.3)))
                            cellWidth: Math.floor(width / columns)
                            cellHeight: Kirigami.Units.gridUnit * (root.galleryView ? 15.1 : 9)
                            header: ColumnLayout {
                                width: grid.width
                                spacing: Kirigami.Units.largeSpacing
                                onHeightChanged: Qt.callLater(grid.positionAtCatalogStart)
                                Repeater {
                                    model: root.spotlights
                                    delegate: ThemeSpotlight {
                                        required property var modelData
                                        objectName: "theme-" + modelData.id
                                        Layout.fillWidth: true
                                        Layout.margins: Kirigami.Units.mediumSpacing
                                        featured: root.galleryView
                                        entry: modelData
                                        onClicked: root.openDetails(modelData, previewIndex)
                                    }
                                }
                                RowLayout {
                                    visible: root.galleryView && root.catalogRows.length > 0
                                    Layout.fillWidth: true
                                    Layout.margins: Kirigami.Units.mediumSpacing
                                    QQC2.Label { text: "Featured components"; font.pixelSize: Kirigami.Units.gridUnit; font.weight: Font.DemiBold; Layout.fillWidth: true }
                                    QQC2.Button {
                                        text: "See all"
                                        flat: true
                                        icon.name: "go-next"
                                        onClicked: root.navigate("components")
                                    }
                                }
                            }
                            Kirigami.PlaceholderMessage {
                                anchors.centerIn: parent
                                width: parent.width - Kirigami.Units.gridUnit * 4
                                visible: root.shownItems.length === 0
                                icon.name: store.loading ? "view-refresh" : root.filter === "updates" ? "emblem-checked" : "edit-find"
                                text: store.loading ? "Loading catalog…" : root.filtered ? "No matches"
                                     : root.filter === "updates" ? "Everything is up to date"
                                     : root.filter === "installed" ? "Your library is empty"
                                     : root.filter === "appearance" ? "No customizable items installed" : "Nothing here yet"
                                helpfulAction: Kirigami.Action {
                                    text: root.filtered ? "Clear filters" : "Explore components"
                                    visible: !store.loading && (root.filtered || root.filter !== "components")
                                    onTriggered: root.filtered ? root.clearFilters() : root.navigate("components")
                                }
                            }
                            delegate: Item {
                                id: cell
                                required property var modelData
                                width: grid.cellWidth
                                height: grid.cellHeight
                                MarketCard {
                                    anchors.fill: parent
                                    anchors.margins: Kirigami.Units.mediumSpacing
                                    entry: cell.modelData
                                    gallery: root.galleryView
                                    library: root.filter === "installed"
                                    busy: store.job !== "" || store.loading
                                    onClicked: root.openDetails(entry)
                                    onManage: root.startInstall(entry)
                                    onCustomize: root.openAppearance(entry)
                                    onReapplyWifi: root.reapplyWifi(entry)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    component FilterBox: QQC2.ComboBox {
        property string value
        width: Kirigami.Units.gridUnit * 7.5
        textRole: "label"
        valueRole: "value"
        currentIndex: Math.max(0, model.findIndex(option => option.value === value))
    }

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
                : entry.hovered ? Qt.alpha(Kirigami.Theme.textColor, 0.075) : "transparent"
            border.color: entry.activeFocus ? Kirigami.Theme.highlightColor : "transparent"
        }
        objectName: "nav-" + key
        implicitHeight: Kirigami.Units.gridUnit * 2.1
        onClicked: app.navigate(key)
        Accessible.name: label
        QQC2.ToolTip.visible: root.compact && hovered
        QQC2.ToolTip.text: label
        contentItem: RowLayout {
            spacing: Kirigami.Units.smallSpacing
            Kirigami.Icon {
                source: entry.iconName
                fallback: "applications-other"
                implicitWidth: Kirigami.Units.iconSizes.smallMedium
                implicitHeight: implicitWidth
                isMask: true
                color: entry.selected ? Kirigami.Theme.linkColor : Kirigami.Theme.textColor
            }
            QQC2.Label { visible: !root.compact; text: entry.label; Layout.fillWidth: true; elide: Text.ElideRight }
            QQC2.Label {
                text: entry.count
                visible: !root.compact && entry.count > 0
                opacity: entry.highlightCount ? 1 : 0.6
                color: entry.highlightCount ? Kirigami.Theme.highlightColor : Kirigami.Theme.textColor
                font.bold: entry.highlightCount
            }
        }
    }

    ReviewDialog { id: reviewDialog; app: root; backend: store }

    Kirigami.Dialog {
        id: recoveryDialog
        title: "Restore interrupted changes"
        preferredWidth: Kirigami.Units.gridUnit * 28
        maximumWidth: Kirigami.Units.gridUnit * 30
        padding: Kirigami.Units.largeSpacing * 2
        standardButtons: Kirigami.Dialog.Cancel
        customFooterActions: Kirigami.Action {
            text: "Restore saved files"
            icon.name: "edit-undo"
            enabled: !store.job && store.recoveryRequired
            onTriggered: {
                recoveryDialog.close()
                root.openLog()
                store.recoverInstallation()
            }
        }
        ColumnLayout {
            QQC2.Label {
                Layout.fillWidth: true
                text: "This restores the files and settings saved before the interrupted operation. Changes you made to those files since then will be lost."
                wrapMode: Text.WordWrap
            }
            QQC2.Label {
                Layout.fillWidth: true
                text: "If the operation replaced panels, Plasma will restart and restore the saved layout. System packages stay installed."
                wrapMode: Text.WordWrap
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

    PublishDialog { id: publishDialog; app: root; backend: store }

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
        readonly property var chosen: publisherItems.filter(i => root.supported(i) && !i.confirmation && (picked[i.id] ?? !i.manual))
        function toggle(id) {
            const p = Object.assign({}, picked)
            p[id] = !(picked[id] ?? !root.itemFor(id).manual)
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
                    root.review(ids, {}, "bulk")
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
                            readonly property var lacks: modelData.issues
                            Layout.fillWidth: true
                            icon.name: modelData.icon.indexOf("/") === -1 ? modelData.icon : ""
                            icon.source: modelData.icon.indexOf("/") !== -1 ? modelData.icon : ""
                            text: modelData.name + (modelData.installed ? "  (update)" : "")
                                  + (lacks.length ? "  · " + lacks.join(", ") : modelData.confirmation ? "  ·  Review separately" : "")
                            enabled: !modelData.confirmation && lacks.length === 0
                            checked: enabled && (downloadAllDialog.picked[modelData.id] ?? !modelData.manual)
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
            settings.background = typeof settings.background === "string" && settings.background.startsWith("/")
                ? "file://" + settings.background : ""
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
                    height: 800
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
            if (dashboard) return editorTabs.currentIndex === 0
                ? false
                : !["cardLayout", "dashboardTabs", "dashboardScale"].includes(option.key)
            if (login) return (editorTabs.currentIndex === 1) === ["motion", "unlockStyle"].includes(option.key)
            return true
        })
        title: dashboard ? "Customize Dashboard" : login ? "Customize Login & Lock Screen"
            : it ? "Customize " + it.name : "Customize"
        preferredWidth: Kirigami.Units.gridUnit * (dashboard || login ? 43 : 30)
        preferredHeight: Kirigami.Units.gridUnit * (login || dashboard ? 34
            : Math.min(34, 10 + visibleOptions.length * 4))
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

            GridLayout {
                Layout.fillWidth: true
                visible: appearanceDialog.visibleOptions.length > 0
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
                        settings: appearanceDialog.values
                        showPlayback: editorTabs.currentIndex === 1
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignTop
                    spacing: Kirigami.Units.largeSpacing
                    Repeater {
                        model: appearanceDialog.visibleOptions
                        delegate: ColumnLayout {
                            id: field
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: Kirigami.Units.smallSpacing
                            QQC2.Label { text: field.modelData.label }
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
                                                source: opt.value !== "" ? "file://" + opt.value : ""
                                                sourceSize.width: 240
                                                fillMode: Image.PreserveAspectCrop
                                                asynchronous: true
                                            }
                                            QQC2.Label {
                                                anchors.fill: parent
                                                anchors.margins: 4
                                                visible: opt.value === ""
                                                horizontalAlignment: Text.AlignHCenter
                                                verticalAlignment: Text.AlignVCenter
                                                wrapMode: Text.WordWrap
                                                text: opt.modelData.emptyLabel || "Default"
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
            title: "Choose a picture"
            nameFilters: ["Pictures (*.jpg *.jpeg *.png *.webp)"]
            currentFolder: store.picturesDir
            onAccepted: appearanceDialog.set(key, decodeURIComponent(selectedFile.toString().replace("file://", "")))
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
        title: "Installation details"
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

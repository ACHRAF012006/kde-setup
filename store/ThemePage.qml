pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import QtQuick.Dialogs as Dialogs
import org.kde.kirigami as Kirigami

QQC2.ScrollView {
    id: page
    objectName: "themePage"
    required property var app
    required property var catalog
    required property var pack
    readonly property bool clean: pack?.id === "theme/clean-desktop"
    readonly property var login: clean ? app.itemFor("theme/notch-login") : null
    readonly property var amy: clean ? app.itemFor("wall/amy-dark-light") : null
    readonly property bool ready: !!pack && catalog.job === "" && !catalog.loading
    readonly property bool wide: availableWidth >= Kirigami.Units.gridUnit * 34
    property var extras: null
    property string picture: ""
    readonly property bool automatic: catalog.wallpaperColors
    property int preview: 0
    readonly property var plan: pack ? catalog.themePlan(pack.id, extras || [], extras === null)
                                     : ({rows: [], problems: [], pending: [], optional: [], packages: []})
    readonly property int currentVariant: catalog.desktop.clean && !catalog.desktop.dark ? 1 : 0
    readonly property bool changeVariant: clean && (!pack?.installed || preview !== currentVariant)
    readonly property var settings: clean ? {desktop: picture, automatic: automatic,
        variant: changeVariant ? (preview === 0 ? "dark" : "light") : ""} : ({})
    readonly property bool edited: !!picture || changeVariant
    readonly property string desktopSource: picture === "amy"
        ? amy?.previews[preview]?.url || "" : picture ? catalog.fileUrl(picture) : catalog.desktop.desktop || ""
    readonly property string pictureLabel: picture === "amy" ? "Amy · adapts to light and dark"
        : picture ? picture.split("/").pop() : "Keep current wallpaper"
    readonly property string reviewText: !pack?.installed ? "Review and install"
        : pack.updateAvailable || plan.pending.length ? "Review changes" : "Manage theme"
    readonly property var chosenRows: plan.rows.filter(row => row.selected)
    readonly property var additions: chosenRows.filter(row => !row.installed)
    readonly property var updates: chosenRows.filter(row => row.updateAvailable)

    contentWidth: availableWidth
    clip: true
    QQC2.ScrollBar.horizontal.policy: QQC2.ScrollBar.AlwaysOff

    function showShell() {
        const view = contentItem as Flickable
        if (view) view.contentY = Math.min(contentHeight - availableHeight,
            shellSection.mapToItem(view.contentItem, 0, 0).y)
    }
    function reset() {
        extras = null
        preview = clean ? currentVariant : 0
        picture = clean && !pack?.installed && !amy?.installed ? "amy" : ""
    }
    onPackChanged: Qt.callLater(reset)
    Component.onCompleted: reset()

    function toggle(id, enabled) {
        extras = enabled ? plan.optional.concat([id]) : plan.optional.filter(key => key !== id)
    }
    function status(row) {
        if (row.reason) return row.reason
        if (row.updateAvailable) return "Update " + row.installedVersion + " → " + row.version
        if (row.installed) return "Installed · " + row.installedVersion
        return row.required ? "Required" : "Optional"
    }

    component Surface: Rectangle {
        default property alias contents: inside.data
        Layout.fillWidth: true
        implicitHeight: inside.implicitHeight + 28
        color: Kirigami.Theme.alternateBackgroundColor
        radius: 12
        border.color: page.app.imageOutline
        ColumnLayout {
            id: inside
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 14
            spacing: Kirigami.Units.largeSpacing
        }
    }
    component Caption: QQC2.Label {
        Layout.fillWidth: true
        opacity: 0.78
        wrapMode: Text.WordWrap
        textFormat: Text.PlainText
    }
    component ReviewButton: QQC2.Button {
        text: page.reviewText
        icon.name: page.pack?.installed ? "configure" : "download"
        highlighted: true
        enabled: page.ready && !page.plan.problems.length
        onClicked: review.open()
    }

    ColumnLayout {
        width: page.availableWidth
        spacing: Kirigami.Units.largeSpacing
        ColumnLayout {
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.largeSpacing
            Layout.rightMargin: Kirigami.Units.largeSpacing
            Layout.bottomMargin: Kirigami.Units.largeSpacing * 2
            spacing: Kirigami.Units.largeSpacing * 1.4

            Surface {
                GridLayout {
                    Layout.fillWidth: true
                    columns: page.wide ? 2 : 1
                    columnSpacing: 20
                    rowSpacing: 12
                    Rectangle {
                        Layout.fillWidth: !page.wide
                        Layout.preferredWidth: page.wide ? Math.min(545, page.availableWidth * 0.48) : 300
                        Layout.preferredHeight: Math.min(width * 0.625, 340)
                        color: Kirigami.Theme.backgroundColor
                        radius: 8
                        clip: true
                        Image {
                            id: hero
                            objectName: "themePreview"
                            anchors.fill: parent
                            source: page.pack?.previews[page.preview]?.url || ""
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            sourceSize.width: 1440
                        }
                        QQC2.BusyIndicator { anchors.centerIn: parent; running: hero.status === Image.Loading }
                        Kirigami.Icon {
                            anchors.centerIn: parent
                            visible: hero.status === Image.Null || hero.status === Image.Error
                            source: page.pack?.icon || "preferences-desktop-theme-global"
                            width: Kirigami.Units.iconSizes.huge
                            height: width
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            enabled: hero.status === Image.Ready
                            onClicked: previewDialog.open()
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 220
                        spacing: 8
                        RowLayout {
                            Layout.fillWidth: true
                            Caption {
                                text: [page.pack?.author, "v" + page.pack?.version,
                                       page.pack?.source || "Main catalog"].filter(Boolean).join("  ·  ")
                            }
                            QQC2.ToolButton {
                                icon.name: "view-fullscreen"
                                text: "Enlarge preview"
                                display: QQC2.AbstractButton.IconOnly
                                visible: hero.status === Image.Ready
                                onClicked: previewDialog.open()
                            }
                        }
                        Kirigami.Heading {
                            level: 1
                            font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.75
                            font.weight: Font.DemiBold
                            text: page.pack?.name || ""
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                        }
                        QQC2.Label {
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            text: page.pack?.description || ""
                            textFormat: Text.PlainText
                        }
                        Flow {
                            Layout.fillWidth: true
                            Layout.preferredHeight: implicitHeight
                            visible: (page.pack?.previews.length || 0) > 1
                            spacing: 4
                            Repeater {
                                model: page.pack?.previews || []
                                delegate: QQC2.Button {
                                    required property int index
                                    required property var modelData
                                    text: modelData.label
                                    checkable: true
                                    autoExclusive: true
                                    checked: page.preview === index
                                    onClicked: page.preview = index
                                    Accessible.name: (page.clean ? "Choose " : "Preview ") + text
                                }
                            }
                        }
                        RowLayout {
                            ReviewButton { objectName: "themeReviewButton" }
                            QQC2.Button {
                                text: "Remove…"
                                flat: true
                                visible: !!page.pack?.installed
                                enabled: page.ready
                                onClicked: page.app.startUninstall(page.pack)
                            }
                        }
                        Caption {
                            text: page.plan.rows.filter(row => row.installed).length + " of " + page.plan.rows.length
                                + " components installed" + (page.pack?.installed ? "  ·  Theme installed" : "")
                        }
                    }
                }
            }

            Flow {
                Layout.fillWidth: true
                Layout.preferredHeight: implicitHeight
                visible: page.clean
                spacing: Kirigami.Units.smallSpacing
                QQC2.Button {
                    text: "Clean Shell"
                    icon.name: "preferences-desktop-plasma"
                    onClicked: page.showShell()
                }
                Repeater {
                    model: page.plan.rows.filter(row => row.id !== "theme/clean-shell" &&
                        page.app.canCustomize(page.app.itemFor(row.id)))
                    QQC2.Button {
                        required property var modelData
                        icon.name: modelData.icon
                        text: modelData.id === "setup/achref" ? "Window motion" : modelData.name
                        enabled: page.ready
                        onClicked: page.app.openAppearance(page.app.itemFor(modelData.id))
                    }
                }
            }
            Kirigami.InlineMessage {
                Layout.fillWidth: true
                visible: page.plan.problems.length > 0
                type: Kirigami.MessageType.Error
                text: page.plan.problems.join("\n")
            }
            RowLayout {
                Layout.fillWidth: true
                visible: page.clean
                Kirigami.Heading { level: 2; text: "Wallpapers & colors"; Layout.fillWidth: true }
            }
            GridLayout {
                Layout.fillWidth: true
                visible: page.clean
                columns: page.wide ? 2 : 1
                uniformCellWidths: true
                columnSpacing: Kirigami.Units.largeSpacing
                rowSpacing: columnSpacing

                Surface {
                    Layout.fillHeight: true
                    RowLayout {
                        Layout.fillWidth: true
                        Rectangle {
                            Layout.preferredWidth: Math.min(125, page.availableWidth * (page.wide ? 0.14 : 0.25))
                            Layout.preferredHeight: 76
                            color: Kirigami.Theme.backgroundColor
                            radius: 6
                            Image {
                                anchors.fill: parent
                                source: page.desktopSource
                                asynchronous: true
                                fillMode: Image.PreserveAspectCrop
                                sourceSize.width: 320
                            }
                            Kirigami.Icon {
                                anchors.centerIn: parent
                                source: "preferences-desktop-wallpaper"
                                visible: !page.desktopSource
                            }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            Kirigami.Heading { level: 4; text: "Desktop wallpaper" }
                            Caption {
                                text: page.pictureLabel
                                maximumLineCount: 2
                                elide: Text.ElideMiddle
                            }
                        }
                    }
                    Flow {
                        Layout.fillWidth: true
                        Layout.preferredHeight: implicitHeight
                        spacing: 4
                        QQC2.Button {
                            objectName: "chooseDesktopPicture"
                            text: "Choose…"
                            icon.name: "document-open"
                            onClicked: chooseDesktop.open()
                        }
                        QQC2.Button {
                            text: "Use Amy"
                            flat: true
                            enabled: page.picture !== "amy"
                            onClicked: page.picture = "amy"
                        }
                        QQC2.Button {
                            text: "Keep current"
                            flat: true
                            enabled: !!page.picture
                            onClicked: page.picture = ""
                        }
                    }
                }

                Surface {
                    Layout.fillHeight: true
                    RowLayout {
                        Layout.fillWidth: true
                        Rectangle {
                            Layout.preferredWidth: Math.min(125, page.availableWidth * (page.wide ? 0.14 : 0.25))
                            Layout.preferredHeight: 76
                            radius: 6
                            gradient: Gradient {
                                GradientStop { position: 0; color: "#101418" }
                                GradientStop { position: 1; color: "#102739" }
                            }
                            Image {
                                anchors.fill: parent
                                source: page.catalog.fileUrl((page.catalog.desktop.login || "").replace(/background[.]mp4$/, "background.jpg"))
                                fillMode: Image.PreserveAspectCrop
                                sourceSize.width: 320
                                asynchronous: true
                                cache: false
                            }
                            Kirigami.Icon {
                                anchors.centerIn: parent
                                source: "system-lock-screen"
                                color: "white"
                                isMask: true
                                implicitWidth: 22
                                implicitHeight: 22
                            }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            Kirigami.Heading { level: 4; text: "Login & lock" }
                            Caption {
                                text: page.login?.installed ? "Separate from the desktop."
                                    : "Optional · requires SDDM."
                            }
                        }
                    }
                    QQC2.Button {
                        objectName: "editLoginPicture"
                        text: page.login?.installed ? "Change login background…" : "View login setup…"
                        icon.name: "preferences-system-login"
                        enabled: page.ready && !!page.login
                        onClicked: page.login.installed ? page.app.openAppearance(page.login) : page.app.openDetails(page.login)
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                visible: page.clean
                WallpaperColors { catalog: page.catalog }
                QQC2.Button {
                    objectName: "applyDesktop"
                    visible: !!page.pack?.installed
                    enabled: page.ready && page.edited
                    text: "Apply desktop"
                    icon.name: "dialog-ok-apply"
                    onClicked: page.app.applyDesktop(page.pack.id, page.settings)
                }
            }
            Surface {
                id: shellSection
                visible: page.clean && !!page.app.itemFor("theme/clean-shell")
                CleanShell {
                    Layout.fillWidth: true
                    app: page.app
                    shell: page.app.itemFor("theme/clean-shell")
                    activeRoles: page.catalog.desktop.shell || ({})
                    wide: page.wide
                    ready: page.ready
                }
            }
            Kirigami.Separator { Layout.fillWidth: true }
            RowLayout {
                Layout.fillWidth: true
                Kirigami.Heading {
                    level: 2
                    Layout.fillWidth: true
                    text: "Components"
                }
                Caption {
                    Layout.fillWidth: false
                    text: page.chosenRows.length + " of " + page.plan.rows.length + " selected"
                }
            }
            Flow {
                Layout.fillWidth: true
                Layout.preferredHeight: implicitHeight
                spacing: 6
                QQC2.Button { text: "Core only"; onClicked: page.extras = [] }
                QQC2.Button { text: "Recommended"; onClicked: page.extras = page.pack.recommended.filter(
                        key => page.plan.rows.some(row => row.id === key && !row.reason)) }
                QQC2.Button {
                    text: "All compatible"
                    objectName: "selectAllCompatible"
                    onClicked: page.extras = page.plan.rows.filter(row => !row.reason && page.pack.optional.includes(row.id)).map(row => row.id)
                }
            }
            Caption { text: "Select extras to include. Clearing a check leaves installed components in place." }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Repeater {
                    model: page.plan.rows
                    delegate: RowLayout {
                        id: componentRow
                        required property var modelData
                        readonly property var member: page.app.itemFor(modelData.id)
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.largeSpacing
                        QQC2.CheckBox {
                            objectName: "select-" + componentRow.modelData.id
                            Accessible.name: componentRow.modelData.name
                            enabled: !componentRow.modelData.required && !componentRow.modelData.reason && page.ready
                            checked: componentRow.modelData.selected
                            onClicked: page.toggle(componentRow.modelData.id, checked)
                        }
                        Kirigami.Icon {
                            implicitHeight: 24
                            implicitWidth: 24
                            source: componentRow.modelData.icon
                            fallback: "package-x-generic"
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            QQC2.Label {
                                Layout.fillWidth: true
                                text: componentRow.modelData.name
                                font.bold: true
                                wrapMode: Text.WordWrap
                            }
                            Caption {
                                text: page.status(componentRow.modelData)
                                color: componentRow.modelData.reason ? Kirigami.Theme.neutralTextColor
                                    : componentRow.modelData.installed ? Kirigami.Theme.positiveTextColor : Kirigami.Theme.textColor
                            }
                            Caption {
                                visible: !!text
                                text: componentRow.modelData.notice
                            }
                            Item { implicitHeight: 4 }
                        }
                        QQC2.ToolButton {
                            visible: page.app.canCustomize(componentRow.member)
                            display: QQC2.AbstractButton.IconOnly
                            icon.name: "configure"
                            text: "Customize " + componentRow.modelData.name
                            onClicked: page.app.openAppearance(componentRow.member)
                        }
                        QQC2.ToolButton {
                            text: "Details for " + componentRow.modelData.name
                            display: QQC2.AbstractButton.IconOnly
                            icon.name: "go-next"
                            onClicked: page.app.openDetails(componentRow.member)
                        }
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                ReviewButton {}
                Item { Layout.fillWidth: true }
                QQC2.Button {
                    text: "Theme script"
                    flat: true
                    icon.name: "text-x-script"
                    onClicked: page.app.showScript(page.pack.id)
                }
            }
        }
    }

    Dialogs.FileDialog {
        id: chooseDesktop
        title: "Choose a desktop wallpaper"
        nameFilters: ["Pictures (*.jpg *.jpeg *.png *.webp *.avif)"]
        currentFolder: page.catalog.picturesDir
        onAccepted: page.picture = page.catalog.localPath(selectedFile)
    }
    Kirigami.Dialog {
        id: previewDialog
        title: page.pack?.previews[page.preview]?.label || "Theme preview"
        preferredWidth: page.app.width * 0.86
        standardButtons: Kirigami.Dialog.Close
        Item {
            implicitHeight: Math.min(page.app.width * 0.54, page.app.height * 0.68)
            Image {
                anchors.fill: parent
                source: hero.source
                fillMode: Image.PreserveAspectFit
                sourceSize.width: 1440
            }
        }
    }
    Kirigami.Dialog {
        id: review
        objectName: "themeReview"
        title: "Review " + (page.pack?.name || "theme")
        preferredWidth: Kirigami.Units.gridUnit * 36
        preferredHeight: Kirigami.Units.gridUnit * 31
        padding: Kirigami.Units.largeSpacing * 2
        standardButtons: Kirigami.Dialog.Cancel
        customFooterActions: Kirigami.Action {
            text: page.pack?.installed ? "Apply changes" : "Install complete theme"
            icon.name: "download"
            enabled: page.ready && !page.plan.problems.length
            onTriggered: {
                review.close()
                page.app.installTheme(page.pack.id, page.plan, page.settings)
            }
        }
        ColumnLayout {
            spacing: Kirigami.Units.largeSpacing
            Kirigami.Heading {
                Layout.fillWidth: true
                level: 3
                text: page.additions.length + " new   ·   " + page.updates.length + " updates   ·   "
                    + (page.chosenRows.length - page.plan.pending.length) + " unchanged"
                wrapMode: Text.WordWrap
            }
            QQC2.Label {
                Layout.fillWidth: true
                visible: page.clean
                text: (page.changeVariant ? (page.preview === 0 ? "Clean Dark" : "Clean Light") + " · " : "")
                    + page.pictureLabel + (page.picture ? " on all screens." : ".")
                    + (page.automatic ? " Colors will follow the main wallpaper." : " Use fixed colors.")
                    + (page.plan.optional.includes("theme/clean-shell") && !page.pack?.chosen?.includes("theme/clean-shell") ? " Apply Clean Shell to panels and the task switcher." : "")
                wrapMode: Text.WordWrap
            }
            Kirigami.InlineMessage {
                Layout.fillWidth: true
                visible: !!text
                type: Kirigami.MessageType.Warning
                text: page.chosenRows.filter(row => row.notice && page.plan.pending.includes(row.id))
                    .map(row => row.name + " — " + row.notice).join("\n")
            }
            QQC2.Label {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                visible: page.plan.packages.length > 0
                text: "Packages checked before installation\n" + page.plan.packages.join(", ")
                    + "\nMissing packages may require administrator approval."
            }
            Caption {
                text: "Only new or changed components run their installers. Nothing will be uninstalled."
            }
            Repeater {
                model: page.chosenRows
                delegate: RowLayout {
                    id: reviewed
                    required property var modelData
                    Layout.fillWidth: true
                    QQC2.Label {
                        Layout.fillWidth: true
                        text: reviewed.modelData.name + (reviewed.modelData.required ? "" : " · optional")
                        wrapMode: Text.WordWrap
                    }
                    QQC2.Label {
                        text: reviewed.modelData.updateAvailable ? page.status(reviewed.modelData)
                            : reviewed.modelData.installed ? "Keep " + reviewed.modelData.installedVersion
                            : "Install " + reviewed.modelData.version
                    }
                }
            }
        }
    }
}

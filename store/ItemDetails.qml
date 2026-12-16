pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami

ColumnLayout {
    id: page
    objectName: "itemDetails"
    required property var app
    required property var backend
    required property var entry
    property var picked: []
    readonly property bool busy: page.backend.job !== "" || page.backend.loading
    readonly property var members: (entry.requires || []).concat(entry.optional || [])
    readonly property var options: picked.filter(id => entry.optional.includes(id))
    readonly property var selection: ({[entry.id]: options})
    readonly property bool changedExtras: !!entry.isPack && !!entry.installed
        && JSON.stringify(options) !== JSON.stringify(entry.selectedOptional || [])
    readonly property int gutter: Math.max(Kirigami.Units.largeSpacing * 2, (width - 1100) / 2)
    function reset() {
        picked = (entry.requires || []).concat(entry.selectedOptional || [])
        const viewport = scroll.contentItem as Flickable
        if (viewport) viewport.contentY = 0
    }
    function toggle(id, state) {
        picked = state ? picked.concat([id]) : picked.filter(member => member !== id)
    }
    function saveView() {
        const viewport = scroll.contentItem as Flickable
        return {id: entry.id, picked: [...picked], photo: gallery.photoIndex, y: viewport?.contentY || 0}
    }
    function restoreView(view) {
        if (view.picked) picked = view.picked.filter(id => members.includes(id))
        if (view.photo >= 0 && view.photo < entry.previews.length) gallery.photoIndex = view.photo
        const viewport = scroll.contentItem as Flickable
        if (viewport && view.y) viewport.contentY = Math.max(0, Math.min(view.y, viewport.contentHeight - viewport.height))
    }
    function chooseComponents() {
        const viewport = scroll.contentItem as Flickable
        if (viewport) viewport.contentY = Math.max(0, Math.min(componentControls.y - Kirigami.Units.largeSpacing,
                                                              viewport.contentHeight - viewport.height))
    }
    onEntryChanged: if (scroll && entry) reset()
    Component.onCompleted: reset()
    spacing: 0

    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.largeSpacing
        Layout.rightMargin: Kirigami.Units.largeSpacing
        Layout.topMargin: Kirigami.Units.mediumSpacing
        Layout.bottomMargin: Kirigami.Units.mediumSpacing
        Controls.ToolButton {
            objectName: "detailsBack"
            text: "Back"
            icon.name: "go-previous"
            display: page.width < 520 ? Controls.AbstractButton.IconOnly : Controls.AbstractButton.TextBesideIcon
            onClicked: page.app.back()
        }
        Item { Layout.fillWidth: true }
        Controls.Button {
            objectName: "chooseComponents"
            visible: !!page.entry.isPack && !page.entry.removed
            text: "Choose components"
            icon.name: "view-list-icons"
            flat: true
            display: page.width < 690 ? Controls.AbstractButton.IconOnly : Controls.AbstractButton.TextBesideIcon
            Controls.ToolTip.visible: hovered && page.width < 690
            Controls.ToolTip.text: text
            onClicked: page.chooseComponents()
        }
        Controls.Button {
            visible: page.entry.installed && !page.entry.removed && page.entry.customize.length > 0
            enabled: !page.busy
            text: "Customize"
            icon.name: "preferences-desktop-theme"
            onClicked: page.app.openAppearance(page.entry)
        }
        Controls.Button {
            visible: page.entry.installed
            enabled: !page.busy
            text: page.entry.confirmation ? "Restore" : "Uninstall"
            icon.name: page.entry.confirmation ? "edit-undo" : "edit-delete"
            onClicked: page.app.startUninstall(page.entry)
        }
        Controls.Button {
            objectName: "installItem"
            visible: !page.entry.removed && (page.entry.compatible || page.entry.switchable || page.entry.forceable || page.changedExtras)
            enabled: !page.busy
            text: page.changedExtras ? "Review changes" : page.entry.switchable ? (page.entry.isPack ? "Switch theme…" : "Review replacement…")
                : !page.entry.compatible ? "Force install" : page.entry.rebuild ? "Rebuild"
                : page.entry.isPack ? (page.entry.installed ? (page.entry.updateAvailable ? "Update Complete Theme" : "Review changes") : "Install Complete Theme")
                : page.entry.updateAvailable ? "Update" : page.entry.installed ? "Reinstall" : "Install"
            highlighted: !page.entry.installed || page.entry.updateAvailable
            icon.name: !page.entry.compatible && !page.changedExtras ? "dialog-warning" : page.entry.installed ? "view-refresh" : "download"
            onClicked: page.entry.isPack
                ? page.app.review([page.entry.id], page.selection, page.entry.forceable && !page.changedExtras ? "force" : "install")
                : page.app.startInstall(page.entry)
        }
    }
    Kirigami.Separator { Layout.fillWidth: true }

    Controls.ScrollView {
        id: scroll
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        contentWidth: availableWidth
        Controls.ScrollBar.horizontal.policy: Controls.ScrollBar.AlwaysOff
        ColumnLayout {
            x: page.gutter
            width: scroll.availableWidth - page.gutter * 2
            spacing: Kirigami.Units.largeSpacing * 1.4
            Item { implicitHeight: Kirigami.Units.smallSpacing }
            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.largeSpacing * 1.5
                Kirigami.Icon {
                    source: page.entry.icon
                    fallback: "package-x-generic"
                    implicitWidth: Kirigami.Units.iconSizes.large
                    implicitHeight: implicitWidth
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing
                    Kirigami.Heading {
                        Layout.fillWidth: true
                        level: 1
                        text: page.entry.name
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                    }
                    Controls.Label {
                        Layout.fillWidth: true
                        text: [page.entry.categoryLabel, page.entry.author, page.entry.version ? "v" + page.entry.version : "",
                                page.entry.license].filter(Boolean).join("   ·   ")
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        opacity: 0.76
                    }
                    Controls.Label {
                        Layout.fillWidth: true
                        visible: page.entry.installed
                        text: "Installed " + (page.entry.installedVersion || "locally")
                            + (page.entry.removed ? "  ·  No longer listed" : "  ·  Available " + page.entry.version)
                            + (page.entry.rebuild ? "  ·  Rebuild needed" : page.entry.updateAvailable ? "  ·  Update available" : "")
                        color: page.entry.updateAvailable ? Kirigami.Theme.neutralTextColor : Kirigami.Theme.positiveTextColor
                        wrapMode: Text.Wrap
                    }
                }
            }
            Kirigami.InlineMessage {
                Layout.fillWidth: true
                type: Kirigami.MessageType.Warning
                visible: !page.entry.compatible
                text: (page.entry.issues || []).join("\n")
            }
            CatalogPreview {
                id: gallery
                Layout.fillWidth: true
                visible: page.entry.previews.length > 0 || page.entry.layoutPreviews.length > 0
                images: page.entry.previews
                layouts: page.entry.layoutPreviews
                large: page.entry.isPack
            }
            Controls.Label {
                Layout.fillWidth: true
                text: page.entry.description
                textFormat: Text.PlainText
                wrapMode: Text.WordWrap
                lineHeight: 1.16
            }
            GridLayout {
                Layout.fillWidth: true
                columns: width >= 660 ? 3 : width >= 440 ? 2 : 1
                rowSpacing: Kirigami.Units.largeSpacing
                columnSpacing: Kirigami.Units.largeSpacing
                Repeater {
                    model: page.entry.support || []
                    delegate: ColumnLayout {
                        id: attribute
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredWidth: 180
                        Layout.alignment: Qt.AlignTop
                        spacing: 3
                        Controls.Label { text: attribute.modelData.label; font: Kirigami.Theme.smallFont; opacity: 0.68 }
                        Controls.Label {
                            Layout.fillWidth: true
                            text: attribute.modelData.value
                            font.weight: Font.Medium
                            textFormat: Text.PlainText
                            wrapMode: Text.WordWrap
                        }
                    }
                }
            }
            Controls.Label {
                Layout.fillWidth: true
                visible: page.entry.support.length > 0 && !!page.entry.detected
                text: {
                    const os = page.entry.detected || {}
                    return "Detected  ·  " + [os.distribution, os.plasma ? "Plasma " + os.plasma : "",
                        os.kwin ? "KWin " + os.kwin : "", os.session, os.renderer].filter(Boolean).join("  ·  ")
                }
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                opacity: 0.75
            }
            RowLayout {
                visible: !!page.entry.automatic
                Layout.fillWidth: true
                Controls.Label {
                    Layout.fillWidth: true
                    text: "Installed as a dependency. It can be removed with the last item that needs it."
                    wrapMode: Text.Wrap
                }
                Controls.Button {
                    text: "Keep independently"
                    enabled: !page.busy && page.entry.compatible
                    onClicked: page.app.review([page.entry.id], {}, "selected")
                }
            }
            Flow {
                id: componentControls
                visible: page.entry.isPack && !page.entry.removed
                Layout.fillWidth: true
                Layout.preferredHeight: implicitHeight
                spacing: Kirigami.Units.mediumSpacing
                Controls.Button {
                    objectName: "installSelection"
                    text: "Install Selected Components (" + page.picked.length + ")"
                    icon.name: "download"
                    enabled: !page.busy && page.picked.length > 0
                    onClicked: page.app.review(page.picked, {}, "selected")
                }
                Controls.Button {
                    text: "View Individual Components"
                    icon.name: "view-list-icons"
                    onClicked: page.app.viewMembers(page.entry)
                }
                Controls.Button {
                    text: page.picked.length > 0 ? "Clear selection" : "Select required"
                    flat: true
                    onClicked: page.picked = page.picked.length > 0 ? [] : [...page.entry.requires]
                }
            }
            Controls.Label {
                Layout.fillWidth: true
                visible: page.entry.isPack && !page.entry.removed
                text: "A complete theme always includes all required components and your checked extras. For a custom selection, check any components below. Their dependencies are included automatically."
                wrapMode: Text.WordWrap
                opacity: 0.78
            }
            MemberGroup {
                label: page.entry.isPack ? "Required components" : "Dependencies"
                ids: page.entry.requires
            }
            MemberGroup { label: "Optional components"; ids: page.entry.optional }
            MemberGroup {
                label: "Installed dependencies"
                ids: page.entry.installedDependencies || []
                selectable: false
                visible: ids.length > 0 && JSON.stringify(ids) !== JSON.stringify(page.entry.requires.concat(page.entry.selectedOptional || []))
            }
            MemberGroup { label: "Used by installed items"; ids: page.entry.usedBy || []; selectable: false }
            MemberGroup {
                label: "Used by installed themes"
                ids: (page.entry.themeOwners || []).filter(id => !(page.entry.usedBy || []).includes(id))
                selectable: false
            }
            MemberGroup {
                label: "Included in"
                ids: (page.entry.includedIn || []).filter(id => !(page.entry.themeOwners || []).includes(id))
                selectable: false
            }
            MemberGroup {
                label: "Conflicts with"
                ids: (page.entry.conflicts || []).filter(id => !!page.app.itemFor(id))
                selectable: false
            }

            Controls.Label {
                Layout.fillWidth: true
                visible: page.entry.pacman.length + page.entry.aur.length > 0
                text: "Packages  ·  " + page.entry.pacman.concat(page.entry.aur.map(p => p + " (AUR)")).join(", ")
                wrapMode: Text.Wrap
            }
            Controls.Label {
                Layout.fillWidth: true
                visible: (page.entry.warnings || []).length > 0
                text: (page.entry.warnings || []).join("\n")
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                color: Kirigami.Theme.neutralTextColor
            }
            Flow {
                Layout.fillWidth: true
                Layout.preferredHeight: implicitHeight
                spacing: Kirigami.Units.mediumSpacing
                Controls.Button {
                    visible: page.app.canReapplyWifi(page.entry)
                    enabled: !page.busy
                    text: "Reapply Wi-Fi fix"
                    icon.name: "view-refresh"
                    onClicked: page.app.reapplyWifi(page.entry)
                }
                Controls.Button {
                    text: "Preview animation"
                    icon.name: "media-playback-start"
                    visible: !!page.app.loginPreviewOption(page.entry)
                    onClicked: page.app.previewLogin(page.entry)
                }
                Controls.Button {
                    text: page.entry.isPack ? "Theme manifest" : page.entry.managed ? "Installation recipe" : "Install script"
                    icon.name: "text-x-script"
                    visible: !page.entry.removed
                    onClicked: page.app.showScript(page.entry.id)
                }
                Controls.Button {
                    text: "Project website"
                    icon.name: "internet-services"
                    visible: /^https?:\/\//.test(page.entry.homepage)
                    onClicked: Qt.openUrlExternally(page.entry.homepage)
                }
            }
            Controls.Label {
                Layout.fillWidth: true
                text: (page.entry.source ? "user/" + page.entry.source : "main") + "   /   " + page.entry.path
                textFormat: Text.PlainText
                font: Kirigami.Theme.smallFont
                opacity: 0.68
                wrapMode: Text.Wrap
            }
            Item { implicitHeight: Kirigami.Units.largeSpacing }
        }
    }

    component MemberGroup: ColumnLayout {
        id: group
        required property string label
        required property var ids
        property bool selectable: page.entry.isPack && !page.entry.removed
        Layout.fillWidth: true
        visible: ids.length > 0
        spacing: Kirigami.Units.smallSpacing
        Kirigami.Heading { text: group.label + "  ·  " + group.ids.length; level: 3 }
        Repeater {
            model: group.ids
            delegate: RowLayout {
                id: member
                required property string modelData
                readonly property var componentItem: page.app.itemFor(modelData)
                Layout.fillWidth: true
                Controls.CheckBox {
                    visible: group.selectable
                    enabled: page.picked.includes(member.modelData) || (!!member.componentItem
                             && !member.componentItem.removed && (member.componentItem.compatible || member.componentItem.switchable))
                    checked: page.picked.includes(member.modelData)
                    Accessible.name: member.componentItem?.name || member.modelData
                    onToggled: page.toggle(member.modelData, checked)
                }
                Controls.ItemDelegate {
                    id: row
                    Layout.fillWidth: true
                    enabled: !!member.componentItem
                    Accessible.name: member.componentItem?.name || member.modelData
                    onClicked: page.app.openDetails(member.componentItem)
                    contentItem: RowLayout {
                        spacing: Kirigami.Units.largeSpacing
                        Kirigami.Icon {
                            source: member.componentItem?.icon || "dialog-warning"
                            fallback: "package-x-generic"
                            implicitWidth: Kirigami.Units.iconSizes.smallMedium
                            implicitHeight: implicitWidth
                        }
                        ColumnLayout {
                            spacing: 2
                            Layout.fillWidth: true
                            Controls.Label {
                                Layout.fillWidth: true
                                text: (member.componentItem?.name || member.modelData)
                                      + (page.entry.constraints?.[member.modelData] ? "  " + page.entry.constraints[member.modelData] : "")
                                textFormat: Text.PlainText
                                wrapMode: Text.Wrap
                            }
                            Controls.Label {
                                Layout.fillWidth: true
                                visible: text !== ""
                                text: member.componentItem?.summary || member.componentItem?.confirmation || ""
                                font: Kirigami.Theme.smallFont
                                opacity: 0.74
                                textFormat: Text.PlainText
                                wrapMode: Text.Wrap
                            }
                        }
                        Controls.Label {
                            readonly property var it: member.componentItem
                            text: !it || it.removed ? "Unavailable" : it.switchable ? "Replaces items" : !it.compatible ? "Unsupported"
                                : it.rebuild ? "Rebuild" : it.updateAvailable ? "Update to " + it.version
                                : it.installed ? "Installed " + it.installedVersion : "Not installed"
                            color: !it || !it.compatible || it.updateAvailable ? Kirigami.Theme.neutralTextColor
                                 : it.installed ? Kirigami.Theme.positiveTextColor : Kirigami.Theme.textColor
                            font: Kirigami.Theme.smallFont
                        }
                        Kirigami.Icon {
                            source: "go-next"
                            implicitWidth: Kirigami.Units.iconSizes.small
                            implicitHeight: implicitWidth
                        }
                    }
                }
            }
        }
    }
}

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland

// The panel, rising above the tray at the bottom right of the screen. It shows one page at a time:
// pages/<name>/Page.qml, which sets the header (title, glyph, settings).
// Click anywhere outside it (except the taskbar, so tray icons keep working) or press Esc to close.
PanelWindow {
    id: win
    required property var modelData
    screen: modelData

    readonly property bool open: PanelState.open && (PanelState.screen === "" ? Quickshell.screens.indexOf(modelData) === 0
                                                                              : modelData.name === PanelState.screen)
    readonly property int cardWidth: Math.max(1, Math.min(400, win.width - 2 * sideGap))
    readonly property int bottomGap: 58          // above the floating taskbar
    readonly property int taskbar: 50            // the strip at the bottom that clicks pass through to
    readonly property int sideGap: 12

    property real shown: open ? 1 : 0
    Behavior on shown { NumberAnimation { duration: Theme.duration(win.open ? 220 : 150); easing.type: Easing.OutCubic } }
    visible: shown > 0.001

    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "achref-tray"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    BackgroundEffect.blurRegion: open && Theme.panelOpacity < 1 ? blur : null
    Region { id: blur; item: card; radius: Theme.radius }

    // the window takes the mouse everywhere but the taskbar
    mask: Region { item: catcher }
    Item {
        id: catcher
        width: win.width
        height: win.height - win.taskbar
        MouseArea {
            anchors.fill: parent
            enabled: win.open
            onClicked: PanelState.open = false
        }
    }

    Item {
        id: card
        width: win.cardWidth
        height: column.implicitHeight + 2 * Theme.pad
        x: win.width - width - win.sideGap
        y: win.height - height - win.bottomGap + (1 - win.shown) * 10
        opacity: win.shown
        Behavior on height {
            // Follow pages that already animate their layout on each frame.
            enabled: !page.item || page.item.animatesHeight !== true
            NumberAnimation { duration: Theme.anim; easing.type: Easing.OutCubic }
        }

        MouseArea { anchors.fill: parent }      // clicks on the card don't close it

        Rectangle {
            anchors.fill: parent
            radius: Theme.radius
            color: Theme.bg
            border.width: 1
            border.color: Theme.edge
            GlassHighlight {}
            layer.enabled: true
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: Theme.shadow
                shadowBlur: Theme.shadowBlur
                shadowVerticalOffset: Theme.shadowDrop
                autoPaddingEnabled: true
            }
        }

        Item {
            id: focusWatch
            anchors.fill: parent
            focus: win.open
            Keys.onEscapePressed: PanelState.open = false

            // close when anything else takes focus: another tray pop-up (brightness, battery…),
            // a window, the launcher. Plasma's pop-ups don't know about this panel, so it watches itself.
            readonly property bool winActive: Window.active
            property bool hadFocus: false
            onWinActiveChanged: {
                if (winActive) hadFocus = true
                else if (hadFocus && win.open) PanelState.open = false
            }
            Connections {
                target: win
                function onOpenChanged() { focusWatch.hadFocus = false }
            }
        }

        Column {
            id: column
            x: Theme.pad; y: Theme.pad
            width: parent.width - 2 * Theme.pad
            spacing: 12

            Item {
                width: parent.width
                height: 30
                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Theme.gap
                    Rectangle {
                        width: 30; height: 30; radius: 8
                        color: Theme.card
                        Icon { anchors.centerIn: parent; text: page.item ? page.item.glyph : ""; size: 16; color: Theme.accentInk }
                    }
                    Txt {
                        height: 30
                        text: page.item ? page.item.title : ""
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                    }
                }
                IconButton {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    implicitWidth: 30; implicitHeight: 30
                    square: true
                    glyphSize: 15
                    glyph: Theme.iSettings
                    visible: page.item && page.item.settings.length > 0
                    onClicked: { PanelState.open = false; Quickshell.execDetached(page.item.settings) }
                }
            }

            Loader {
                id: page
                readonly property bool panelOpen: win.open
                width: parent.width
                active: win.visible && PanelState.page !== ""
                source: PanelState.page !== "" ? Qt.resolvedUrl("pages/" + PanelState.page + "/Page.qml") : ""
            }
        }
    }
}

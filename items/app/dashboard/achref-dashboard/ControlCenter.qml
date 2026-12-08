import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland

// The volume mixer / network panel, opened from the tray icons. It rises above the tray
// at the bottom right of the screen; click outside or press Esc to close it.
PanelWindow {
    id: cc
    required property var modelData
    screen: modelData

    readonly property bool open: Ui.ccOpen && (Ui.ccScreen === "" ? Quickshell.screens.indexOf(modelData) === 0
                                                                  : modelData.name === Ui.ccScreen)
    readonly property int cardWidth: 400
    readonly property int bottomGap: 58          // above the floating panel
    readonly property int sideGap: 12

    // stay mapped while the close animation runs
    property real shown: open ? 1 : 0
    Behavior on shown { NumberAnimation { duration: cc.open ? 320 : 200; easing.type: cc.open ? Easing.OutCubic : Easing.InCubic } }
    visible: shown > 0.001

    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "achref-controlcenter"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    BackgroundEffect.blurRegion: open ? blur : null
    Region { id: blur; item: card; radius: Theme.radius }

    // click anywhere else closes it
    MouseArea {
        anchors.fill: parent
        enabled: cc.open
        onClicked: Ui.ccOpen = false
    }

    Item {
        id: card
        width: cc.cardWidth
        height: column.implicitHeight + 2 * 14
        x: cc.width - width - cc.sideGap
        y: cc.height - height - cc.bottomGap + (1 - cc.shown) * 24
        opacity: cc.shown
        scale: 0.96 + 0.04 * cc.shown
        transformOrigin: Item.BottomRight
        Behavior on height { NumberAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }

        // swallow clicks so they don't reach the close area
        MouseArea { anchors.fill: parent }

        Rectangle {
            anchors.fill: parent
            radius: Theme.radius
            color: Theme.bg
            border.width: 1
            border.color: Theme.border
            layer.enabled: true
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: "#99000000"
                shadowBlur: 0.9
                shadowVerticalOffset: 6
                autoPaddingEnabled: true
            }
        }

        Item {
            anchors.fill: parent
            focus: cc.open
            Keys.onEscapePressed: Ui.ccOpen = false
        }

        Column {
            id: column
            x: 14; y: 14
            width: parent.width - 28
            spacing: 10

            // header: title + settings
            Item {
                width: parent.width
                height: 30
                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10
                    Rectangle {
                        width: 30; height: 30; radius: 9
                        color: Theme.accentSoft
                        Icon {
                            anchors.centerIn: parent
                            text: Ui.ccPage === "audio" ? Theme.iVolHigh : Theme.iNet
                            size: 16
                            color: Theme.accent
                        }
                    }
                    Txt {
                        height: 30
                        text: Ui.ccPage === "audio" ? "Sound" : "Network"
                        font.family: Theme.mono
                        font.pixelSize: 16
                        font.weight: Font.Bold
                    }
                }
                IconButton {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    implicitWidth: 30; implicitHeight: 30
                    square: true
                    glyphSize: 15
                    glyph: Theme.iSettings
                    onClicked: {
                        Ui.ccOpen = false
                        if (Ui.ccPage === "audio") Quickshell.execDetached(["kcmshell6", "kcm_pulseaudio"])
                        else Net.openSettings()
                    }
                }
            }

            Segmented {
                width: parent.width
                model: [{ name: "Sound", icon: Theme.iVolHigh }, { name: "Network", icon: Theme.iNet }]
                current: Ui.ccPage === "audio" ? 0 : 1
                onPicked: i => Ui.ccPage = i === 0 ? "audio" : "network"
            }

            Loader {
                width: parent.width
                active: cc.visible
                sourceComponent: Ui.ccPage === "audio" ? audioPage : netPage
            }
        }
    }

    Component { id: audioPage; AudioPage {} }
    Component { id: netPage; NetworkPage {} }
}

import QtQuick
import QtQuick.Controls as QQC2
import qs

// Network panel: status with live speed, Wi-Fi networks (when there's a Wi-Fi adapter), saved connections.
Item {
    id: page
    required property bool popupOpen
    implicitHeight: Math.min(580, body.implicitHeight)

    function speed(b) {
        if (b >= 1048576) return (b / 1048576).toFixed(1) + " MB/s"
        if (b >= 1024) return Math.round(b / 1024) + " KB/s"
        return Math.round(b) + " B/s"
    }

    property bool advancedOpen: false
    property bool qrOpen: false
    onPopupOpenChanged: if (!popupOpen) advancedOpen = false

    component ActionButton: QQC2.Button {
        id: action
        implicitHeight: 32
        leftPadding: 10
        rightPadding: 10
        contentItem: Txt {
            text: action.text
            font.pixelSize: 12
            color: action.enabled ? Theme.text : Theme.dim
            verticalAlignment: Text.AlignVCenter
        }
        background: Rectangle {
            radius: Theme.radiusSmall
            color: action.down || action.hovered ? Theme.cardHover : Theme.card
            border.width: 1
            border.color: action.visualFocus ? Theme.accent : Theme.border
        }
    }

    property string askPassword: ""      // the secured Wi-Fi network whose password field is open

    component SectionTitle: Item {
        property alias text: label.text
        default property alias extra: right.data
        width: parent ? parent.width : 0
        height: 26
        Txt {
            id: label
            anchors.verticalCenter: parent.verticalCenter
            font.pixelSize: 11
            font.weight: Font.DemiBold
            font.letterSpacing: 1
            color: Theme.dim
        }
        Row { id: right; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; spacing: 6 }
    }

    // small on/off switch
    component Toggle: Rectangle {
        id: tg
        property bool on: false
        signal toggled()
        width: 38; height: 22; radius: 11
        color: on ? Theme.accent : Theme.track
        Behavior on color { ColorAnimation { duration: Theme.animFast } }
        Rectangle {
            width: 16; height: 16; radius: 8
            y: 3
            x: tg.on ? tg.width - width - 3 : 3
            color: "#ffffff"
            Behavior on x { NumberAnimation { duration: Theme.anim; easing.type: Easing.OutBack } }
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: tg.toggled() }
    }

    Flickable {
        anchors.fill: parent
        contentHeight: body.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height

        Column {
            id: body
            width: page.width
            spacing: 8

            // ---- status
            Rectangle {
                id: statusCard
                readonly property int summaryHeight: Net.primary ? 184 : 150
                readonly property bool hasDetails: !!Net.primary && Net.details.length > 0
                width: parent.width
                height: summaryHeight + detailReveal.height
                radius: Theme.radiusSmall
                color: Theme.card
                border.width: 1
                border.color: Net.online ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35) : Theme.border
                readonly property color tint: Net.online ? Theme.accent : Net.primary ? Theme.warn : Theme.bad

                Rectangle {
                    id: bigIcon
                    x: 14; y: 14
                    width: 44; height: 44; radius: 12
                    color: Qt.rgba(parent.tint.r, parent.tint.g, parent.tint.b, 0.18)
                    Icon {
                        anchors.centerIn: parent
                        size: 22
                        color: parent.parent.tint
                        text: !Net.primary ? Theme.iNetOff
                            : Net.primary.type === "wifi" ? Theme.wifiGlyph((Net.wifi.find(w => w.inUse) || { signal: 100 }).signal)
                            : Net.typeGlyph(Net.primary.type)
                    }
                }
                Column {
                    anchors.left: bigIcon.right
                    anchors.leftMargin: 12
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    y: 15
                    spacing: 2
                    Txt {
                        width: parent.width
                        text: (Net.online ? "Connected" : Net.connectivity === "portal" ? "Sign-in needed"
                            : Net.connectivity === "limited" ? "Limited connection" : Net.primary ? "No internet" : "Offline")
                            + (Net.headline ? "  ·  " + Net.headline : "")
                        font.family: Theme.mono
                        font.pixelSize: 15
                        font.weight: Font.Bold
                    }
                    Txt {
                        width: parent.width
                        text: Net.primary ? [Net.typeName(Net.primary.type), Net.primary.connection, Net.primaryAddress].filter(x => x).join("  ·  ")
                                          : "Not connected to a network"
                        font.pixelSize: 11
                        font.family: Theme.mono
                        color: Theme.subtext
                    }
                }

                ActionButton {
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    y: statusCard.summaryHeight - height - 12
                    visible: !!Net.primary
                    enabled: !Net.busy
                    text: Net.busy === "disconnect" ? "Disconnecting…" : "Disconnect"
                    onClicked: if (Net.primary) Net.disconnectDevice(Net.primary.device)
                }

                // live speed
                Item {
                    x: 14
                    y: 72
                    width: parent.width - 28
                    height: 64
                    Sparkline {
                        anchors.fill: parent
                        values: Net.rxHistory
                        max: 0
                        color: Theme.accent
                    }
                    Sparkline {
                        anchors.fill: parent
                        values: Net.txHistory
                        max: 0
                        color: Theme.good
                        opacity: 0.8
                    }
                    Row {
                        anchors.right: parent.right
                        anchors.top: parent.top
                        spacing: 12
                        Row {
                            spacing: 4
                            Icon { text: Theme.iDown; size: 12; color: Theme.accent; height: 16 }
                            Txt { text: page.speed(Net.netRx); font.family: Theme.mono; font.pixelSize: 11; height: 16 }
                        }
                        Row {
                            spacing: 4
                            Icon { text: Theme.iUp; size: 12; color: Theme.good; height: 16 }
                            Txt { text: page.speed(Net.netTx); font.family: Theme.mono; font.pixelSize: 11; height: 16 }
                        }
                    }
                }
                ActionButton {
                    id: advancedButton
                    x: 14
                    y: statusCard.summaryHeight - height - 12
                    visible: statusCard.hasDetails
                    enabled: page.popupOpen
                    text: page.advancedOpen ? "▾   Advanced details" : "▸   Advanced details"
                    Accessible.name: page.advancedOpen ? "Hide advanced network details" : "Show advanced network details"
                    onClicked: page.advancedOpen = !page.advancedOpen
                }

                Item {
                    id: detailReveal
                    x: 14
                    y: statusCard.summaryHeight
                    width: parent.width - 28
                    readonly property bool expanded: statusCard.hasDetails && page.advancedOpen
                    height: expanded ? detailCol.implicitHeight + 20 : 0
                    visible: height > 0
                    clip: true

                    Behavior on height {
                        NumberAnimation {
                            duration: page.popupOpen ? Theme.anim : Theme.animFast
                            easing.type: Easing.OutCubic
                        }
                    }

                    Rectangle {
                        width: parent.width
                        height: 1
                        color: Theme.border
                    }

                    Column {
                        id: detailCol
                        y: 9
                        width: parent.width
                        spacing: 6
                        Repeater {
                            model: Net.details
                            Row {
                                required property var modelData
                                width: detailCol.width
                                Txt {
                                    width: 112
                                    text: modelData.k
                                    color: Theme.subtext
                                    font.pixelSize: 11
                                }
                                Txt {
                                    width: parent.width - 112
                                    horizontalAlignment: Text.AlignRight
                                    text: modelData.v
                                    wrapMode: Text.WrapAnywhere
                                    elide: Text.ElideNone
                                    font.family: Theme.mono
                                    font.pixelSize: 11
                                }
                            }
                        }
                    }
                }
            }

            // ---- Wi-Fi
            Column {
                visible: Net.wifiHardware
                width: parent.width
                spacing: 6

                SectionTitle {
                    text: "WI-FI"
                    ActionButton {
                        visible: Net.wifiHardware
                        height: 26
                        enabled: Net.wifiOn && !Net.busy
                        text: qrPane.active ? "Close scanner" : "Scan QR code"
                        Accessible.name: qrPane.active ? "Close Wi-Fi QR scanner" : "Scan Wi-Fi QR code"
                        onClicked: page.qrOpen = !page.qrOpen
                    }
                    IconButton {
                        visible: Net.wifiOn
                        implicitWidth: 26; implicitHeight: 26; square: true; glyphSize: 13
                        glyph: Theme.iRepeat
                        enabledState: Net.busy === ""
                        onClicked: Net.rescan()
                    }
                    Toggle { on: Net.wifiOn; onToggled: Net.setWifi(!Net.wifiOn) }
                }

                Loader {
                    id: qrPane
                    width: parent.width
                    active: page.qrOpen && Net.wifiHardware && Net.wifiOn
                    visible: active
                    sourceComponent: WifiQrScanner {
                        onJoinRequested: (ssid, password, hidden, security) => {
                            page.qrOpen = false
                            Net.connectWifi(ssid, password, hidden, security)
                        }
                    }

                    Connections {
                        target: Net
                        function onWifiOnChanged() { if (!Net.wifiOn) page.qrOpen = false }
                        function onWifiHardwareChanged() { if (!Net.wifiHardware) page.qrOpen = false }
                    }
                }

                Repeater {
                    model: Net.wifiOn ? Net.wifi : []
                    Rectangle {
                        id: wrow
                        required property var modelData
                        readonly property bool asking: page.askPassword === modelData.ssid
                        readonly property bool working: Net.busy === modelData.ssid
                        width: parent.width
                        height: asking ? 88 : 44
                        radius: Theme.radiusSmall
                        clip: true
                        color: modelData.inUse ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.08)
                             : whover.hovered ? Theme.cardHover : Theme.card
                        border.width: 1
                        border.color: modelData.inUse ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45) : Theme.border
                        Behavior on height { NumberAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }
                        HoverHandler { id: whover }

                        Item {
                            width: parent.width
                            height: 44
                            Icon {
                                id: sig
                                x: 14
                                anchors.verticalCenter: parent.verticalCenter
                                text: Theme.wifiGlyph(wrow.modelData.signal)
                                size: 16
                                color: wrow.modelData.inUse ? Theme.accent : Theme.subtext
                            }
                            Txt {
                                anchors.left: sig.right
                                anchors.leftMargin: 10
                                anchors.right: state.left
                                anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                text: wrow.modelData.ssid
                                font.weight: wrow.modelData.inUse ? Font.DemiBold : Font.Normal
                            }
                            Row {
                                id: state
                                anchors.right: parent.right
                                anchors.rightMargin: 12
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 8
                                Txt {
                                    visible: wrow.modelData.inUse || wrow.working
                                    text: wrow.working ? "Connecting…" : "Connected"
                                    font.pixelSize: 10
                                    font.family: Theme.mono
                                    color: Theme.accent
                                }
                                Icon { visible: wrow.modelData.secure; text: Theme.iLock; size: 12; color: Theme.dim }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: wrow.modelData.inUse ? Qt.ArrowCursor : Qt.PointingHandCursor
                                onClicked: {
                                    if (wrow.modelData.inUse || Net.busy !== "") return
                                    if (wrow.modelData.secure && !wrow.modelData.known) page.askPassword = wrow.asking ? "" : wrow.modelData.ssid
                                    else Net.connectWifi(wrow.modelData.ssid, "")
                                }
                            }
                        }

                        // password
                        Row {
                            visible: wrow.asking
                            x: 12; y: 48
                            spacing: 8
                            Rectangle {
                                width: wrow.width - 24 - 8 - 84
                                height: 30
                                radius: 8
                                color: Qt.rgba(0, 0, 0, 0.25)
                                border.width: 1
                                border.color: pw.activeFocus ? Theme.accent : Theme.border
                                TextInput {
                                    id: pw
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    verticalAlignment: TextInput.AlignVCenter
                                    echoMode: TextInput.Password
                                    color: Theme.text
                                    font.family: Theme.mono
                                    font.pixelSize: 12
                                    clip: true
                                    focus: wrow.asking
                                    onAccepted: go.clicked()
                                    Txt {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: pw.text === ""
                                        text: "Password"
                                        color: Theme.dim
                                        font.pixelSize: 12
                                    }
                                }
                            }
                            Rectangle {
                                id: go
                                signal clicked()
                                width: 84; height: 30; radius: 8
                                color: goMouse.containsMouse ? Qt.lighter(Theme.accent, 1.15) : Theme.accent
                                Txt { anchors.centerIn: parent; text: "Connect"; font.weight: Font.DemiBold; font.pixelSize: 12 }
                                MouseArea { id: goMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: go.clicked() }
                                onClicked: if (pw.text.length > 0) { Net.connectWifi(wrow.modelData.ssid, pw.text); pw.text = ""; page.askPassword = "" }
                            }
                        }
                    }
                }
                Txt {
                    visible: Net.wifiOn && Net.wifi.length === 0
                    text: "Looking for networks…"
                    color: Theme.dim
                    height: 30
                }
            }

            // ---- saved connections (wired, VLAN, VPN…)
            SectionTitle { text: "CONNECTIONS"; visible: conns.count > 0 }
            Repeater {
                id: conns
                model: Net.connections.filter(c => c.type !== "802-11-wireless")
                Rectangle {
                    id: crow
                    required property var modelData
                    width: parent.width
                    height: 44
                    radius: Theme.radiusSmall
                    color: chover.hovered ? Theme.cardHover : Theme.card
                    border.width: 1
                    border.color: modelData.active ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35) : Theme.border
                    HoverHandler { id: chover }
                    Icon {
                        id: cicon
                        x: 14
                        anchors.verticalCenter: parent.verticalCenter
                        text: Net.typeGlyph(crow.modelData.type)
                        size: 16
                        color: crow.modelData.active ? Theme.accent : Theme.dim
                    }
                    Column {
                        anchors.left: cicon.right
                        anchors.leftMargin: 10
                        anchors.right: ctoggle.left
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        Txt { width: parent.width; text: crow.modelData.name; font.weight: crow.modelData.active ? Font.DemiBold : Font.Normal }
                        Txt {
                            width: parent.width
                            text: Net.busy === crow.modelData.name ? "Working…"
                                : Net.typeName(crow.modelData.type) + (crow.modelData.device ? "  ·  " + crow.modelData.device : "")
                                  + (crow.modelData.active && Net.addresses[crow.modelData.device] ? "  ·  " + Net.addresses[crow.modelData.device] : "")
                            font.pixelSize: 10
                            font.family: Theme.mono
                            color: Theme.subtext
                        }
                    }
                    Toggle {
                        id: ctoggle
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        on: crow.modelData.active
                        onToggled: Net.toggleConnection(crow.modelData)
                    }
                }
            }

            Txt {
                visible: Net.lastError !== ""
                width: parent.width
                text: Net.lastError
                color: Theme.bad
                font.pixelSize: 11
                wrapMode: Text.WordWrap
            }
        }
    }
}

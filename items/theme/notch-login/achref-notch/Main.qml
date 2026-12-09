// Notch: an SDDM login theme that matches the Notch.
// A notch at the top tells you what's happening (Caps Lock, signing in, wrong password),
// a big clock sits in the middle, and a frosted card takes the password.
import QtQuick
import QtQuick.Effects

Rectangle {
    id: root
    width: 1920
    height: 1080
    color: "#0c0c0c"

    // ------------------------------------------------------------ settings (theme.conf)
    function cfg(key, fallback) {
        const v = typeof config !== "undefined" ? config[key] : undefined
        return v !== undefined && v !== null && String(v) !== "" ? String(v) : fallback
    }
    readonly property color accent: cfg("accent", "#3daee9")
    readonly property string font: cfg("font", "Noto Sans")
    readonly property string mono: cfg("mono", "JetBrainsMono Nerd Font")
    readonly property real blurAmount: Number(cfg("blur", "0.55"))
    readonly property string clockFormat: cfg("clockFormat", "HH:mm")
    readonly property real darken: Number(cfg("darken", "0.12"))        // how much darker the wallpaper is
    readonly property string position: cfg("position", "high")         // the sign-in card: high (under the clock) | center
    // set by the installer when the fingerprint reader is set up for login (fprintd)
    readonly property bool fingerprint: cfg("fingerprint", "false") === "true"
    // the same screen doubles as the lock screen (set by the lock screen's wrapper)
    readonly property bool lockMode: cfg("lockMode", "false") === "true"

    readonly property color text: "#ffffff"
    readonly property color subtext: "#a3adb8"
    readonly property color dim: "#707d8a"
    readonly property color bad: "#da4453"
    readonly property color warn: "#f67400"
    readonly property color good: "#27ae60"
    readonly property color card: Qt.rgba(1, 1, 1, 0.06)
    readonly property color border: Qt.rgba(1, 1, 1, 0.10)

    function glyph(code) { return String.fromCodePoint(code) }

    // ------------------------------------------------------------ who and what
    property int userIndex: typeof userModel !== "undefined" && userModel.lastIndex >= 0 ? userModel.lastIndex : 0
    property int sessionIndex: typeof sessionModel !== "undefined" && sessionModel.lastIndex >= 0 ? sessionModel.lastIndex : 0
    readonly property int userCount: Math.max(1, users.count)
    readonly property int sessionCount: Math.max(1, sessions.count)

    // read the model rows through invisible delegates (SDDM models only expose roles to delegates)
    property string userName: ""
    property string realName: ""
    property string userIcon: ""
    property string sessionName: ""
    Repeater {
        id: users
        model: typeof userModel !== "undefined" ? userModel : 0
        Item {
            required property int index
            required property string name
            required property string realName
            required property string icon
            readonly property bool current: index === root.userIndex
            onCurrentChanged: update()
            Component.onCompleted: update()
            function update() { if (current) { root.userName = name; root.realName = realName; root.userIcon = icon } }
        }
    }
    Repeater {
        id: sessions
        model: typeof sessionModel !== "undefined" ? sessionModel : 0
        Item {
            required property int index
            required property string name
            readonly property bool current: index === root.sessionIndex
            onCurrentChanged: if (current) root.sessionName = name
            Component.onCompleted: if (current) root.sessionName = name
        }
    }

    // ------------------------------------------------------------ state: idle | busy | failed | power
    property string phase: "idle"
    property string powerText: ""
    property string info: ""            // what the login system says while signing in (e.g. "Place your finger…")
    onInfoChanged: if (info !== "") infoClear.restart()
    Timer { id: infoClear; interval: 6000; onTriggered: root.info = "" }
    readonly property bool capsLock: typeof keyboard !== "undefined" && keyboard.capsLock

    function login() {
        if (phase === "busy") return
        phase = "busy"
        info = ""
        if (typeof sddm !== "undefined") sddm.login(userName, password.text, sessionIndex)
    }
    function power(what, label) {
        phase = "power"
        powerText = label
        if (typeof sddm === "undefined") return
        if (what === "off") sddm.powerOff()
        else if (what === "reboot") sddm.reboot()
        else sddm.suspend()
    }
    Connections {
        target: typeof sddm !== "undefined" ? sddm : null
        ignoreUnknownSignals: true
        function onInformationMessage(message) {
            root.info = message
        }
        function onLoginFailed() {
            root.info = ""
            root.phase = "failed"
            password.text = ""
            password.forceActiveFocus()
            shake.restart()
            backToIdle.restart()
        }
    }
    Timer { id: backToIdle; interval: 2600; onTriggered: if (root.phase === "failed") root.phase = "idle" }
    // waking from suspend: back to normal
    Timer { id: powerReset; interval: 8000; running: root.phase === "power"; onTriggered: root.phase = "idle" }

    // ------------------------------------------------------------ background
    Image {
        id: bg
        anchors.fill: parent
        source: root.cfg("background", "background.jpg")
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        visible: false
    }
    MultiEffect {
        anchors.fill: parent
        source: bg
        visible: bg.status === Image.Ready
        blurEnabled: true
        blurMax: 64
        blur: root.blurAmount
        brightness: -root.darken
        saturation: 0.1
    }
    // no image: a quiet gradient in the accent colour
    Rectangle {
        anchors.fill: parent
        visible: bg.status !== Image.Ready
        gradient: Gradient {
            GradientStop { position: 0; color: "#101418" }
            GradientStop { position: 1; color: Qt.darker(root.accent, 4.5) }
        }
    }
    // darker towards the edges so the text always reads
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.45) }
            GradientStop { position: 0.45; color: Qt.rgba(0, 0, 0, 0.15) }
            GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.55) }
        }
    }

    // ------------------------------------------------------------ the notch
    Item {
        id: notch
        readonly property string mode: root.phase === "failed" ? "failed"
            : root.info !== "" ? "info"
            : root.phase === "busy" ? "busy"
            : root.phase === "power" ? "power"
            : root.capsLock ? "caps" : "idle"
        readonly property color tint: mode === "failed" ? root.bad : mode === "caps" ? root.warn
            : mode === "busy" || mode === "info" ? root.accent : root.subtext
        readonly property string label: mode === "failed" ? "Wrong password"
            : mode === "busy" ? (root.lockMode ? "Unlocking…" : "Signing in…")
            : mode === "info" ? root.info
            : mode === "caps" ? "Caps Lock is on"
            : mode === "power" ? root.powerText
            : root.lockMode ? "Locked"
            : (typeof sddm !== "undefined" && sddm.hostName ? sddm.hostName : "Welcome")
        readonly property string icon: mode === "failed" ? root.glyph(0xF0026)
            : mode === "caps" ? root.glyph(0xF0632)
            : mode === "power" ? root.glyph(0xF0425)
            : mode === "info" ? root.glyph(0xF0237)
            : mode === "busy" ? "" : root.glyph(0xF033E)

        width: Math.max(150, notchRow.implicitWidth + 44)
        height: mode === "idle" ? 34 : 42
        x: Math.round((root.width - width) / 2)
        y: 0
        Behavior on width { NumberAnimation { duration: 460; easing.type: Easing.OutBack; easing.overshoot: 0.9 } }
        Behavior on height { NumberAnimation { duration: 460; easing.type: Easing.OutBack } }

        // small inward curves where it meets the screen edge
        Canvas {
            id: earL
            width: 12; height: 12
            x: -12; y: 0
            onPaint: { const c = getContext("2d"); c.reset(); c.fillStyle = Qt.rgba(12 / 255, 12 / 255, 12 / 255, 0.9)
                c.beginPath(); c.moveTo(0, 0); c.lineTo(12, 0); c.lineTo(12, 12); c.arc(0, 12, 12, 0, -Math.PI / 2, true); c.closePath(); c.fill() }
        }
        Canvas {
            width: 12; height: 12
            x: parent.width; y: 0
            onPaint: { const c = getContext("2d"); c.reset(); c.fillStyle = Qt.rgba(12 / 255, 12 / 255, 12 / 255, 0.9)
                c.beginPath(); c.moveTo(12, 0); c.lineTo(0, 0); c.lineTo(0, 12); c.arc(12, 12, 12, Math.PI, -Math.PI / 2, false); c.closePath(); c.fill() }
        }
        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(12 / 255, 12 / 255, 12 / 255, 0.9)
            bottomLeftRadius: 18
            bottomRightRadius: 18
            border.width: 0
        }
        Row {
            id: notchRow
            anchors.centerIn: parent
            spacing: 9
            // three dots while signing in
            Row {
                visible: notch.mode === "busy"
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                Repeater {
                    model: 3
                    Rectangle {
                        required property int index
                        width: 6; height: 6; radius: 3
                        color: root.accent
                        SequentialAnimation on opacity {
                            running: notch.mode === "busy"
                            loops: Animation.Infinite
                            PauseAnimation { duration: index * 150 }
                            NumberAnimation { from: 0.25; to: 1; duration: 300 }
                            NumberAnimation { from: 1; to: 0.25; duration: 300 }
                            PauseAnimation { duration: (2 - index) * 150 }
                        }
                    }
                }
            }
            Text {
                visible: notch.icon !== ""
                anchors.verticalCenter: parent.verticalCenter
                text: notch.icon
                color: notch.tint
                font.family: root.mono
                font.pixelSize: 15
            }
            Text {
                id: notchText
                anchors.verticalCenter: parent.verticalCenter
                text: notch.label
                color: notch.mode === "idle" ? root.subtext : root.text
                font.family: root.mono
                font.pixelSize: 13
                font.weight: Font.Bold
            }
        }
    }

    // ------------------------------------------------------------ clock
    Column {
        id: clockBox
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(root.height * 0.11)
        spacing: 2
        Text {
            id: clock
            anchors.horizontalCenter: parent.horizontalCenter
            color: root.text
            font.family: root.mono
            font.pixelSize: Math.round(Math.min(root.height * 0.15, 150))
            font.weight: Font.Bold
            text: Qt.formatTime(new Date(), root.clockFormat)
        }
        Text {
            id: date
            anchors.horizontalCenter: parent.horizontalCenter
            color: root.subtext
            font.family: root.font
            font.pixelSize: 20
            text: Qt.formatDate(new Date(), "dddd, d MMMM")
        }
        Timer {
            interval: 1000
            repeat: true
            running: true
            onTriggered: {
                clock.text = Qt.formatTime(new Date(), root.clockFormat)
                date.text = Qt.formatDate(new Date(), "dddd, d MMMM")
            }
        }
    }

    // ------------------------------------------------------------ the sign-in card
    Item {
        id: cardBox
        width: 380
        height: root.fingerprint ? 330 : 300
        anchors.horizontalCenter: parent.horizontalCenter
        // just under the clock, with a little air
        y: root.position === "center" ? Math.round((root.height - height) / 2 + root.height * 0.04)
            : Math.round(clockBox.y + clockBox.height + root.height * 0.06)
        transform: Translate { id: shakeX }

        SequentialAnimation {
            id: shake
            NumberAnimation { target: shakeX; property: "x"; to: -14; duration: 60 }
            NumberAnimation { target: shakeX; property: "x"; to: 12; duration: 70 }
            NumberAnimation { target: shakeX; property: "x"; to: -8; duration: 70 }
            NumberAnimation { target: shakeX; property: "x"; to: 5; duration: 70 }
            NumberAnimation { target: shakeX; property: "x"; to: 0; duration: 60 }
        }

        // frosted panel: the background, blurred more, seen through the card
        Item {
            id: glass
            anchors.fill: parent
            layer.enabled: true
            visible: false
            ShaderEffectSource {
                anchors.fill: parent
                sourceItem: bg
                sourceRect: Qt.rect(cardBox.x, cardBox.y, cardBox.width, cardBox.height)
                // bg is scaled to the screen; map the card's area onto it
            }
        }
        MultiEffect {
            anchors.fill: parent
            source: glass
            visible: bg.status === Image.Ready
            blurEnabled: true
            blurMax: 64
            blur: 1
            brightness: -0.25
            maskEnabled: true
            maskSource: cardMask
        }
        Item {
            id: cardMask
            anchors.fill: parent
            layer.enabled: true
            visible: false
            Rectangle { anchors.fill: parent; radius: 20 }
        }
        Rectangle {
            anchors.fill: parent
            radius: 20
            color: Qt.rgba(25 / 255, 25 / 255, 25 / 255, 0.55)
            border.width: 1
            border.color: root.phase === "failed" ? Qt.rgba(root.bad.r, root.bad.g, root.bad.b, 0.6) : root.border
            Behavior on border.color { ColorAnimation { duration: 200 } }
        }

        Column {
            anchors.centerIn: parent
            width: parent.width - 48
            spacing: 14

            // avatar, with arrows to switch user when there are several
            Item {
                width: parent.width
                height: 96
                Rectangle {
                    id: ring
                    width: 96; height: 96; radius: 48
                    anchors.horizontalCenter: parent.horizontalCenter
                    color: "transparent"
                    border.width: 3
                    border.color: root.phase === "failed" ? root.bad : root.accent
                    Behavior on border.color { ColorAnimation { duration: 200 } }

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 6
                        radius: width / 2
                        color: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.2)
                        Text {
                            anchors.centerIn: parent
                            visible: avatar.status !== Image.Ready
                            text: (root.realName || root.userName || "?").charAt(0).toUpperCase()
                            color: root.accent
                            font.family: root.mono
                            font.pixelSize: 34
                            font.weight: Font.Bold
                        }
                    }
                    Image {
                        id: avatar
                        anchors.fill: parent
                        anchors.margins: 6
                        source: root.userIcon ? (root.userIcon.indexOf("/") === 0 ? "file://" + root.userIcon : root.userIcon) : ""
                        fillMode: Image.PreserveAspectCrop
                        visible: false
                        sourceSize: Qt.size(168, 168)
                    }
                    MultiEffect {
                        anchors.fill: avatar
                        source: avatar
                        visible: avatar.status === Image.Ready
                        maskEnabled: true
                        maskSource: avatarMask
                    }
                    Item {
                        id: avatarMask
                        anchors.fill: avatar
                        layer.enabled: true
                        visible: false
                        Rectangle { anchors.fill: parent; radius: width / 2 }
                    }
                }
                SquareButton {
                    visible: root.userCount > 1
                    anchors.verticalCenter: ring.verticalCenter
                    anchors.right: ring.left
                    anchors.rightMargin: 18
                    glyph: root.glyph(0xF0141)
                    onClicked: root.userIndex = (root.userIndex + root.userCount - 1) % root.userCount
                }
                SquareButton {
                    visible: root.userCount > 1
                    anchors.verticalCenter: ring.verticalCenter
                    anchors.left: ring.right
                    anchors.leftMargin: 18
                    glyph: root.glyph(0xF0142)
                    onClicked: root.userIndex = (root.userIndex + 1) % root.userCount
                }
            }

            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: root.realName || root.userName
                color: root.text
                font.family: root.font
                font.pixelSize: 21
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }

            // password + go
            Row {
                width: parent.width
                spacing: 8
                Rectangle {
                    id: field
                    width: parent.width - 52
                    height: 44
                    radius: 12
                    color: Qt.rgba(0, 0, 0, 0.3)
                    border.width: 1
                    border.color: root.phase === "failed" ? root.bad : password.activeFocus ? root.accent : root.border
                    Behavior on border.color { ColorAnimation { duration: 160 } }

                    TextInput {
                        id: password
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 44
                        verticalAlignment: TextInput.AlignVCenter
                        echoMode: reveal.shown ? TextInput.Normal : TextInput.Password
                        passwordCharacter: "•"
                        color: root.text
                        selectionColor: root.accent
                        font.family: root.mono
                        font.pixelSize: 15
                        clip: true
                        focus: true
                        enabled: root.phase !== "busy"
                        onAccepted: root.login()
                        Keys.onEscapePressed: text = ""
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: password.text === ""
                            text: "Password"
                            color: root.dim
                            font.family: root.font
                            font.pixelSize: 14
                        }
                    }
                    Text {
                        id: reveal
                        property bool shown: false
                        anchors.right: parent.right
                        anchors.rightMargin: 14
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.glyph(shown ? 0xF0209 : 0xF0208)
                        color: revealMouse.containsMouse ? root.text : root.dim
                        font.family: root.mono
                        font.pixelSize: 16
                        MouseArea {
                            id: revealMouse
                            anchors.fill: parent
                            anchors.margins: -6
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: reveal.shown = !reveal.shown
                        }
                    }
                }
                Rectangle {
                    width: 44; height: 44; radius: 12
                    color: goMouse.pressed ? Qt.darker(root.accent, 1.2) : goMouse.containsMouse ? Qt.lighter(root.accent, 1.12) : root.accent
                    scale: goMouse.pressed ? 0.94 : 1
                    Behavior on scale { NumberAnimation { duration: 120 } }
                    Text {
                        anchors.centerIn: parent
                        text: root.glyph(0xF0054)
                        color: "#ffffff"
                        font.family: root.mono
                        font.pixelSize: 20
                    }
                    MouseArea { id: goMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.login() }
                }
            }

            Row {
                visible: root.fingerprint
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 7
                Text { text: root.glyph(0xF0237); color: root.accent; font.family: root.mono; font.pixelSize: 14; anchors.verticalCenter: parent.verticalCenter }
                Text {
                    text: root.lockMode ? "Or touch the fingerprint reader"
                        : password.text === "" ? "Press Enter, then touch the fingerprint reader" : "Or leave it empty to use your fingerprint"
                    color: root.subtext
                    font.family: root.font
                    font.pixelSize: 12
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }
    }

    // ------------------------------------------------------------ bottom bar
    // session (left)
    Pill {
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.margins: 28
        visible: !root.lockMode
        glyph: root.glyph(0xF0379)
        label: root.sessionName || "Session"
        clickable: root.sessionCount > 1
        onClicked: root.sessionIndex = (root.sessionIndex + 1) % root.sessionCount
    }
    // keyboard layout (centre), when there's more than one
    Pill {
        readonly property var kb: typeof keyboard !== "undefined" ? keyboard : null
        visible: kb !== null && kb.layouts && kb.layouts.length > 1
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 28
        glyph: root.glyph(0xF030C)
        label: visible ? kb.layouts[kb.currentLayout].shortName.toUpperCase() : ""
        clickable: true
        onClicked: kb.currentLayout = (kb.currentLayout + 1) % kb.layouts.length
    }
    // power (right)
    Row {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 28
        spacing: 10
        SquareButton {
            visible: typeof sddm === "undefined" || sddm.canSuspend
            glyph: root.glyph(0xF0904)
            tip: "Sleep"
            onClicked: root.power("suspend", "Going to sleep…")
        }
        SquareButton {
            visible: typeof sddm === "undefined" || sddm.canReboot
            glyph: root.glyph(0xF0709)
            tip: "Restart"
            onClicked: root.power("reboot", "Restarting…")
        }
        SquareButton {
            visible: typeof sddm === "undefined" || sddm.canPowerOff
            glyph: root.glyph(0xF0425)
            tip: "Shut down"
            danger: true
            onClicked: root.power("off", "Shutting down…")
        }
    }

    // ------------------------------------------------------------ small parts
    component SquareButton: Rectangle {
        id: sb
        property string glyph: ""
        property string tip: ""
        property bool danger: false
        signal clicked()
        width: 42; height: 42; radius: 12
        color: sbMouse.containsMouse ? (danger ? Qt.rgba(0.85, 0.27, 0.33, 0.35) : Qt.rgba(1, 1, 1, 0.16)) : Qt.rgba(1, 1, 1, 0.08)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)
        scale: sbMouse.pressed ? 0.92 : 1
        Behavior on color { ColorAnimation { duration: 140 } }
        Behavior on scale { NumberAnimation { duration: 120 } }
        Text {
            anchors.centerIn: parent
            text: sb.glyph
            color: "#ffffff"
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 18
        }
        MouseArea { id: sbMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sb.clicked() }
        // label under the button on hover
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.top
            anchors.bottomMargin: 8
            text: sb.tip
            visible: sb.tip !== ""
            opacity: sbMouse.containsMouse ? 1 : 0
            color: "#ffffff"
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 11
            Behavior on opacity { NumberAnimation { duration: 140 } }
        }
    }

    component Pill: Rectangle {
        id: pill
        property string glyph: ""
        property string label: ""
        property bool clickable: false
        signal clicked()
        height: 34
        width: pillRow.implicitWidth + 26
        radius: 10
        color: pillMouse.containsMouse && clickable ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.08)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)
        Behavior on color { ColorAnimation { duration: 140 } }
        Row {
            id: pillRow
            anchors.centerIn: parent
            spacing: 8
            Text { text: pill.glyph; color: "#a3adb8"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14; anchors.verticalCenter: parent.verticalCenter }
            Text { text: pill.label; color: "#ffffff"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter }
        }
        MouseArea { id: pillMouse; anchors.fill: parent; enabled: pill.clickable; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pill.clicked() }
    }
}

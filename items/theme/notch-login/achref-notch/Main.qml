// Notch: an SDDM login theme that matches the Notch.
// A notch at the top tells you what's happening (Caps Lock, signing in, wrong password),
// a big clock sits in the middle, and a frosted card takes the password.
// Alive, not busy: things glide in, the greeting and the notch type themselves out,
// clock digits roll, password dots pop in and the avatar ring answers each key.
import QtQuick
import QtQuick.Effects
import QtQuick.Controls as QQC2

Rectangle {
    id: root
    width: 1920
    height: 1080
    color: "#0c0c0c"

    property var previewSettings: null
    function playPreview() {
        if (!previewSettings) return
        outAnim.stop()
        out = 0
        phase = "idle"
        phase = "success"
    }

    // ------------------------------------------------------------ settings (theme.conf)
    function cfg(key, fallback) {
        const v = previewSettings ? previewSettings[key] : (typeof config !== "undefined" ? config[key] : undefined)
        return v !== undefined && v !== null && String(v) !== "" ? String(v) : fallback
    }
    readonly property color accent: cfg("accent", "#3daee9")
    readonly property string font: cfg("font", "Inter")
    readonly property string clockFont: cfg("clockFont", "Inter")
    readonly property string mono: cfg("mono", "JetBrainsMono Nerd Font")
    readonly property real blurAmount: Number(cfg("blur", "0.55"))
    readonly property string clockFormat: cfg("clockFormat", "HH:mm")
    readonly property real darken: Number(cfg("darken", "0.12"))        // how much darker the wallpaper is
    readonly property string position: cfg("position", "high")         // the sign-in card: high (under the clock) | center
    readonly property string motion: cfg("motion", "lively")
    readonly property bool reducedMotion: motion === "reduced"
    readonly property bool lively: motion !== "calm" && !reducedMotion
    readonly property string unlockStyle: {
        const value = cfg("unlockStyle", "notch")
        if (reducedMotion) return "instant"
        return ["notch", "fade", "lift", "aperture", "instant"].includes(value) ? value : "notch"
    }
    // set by the installer when the fingerprint reader is set up for login (fprintd)
    readonly property bool fingerprint: cfg("fingerprint", "false") === "true"
    // the same screen doubles as the lock screen (set by the lock screen's wrapper)
    readonly property bool lockMode: cfg("lockMode", "false") === "true"

    readonly property bool fingerprintAvailable: lockMode && cfg("fingerprintAvailable", "false") === "true"
    readonly property bool fingerprintSelected: lockMode && cfg("fingerprintSelected", "false") === "true"
    readonly property bool fingerprintRequested: fingerprintSelected && cfg("fingerprintRequested", "false") === "true"
    onFingerprintSelectedChanged: if (!fingerprintSelected) password.forceActiveFocus()

    readonly property color text: "#ffffff"
    readonly property color subtext: "#a3adb8"
    readonly property color dim: "#707d8a"
    readonly property color bad: "#da4453"
    readonly property color warn: "#f67400"
    readonly property color good: "#27ae60"
    readonly property color card: Qt.rgba(1, 1, 1, 0.06)
    readonly property color border: Qt.rgba(1, 1, 1, 0.10)

    function linearChannel(value) {
        return value <= 0.04045 ? value / 12.92 : Math.pow((value + 0.055) / 1.055, 2.4)
    }
    readonly property real accentLuminance: 0.2126 * linearChannel(accent.r)
        + 0.7152 * linearChannel(accent.g) + 0.0722 * linearChannel(accent.b)
    readonly property color onAccent: accentLuminance > 0.179 ? "#000000" : "#ffffff"

    function glyph(code) { return String.fromCodePoint(code) }

    // ------------------------------------------------------------ time, greeting
    property date now: new Date()
    Timer {
        // Align changes to wall time, including after a resume.
        interval: 1000 - root.now.getMilliseconds()
        running: true
        repeat: true
        onTriggered: root.now = new Date()
    }
    readonly property string clockText: Qt.formatTime(now, clockFormat)
    readonly property string firstName: {
        const n = (realName || userName || "").trim().split(" ")[0]
        return n ? n.charAt(0).toUpperCase() + n.slice(1) : ""
    }
    readonly property string greeting: {
        const h = now.getHours()
        const hello = lockMode ? "Welcome back"
            : h < 5 ? "Up late" : h < 12 ? "Good morning" : h < 18 ? "Good afternoon" : "Good evening"
        return firstName ? hello + ", " + firstName : hello
    }

    // the screen glides in: notch, then clock, then the card
    property real introNotch: lockMode || previewSettings || reducedMotion ? 1 : 0
    property real introClock: lockMode || previewSettings || reducedMotion ? 1 : 0
    property real introCard: lockMode || previewSettings || reducedMotion ? 1 : 0
    SequentialAnimation {
        running: !root.lockMode && !root.previewSettings && !root.reducedMotion
        PauseAnimation { duration: 55 }
        ParallelAnimation {
            NumberAnimation { target: root; property: "introNotch"; to: 1; duration: 340; easing.type: Easing.OutCubic }
            SequentialAnimation {
                PauseAnimation { duration: 65 }
                NumberAnimation { target: root; property: "introClock"; to: 1; duration: 400; easing.type: Easing.OutCubic }
            }
            SequentialAnimation {
                PauseAnimation { duration: 120 }
                NumberAnimation { target: root; property: "introCard"; to: 1; duration: 400; easing.type: Easing.OutCubic }
            }
        }
    }

    // signed in / unlocked: 0 -> 1. The card shrinks up into the notch, the clock floats away,
    // the wallpaper comes into focus and the notch slides back into the top edge.
    property real out: 0
    readonly property int unlockMs: unlockStyle === "instant" ? 0
        : unlockStyle === "fade" ? 380 : unlockStyle === "lift" ? 620
        : unlockStyle === "aperture" ? 840 : lively ? 950 : 500
    function seg(a, b) { return Math.max(0, Math.min(1, (out - a) / (b - a))) }
    NumberAnimation { id: outAnim; target: root; property: "out"; to: 1; duration: root.unlockMs; easing.type: Easing.InOutCubic }
    onPhaseChanged: {
        if (phase !== "success") return
        if (unlockMs === 0) out = 1
        else outAnim.start()
    }

    // ------------------------------------------------------------ who and what
    property int userIndex: typeof userModel !== "undefined" && userModel.lastIndex >= 0 ? userModel.lastIndex : 0
    property int sessionIndex: typeof sessionModel !== "undefined" && sessionModel.lastIndex >= 0 ? sessionModel.lastIndex : 0
    readonly property int userCount: Math.max(1, users.count)
    readonly property int sessionCount: Math.max(1, sessions.count)

    // read the model rows through invisible delegates (SDDM models only expose roles to delegates)
    property string userName: ""
    property string realName: previewSettings ? "Preview" : ""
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

    // ------------------------------------------------------------ state: idle | busy | failed | power | success
    property string phase: "idle"
    property string powerText: ""
    property string info: ""            // what the login system says while signing in (e.g. "Place your finger…")
    onInfoChanged: if (info !== "") infoClear.restart()
    Timer { id: infoClear; interval: 6000; onTriggered: root.info = "" }
    readonly property bool capsLock: typeof keyboard !== "undefined" && keyboard.capsLock

    function login() {
        if (previewSettings || fingerprintSelected) return
        if (phase === "busy") return
        phase = "busy"
        info = ""
        if (typeof sddm !== "undefined") sddm.login(userName, password.text, sessionIndex)
    }
    function power(what, label) {
        if (previewSettings) return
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
            if (root.phase !== "success") root.info = message
        }
        function onResetRequested() {
            password.clear()
            root.phase = "idle"
            root.info = ""
        }
        function onLoginSucceeded() {
            root.phase = "success"
        }
        function onLoginFailed() {
            if (root.phase === "success") return
            root.info = ""
            root.phase = "failed"
            password.text = ""
            password.forceActiveFocus()
            if (!root.reducedMotion) shake.restart()
            backToIdle.restart()
        }
    }
    Timer { id: backToIdle; interval: 2600; onTriggered: if (root.phase === "failed") root.phase = "idle" }
    // waking from suspend: back to normal
    Timer { id: powerReset; interval: 8000; running: root.phase === "power"; onTriggered: root.phase = "idle" }

    // Idle mode changes presentation only. Authentication stays with the locker.
    property bool wallpaperOnly: false
    property real controlsOpacity: wallpaperOnly ? 0 : 1
    Behavior on controlsOpacity {
        enabled: !root.reducedMotion
        NumberAnimation { duration: root.wallpaperOnly ? 500 : 180; easing.type: Easing.InOutSine }
    }
    function noteActivity() {
        if (!lockMode) return
        wallpaperOnly = false
        if (phase === "idle") idleCountdown.restart()
    }
    Timer {
        id: idleCountdown
        interval: 20000
        running: root.lockMode && root.phase === "idle" && !root.wallpaperOnly
        onTriggered: {
            reveal.shown = false
            password.clear()
            if (!root.fingerprintSelected) password.forceActiveFocus()
            root.wallpaperOnly = true
        }
    }
    Keys.onPressed: event => { root.noteActivity(); event.accepted = false }
    HoverHandler {
        enabled: root.lockMode
        readonly property point location: point.position
        onLocationChanged: root.noteActivity()
    }
    TapHandler {
        enabled: root.lockMode
        acceptedButtons: Qt.AllButtons
        onPressedChanged: if (pressed) root.noteActivity()
    }
    WheelHandler {
        enabled: root.lockMode
        onWheel: event => { root.noteActivity(); event.accepted = false }
    }

    // ------------------------------------------------------------ background
    Item {
        id: bg
        anchors.fill: parent
        readonly property bool liveLock: root.lockMode && movie
        readonly property bool direct: liveLock && root.blurAmount === 0
        visible: direct
        layer.enabled: !direct
        readonly property string media: root.cfg("background", "")
        readonly property bool movie: /[.]mp4$/i.test(media)
        // Present the lock controls and poster before initializing Qt Multimedia.
        property bool presented: false
        Connections {
            target: root.Window.window
            enabled: root.lockMode && !bg.presented
            function onFrameSwapped() {
                if (root.animateLock) clockEntrance.start()
                bg.presented = true
            }
        }
        readonly property int status: player.item && player.item.ready ? Image.Ready : poster.status
        Image {
            id: poster
            anchors.fill: parent
            source: bg.movie ? (root.previewSettings ? "" : "background.jpg") : bg.media
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }
        Loader {
            id: player
            anchors.fill: parent
            active: bg.movie && (!root.lockMode || (bg.presented && !clockEntrance.running))
            asynchronous: root.lockMode
            source: "VideoWallpaper.qml"
            onLoaded: item.videoUrl = Qt.binding(() => Qt.resolvedUrl(bg.media))
        }
    }
    MultiEffect {
        id: bgView
        anchors.fill: parent
        source: bg.direct ? null : bg
        visible: !bg.direct && bg.status === Image.Ready
        blurEnabled: !bg.direct
        blurMax: 64
        blur: root.blurAmount * (1 - root.seg(0.1, 0.9))
        brightness: -root.darken * (1 - root.seg(0.1, 0.9))
        saturation: 0.1 + 0.9 * root.seg(0.1, 0.9)
        transform: Scale { origin.x: bgView.width / 2; origin.y: bgView.height / 2; xScale: root.reducedMotion ? 1 : 1 + 0.05 * root.seg(0.1, 1); yScale: xScale }
        // a very slow drift, so the screen never looks frozen
        SequentialAnimation on scale {
            running: root.lively && !bg.liveLock
            loops: Animation.Infinite
            NumberAnimation { from: 1.0; to: 1.025; duration: 45000; easing.type: Easing.InOutSine }
            NumberAnimation { from: 1.025; to: 1.0; duration: 45000; easing.type: Easing.InOutSine }
        }
    }
    Rectangle {
        anchors.fill: parent
        visible: bg.direct
        color: "black"
        opacity: root.controlsOpacity * root.darken * (1 - root.seg(0.1, 0.9))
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
        opacity: root.controlsOpacity * (1 - root.seg(0.1, 0.9))
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.45) }
            GradientStop { position: 0.45; color: Qt.rgba(0, 0, 0, 0.15) }
            GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.55) }
        }
    }

    // ------------------------------------------------------------ the notch
    Item {
        id: notch
        readonly property string mode: root.phase === "success" ? "success"
            : root.phase === "failed" ? "failed"
            : root.info !== "" ? "info"
            : root.phase === "busy" ? "busy"
            : root.phase === "power" ? "power"
            : root.capsLock ? "caps" : "idle"
        readonly property color tint: mode === "success" ? root.good : mode === "failed" ? root.bad : mode === "caps" ? root.warn
            : mode === "busy" || mode === "info" ? root.accent : root.subtext
        readonly property string label: mode === "success" ? (root.lockMode ? "Unlocked" : "Welcome")
            : mode === "failed" ? "Wrong password"
            : mode === "busy" ? (root.lockMode ? "Unlocking…" : "Signing in…")
            : mode === "info" ? root.info
            : mode === "caps" ? "Caps Lock is on"
            : mode === "power" ? root.powerText
            : root.lockMode ? "Locked"
            : (typeof sddm !== "undefined" && sddm.hostName ? sddm.hostName : "Welcome")
        readonly property string icon: mode === "success" ? root.glyph(0xF012C)
            : mode === "failed" ? root.glyph(0xF0026)
            : mode === "caps" ? root.glyph(0xF0632)
            : mode === "power" ? root.glyph(0xF0425)
            : mode === "info" ? root.glyph(0xF0237)
            : mode === "busy" ? "" : root.glyph(0xF033E)

        width: Math.max(150, notchRow.implicitWidth + 44)
        height: mode === "idle" ? 34 : 42
        x: Math.round((root.width - width) / 2)
        y: Math.round(-(height + 14) * (1 - root.introNotch) - (root.unlockStyle === "fade" ? 0 : height + 14) * root.seg(0.72, 1))
        opacity: root.controlsOpacity * (root.unlockStyle === "fade" ? 1 - root.out : 1)
        Behavior on width { enabled: !root.reducedMotion; NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        Behavior on height { enabled: !root.reducedMotion; NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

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
                            running: !root.reducedMotion && notch.mode === "busy"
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
            Typewriter {
                id: notchText
                anchors.verticalCenter: parent.verticalCenter
                full: notch.label
                speed: 22
                textColor: notch.mode === "idle" ? root.subtext : root.text
                caretColor: notch.tint
                family: root.mono
                pixelSize: 13
                weight: Font.Bold
                caretHold: 0
            }
        }
    }

    // ------------------------------------------------------------ clock
    // Animate the composed clock and greeting without re-laying out text.
    readonly property bool animateLock: lockMode && !previewSettings && !reducedMotion
    SequentialAnimation {
        id: clockEntrance
        // Let the compositor present the lock surface before the entrance.
        PauseAnimation { duration: 160 }
        ParallelAnimation {
            YAnimator { target: clockContents; from: 42; to: 0; duration: 760; easing.type: Easing.OutCubic }
            OpacityAnimator { target: clockContents; from: 0; to: 1; duration: 580; easing.type: Easing.InOutSine }
            SequentialAnimation {
                PauseAnimation { duration: 310 }
                ParallelAnimation {
                    OpacityAnimator { target: welcome; from: 0; to: 0.85; duration: 580; easing.type: Easing.InOutSine }
                    NumberAnimation { target: greetingOffset; property: "y"; from: 16; to: 0; duration: 620; easing.type: Easing.OutCubic }
                }
            }
        }
    }
    Item {
        id: clockBox
        width: clockContents.implicitWidth
        height: clockContents.implicitHeight
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(root.height * 0.11) + (root.lockMode ? 12 : 40) * (1 - root.introClock) - (root.unlockStyle === "fade" ? 0 : 80) * root.seg(0, 0.6)
        opacity: root.controlsOpacity * root.introClock * (1 - root.seg(0, 0.5))
        Column {
            id: clockContents
            opacity: root.animateLock ? 0 : 1
            spacing: 4
            // each character rolls up when it changes
            Row {
                id: clock
                anchors.horizontalCenter: parent.horizontalCenter
                readonly property int size: Math.round(Math.min(root.height * 0.16, 160))
                Repeater {
                    model: root.clockText.length
                    Item {
                        id: cell
                        required property int index
                        readonly property string ch: root.clockText.charAt(index)
                        width: cur.implicitWidth
                        height: cur.implicitHeight
                        property bool initialized: false
                        Component.onCompleted: {
                            cur.text = ch
                            initialized = true
                        }
                        onChChanged: {
                            if (!initialized || cur.text === ch) return
                            roll.stop()
                            old.text = cur.text
                            cur.text = ch
                            cur.y = old.y = 0
                            cur.opacity = 1
                            old.opacity = 0
                            if (!root.reducedMotion && !root.previewSettings) roll.start()
                        }
                        Text {
                            id: cur
                            color: root.text
                            font.family: root.clockFont
                            font.pixelSize: clock.size
                            font.weight: Font.DemiBold
                            font.letterSpacing: -clock.size * 0.02
                            font.features: { "tnum": 1 }
                        }
                        Text {
                            id: old
                            opacity: 0
                            color: root.text
                            font: cur.font
                        }
                        ParallelAnimation {
                            id: roll
                            YAnimator { target: cur; from: clock.size * 0.18; to: 0; duration: 240; easing.type: Easing.OutCubic }
                            OpacityAnimator { target: cur; from: 0; to: 1; duration: 200; easing.type: Easing.OutCubic }
                            YAnimator { target: old; from: 0; to: -clock.size * 0.18; duration: 240; easing.type: Easing.OutCubic }
                            OpacityAnimator { target: old; from: 1; to: 0; duration: 150 }
                        }
                    }
                }
            }
            Text {
                id: date
                anchors.horizontalCenter: parent.horizontalCenter
                color: root.subtext
                font.family: root.font
                font.pixelSize: 20
                font.weight: Font.Medium
                text: Qt.formatDate(root.now, "dddd, d MMMM")
            }
            Text {
                id: welcome
                transform: Translate { id: greetingOffset }
                visible: root.lockMode
                anchors.horizontalCenter: parent.horizontalCenter
                topPadding: 10
                text: root.greeting
                color: root.text
                font.family: root.font
                font.pixelSize: 17
                opacity: root.animateLock ? 0 : 0.85
            }
            Item {
                visible: !root.lockMode
                width: greet.implicitWidth
                height: greet.implicitHeight + 10
                anchors.horizontalCenter: parent.horizontalCenter
                Typewriter {
                    id: greet
                    anchors.bottom: parent.bottom
                    full: !root.lockMode && root.introClock > 0.6 ? root.greeting : ""
                    speed: 55
                    textColor: root.text
                    caretColor: root.accent
                    family: root.font
                    pixelSize: 17
                    weight: Font.Normal
                    opacity: 0.85
                }
            }
        }
    }

    // ------------------------------------------------------------ the sign-in card
    Item {
        id: cardBox
        width: 380
        height: root.fingerprint || root.fingerprintAvailable ? 342 : 300
        anchors.horizontalCenter: parent.horizontalCenter
        // just under the clock, with a little air
        readonly property real restY: root.position === "center" ? Math.round((root.height - height) / 2 + root.height * 0.04)
            : Math.round(root.height * 0.11 + clockBox.height + root.height * 0.06)
        readonly property real fitScale: Math.min(1, Math.max(0.58,
            (root.height - restY - (root.lockMode ? 130 : 48)) / height))
        readonly property real exitTravel: root.unlockStyle === "notch" ? restY - 8
            : root.unlockStyle === "lift" ? 72 : 0
        y: restY + Math.round(28 * (1 - root.introCard)) - exitTravel * root.seg(0, 0.6)
        transformOrigin: Item.Top
        scale: fitScale * (root.unlockStyle === "notch" ? 1 - 0.86 * root.seg(0, 0.6) : 1)
        opacity: root.controlsOpacity * root.introCard * (1 - (root.unlockStyle === "fade" ? root.out : root.seg(0.3, 0.62)))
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
                sourceItem: bg.liveLock ? poster : bg
                sourceRect: Qt.rect(cardBox.x, cardBox.restY, cardBox.width, cardBox.height)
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
            Behavior on border.color { enabled: !root.reducedMotion; ColorAnimation { duration: 200 } }
        }

        Column {
            anchors.centerIn: parent
            width: parent.width - 48
            spacing: 14

            // avatar, with arrows to switch user when there are several
            Item {
                width: parent.width
                height: 96
                // a soft glow behind the picture that breathes, and flares when you type
                Item {
                    id: haloSrc
                    width: 96; height: 96
                    anchors.centerIn: ring
                    visible: false
                    layer.enabled: true
                    Rectangle { anchors.fill: parent; radius: width / 2; color: root.phase === "failed" ? root.bad : root.accent }
                }
                MultiEffect {
                    id: halo
                    source: haloSrc
                    anchors.fill: haloSrc
                    visible: root.lively && !bg.liveLock
                    blurEnabled: true
                    blurMax: 48
                    blur: 1
                    property real breath: 0.25
                    property real flare: 0
                    opacity: Math.min(0.9, breath + flare)
                    scale: 1.05 + flare * 0.25
                    SequentialAnimation on breath {
                        running: root.lively && !bg.liveLock
                        loops: Animation.Infinite
                        NumberAnimation { to: 0.45; duration: 2600; easing.type: Easing.InOutSine }
                        NumberAnimation { to: 0.2; duration: 2600; easing.type: Easing.InOutSine }
                    }
                    NumberAnimation on flare { id: flareOut; running: false; from: 0.45; to: 0; duration: 600; easing.type: Easing.OutCubic }
                }
                Rectangle {
                    id: ring
                    width: 96; height: 96; radius: 48
                    anchors.horizontalCenter: parent.horizontalCenter
                    color: "transparent"
                    border.width: 3
                    border.color: root.phase === "failed" ? root.bad : root.accent
                    Behavior on border.color { enabled: !root.reducedMotion; ColorAnimation { duration: 200 } }
                    SequentialAnimation {
                        id: keyPulse
                        NumberAnimation { target: ring; property: "scale"; to: 1.045; duration: 70; easing.type: Easing.OutQuad }
                        NumberAnimation { target: ring; property: "scale"; to: 1; duration: 260; easing.type: Easing.OutBack }
                    }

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
                visible: !root.fingerprintSelected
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
                    Behavior on border.color { enabled: !root.reducedMotion; ColorAnimation { duration: 160 } }

                    TextInput {
                        id: password
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 44
                        verticalAlignment: TextInput.AlignVCenter
                        echoMode: reveal.shown ? TextInput.Normal : TextInput.Password
                        passwordCharacter: "•"
                        // Use Qt's masked rendering while editing within the password.
                        readonly property bool nativeRendering: root.reducedMotion || reveal.shown || cursorPosition < length || selectedText.length > 0
                        color: nativeRendering ? root.text : "transparent"
                        selectionColor: nativeRendering ? root.accent : "transparent"
                        selectedTextColor: nativeRendering ? "#ffffff" : "transparent"
                        cursorDelegate: Rectangle {
                            width: 2
                            color: root.accent
                            visible: password.nativeRendering && password.activeFocus
                            SequentialAnimation on opacity { running: !bg.liveLock && !root.reducedMotion; loops: Animation.Infinite; NumberAnimation { to: 0; duration: 500 } NumberAnimation { to: 1; duration: 500 } }
                        }
                        property int lastLength: 0
                        property int dotsLive: 0        // characters with a dot (leaving dots are after them)
                        onTextChanged: {
                            if (root.reducedMotion) return
                            while (dotsLive < text.length) { dotsModel.insert(dotsLive, { gone: false }); dotsLive++ }
                            while (dotsLive > text.length) { dotsLive--; dotsModel.setProperty(dotsLive, "gone", true) }
                            if (text.length > lastLength) { keyPulse.restart(); flareOut.restart() }
                            lastLength = text.length
                        }
                        font.family: root.mono
                        font.pixelSize: 15
                        clip: true
                        Accessible.name: "Password"
                        focus: true
                        enabled: root.phase !== "busy"
                        onAccepted: root.login()
                        Keys.onPressed: event => { root.noteActivity(); event.accepted = false }
                        Keys.onEscapePressed: { root.noteActivity(); text = "" }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: password.text === ""
                            x: password.activeFocus && !reveal.shown ? 10 : 0
                            text: "Password"
                            color: root.dim
                            font.family: root.font
                            font.pixelSize: 14
                        }
                    }
                    // the hidden password: each key drops a little accent bar out of the caret that
                    // melts into a soft dot; deleted ones shrink away and the row glides to fit.
                    // (the real characters are never drawn, not even for a moment)
                    ListModel { id: dotsModel }
                    Item {
                        anchors.fill: password
                        clip: true
                        visible: !password.nativeRendering
                        Row {
                            id: dotsRow
                            anchors.verticalCenter: parent.verticalCenter
                            x: Math.min(0, parent.width - width - 4)
                            spacing: 0
                            Repeater {
                                model: dotsModel
                                Item {
                                    id: slot
                                    required property int index
                                    required property bool gone
                                    property real t: 0          // 0: a bar just out of the caret, 1: a settled dot
                                    property real wave: 0       // the signing-in ripple
                                    width: 0
                                    height: 22
                                    anchors.verticalCenter: parent.verticalCenter
                                    function mix(a, b, k) { return Qt.rgba(a.r + (b.r - a.r) * k, a.g + (b.g - a.g) * k, a.b + (b.b - a.b) * k, 1) }
                                    // a soft glow that fades as the dot settles
                                    Rectangle {
                                        anchors.centerIn: shape
                                        width: 20; height: 20; radius: 10
                                        color: root.accent
                                        opacity: (1 - slot.t) * 0.35
                                        scale: 0.6 + slot.t * 0.6
                                    }
                                    Rectangle {
                                        id: shape
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.verticalCenterOffset: -slot.wave * 4
                                        width: 2 + 7 * slot.t
                                        height: 20 - 11 * slot.t
                                        radius: Math.min(width, height) / 2
                                        color: root.phase === "failed" ? root.bad : slot.mix(root.accent, root.text, slot.t)
                                        Behavior on color { enabled: !root.reducedMotion; ColorAnimation { duration: 200 } }
                                    }
                                    Component.onCompleted: enter.start()
                                    ParallelAnimation {
                                        id: enter
                                        NumberAnimation { target: slot; property: "width"; to: 16; duration: 240; easing.type: Easing.OutCubic }
                                        SequentialAnimation {
                                            PauseAnimation { duration: 40 }
                                            NumberAnimation { target: slot; property: "t"; to: 1; duration: 420; easing.type: Easing.OutBack; easing.overshoot: 1.6 }
                                        }
                                    }
                                    onGoneChanged: if (gone) { enter.stop(); leave.start() }
                                    SequentialAnimation {
                                        id: leave
                                        ParallelAnimation {
                                            NumberAnimation { target: shape; property: "scale"; to: 0; duration: 200; easing.type: Easing.InBack }
                                            NumberAnimation { target: slot; property: "width"; to: 0; duration: 240; easing.type: Easing.InOutCubic }
                                        }
                                        ScriptAction { script: dotsModel.remove(slot.index) }
                                    }
                                    // while signing in, a ripple runs along the dots
                                    SequentialAnimation on wave {
                                        running: !root.reducedMotion && root.phase === "busy" && !slot.gone
                                        loops: Animation.Infinite
                                        PauseAnimation { duration: (slot.index % 12) * 70 }
                                        NumberAnimation { to: 1; duration: 260; easing.type: Easing.OutQuad }
                                        NumberAnimation { to: 0; duration: 300; easing.type: Easing.InQuad }
                                        PauseAnimation { duration: 500 }
                                        onRunningChanged: if (!running) slot.wave = 0
                                    }
                                }
                            }
                            Rectangle {
                                width: 2; height: 20
                                anchors.verticalCenter: parent.verticalCenter
                                radius: 1
                                color: root.accent
                                visible: password.activeFocus && root.phase !== "busy"
                                SequentialAnimation on opacity {
                                    loops: Animation.Infinite
                                    running: !bg.liveLock && !root.reducedMotion && password.activeFocus
                                    NumberAnimation { to: 0; duration: 520; easing.type: Easing.InOutQuad }
                                    NumberAnimation { to: 1; duration: 520; easing.type: Easing.InOutQuad }
                                }
                            }
                        }
                    }
                    Text {
                        id: reveal
                        property bool shown: false
                        anchors.right: parent.right
                        anchors.rightMargin: 14
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.glyph(shown ? 0xF0209 : 0xF0208)
                        color: activeFocus ? root.accent : revealMouse.containsMouse ? root.text : root.subtext
                        activeFocusOnTab: true
                        Accessible.role: Accessible.Button
                        Accessible.name: shown ? "Hide password" : "Show password"
                        Accessible.onPressAction: shown = !shown
                        Keys.onSpacePressed: shown = !shown
                        Keys.onReturnPressed: shown = !shown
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
                    activeFocusOnTab: enabled
                    enabled: root.phase !== "busy" && root.phase !== "success"
                    Accessible.role: Accessible.Button
                    Accessible.name: root.lockMode ? "Unlock" : "Sign in"
                    Accessible.onPressAction: root.login()
                    Keys.onSpacePressed: root.login()
                    Keys.onReturnPressed: root.login()
                    border.width: activeFocus ? 2 : 0
                    border.color: root.text
                    color: goMouse.pressed ? Qt.darker(root.accent, 1.2) : goMouse.containsMouse ? Qt.lighter(root.accent, 1.12) : root.accent
                    scale: !root.reducedMotion && goMouse.pressed ? 0.94 : 1
                    Behavior on scale { enabled: !root.reducedMotion; NumberAnimation { duration: 120 } }
                    Text {
                        anchors.centerIn: parent
                        text: root.glyph(0xF0054)
                        color: root.onAccent
                        font.family: root.mono
                        font.pixelSize: 20
                    }
                    MouseArea { id: goMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.login() }
                }
            }

            Text {
                width: parent.width
                height: 44
                visible: root.fingerprintSelected
                text: root.fingerprintRequested ? "Touch the fingerprint reader" : "Fingerprint scan is idle"
                color: root.subtext
                font.family: root.font
                font.pixelSize: 14
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }

            Row {
                visible: root.fingerprintAvailable
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 8
                QQC2.Button {
                    text: "Use password"
                    flat: true
                    visible: root.fingerprintSelected
                    onClicked: sddm.selectFingerprint(false)
                }
                QQC2.Button {
                    text: root.fingerprintSelected ? "Retry fingerprint" : "Use fingerprint"
                    enabled: !root.fingerprintRequested
                    flat: true
                    onClicked: sddm.selectFingerprint(true)
                }
            }

            Row {
                visible: root.fingerprint && !root.lockMode
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 7
                Text { text: root.glyph(0xF0237); color: root.accent; font.family: root.mono; font.pixelSize: 14; anchors.verticalCenter: parent.verticalCenter }
                Text {
                    text: password.text === "" ? "Press Enter, then touch the fingerprint reader" : "Or leave it empty to use your fingerprint"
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
        opacity: root.controlsOpacity * root.introCard * (1 - root.seg(0, 0.4))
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
        opacity: root.controlsOpacity * root.introCard * (1 - root.seg(0, 0.4))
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
        opacity: root.controlsOpacity * root.introCard * (1 - root.seg(0, 0.4))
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

    // Two matte panels close around the accent seam. A lock screen opens again onto
    // the wallpaper; SDDM holds the matte as a hand-off to Plasma's splash.
    Item {
        anchors.fill: parent
        visible: root.unlockStyle === "aperture" && root.out > 0
        readonly property real coverage: root.seg(0.08, 0.52)
            * (root.lockMode ? 1 - root.seg(0.57, 0.95) : 1)
        Rectangle {
            anchors.top: parent.top
            width: parent.width
            height: Math.ceil(parent.height * parent.coverage / 2)
            gradient: Gradient {
                GradientStop { position: 0; color: "#080a0d" }
                GradientStop { position: 1; color: "#141a21" }
            }
        }
        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: Math.ceil(parent.height * parent.coverage / 2)
            gradient: Gradient {
                GradientStop { position: 0; color: "#141a21" }
                GradientStop { position: 1; color: "#080a0d" }
            }
        }
        Rectangle {
            anchors.centerIn: parent
            width: parent.width * 0.30 * root.seg(0.32, 0.54)
            height: 1
            opacity: root.seg(0.41, 0.53) * (1 - root.seg(0.56, 0.84))
            color: root.accent
        }
    }

    // signed in at boot: ends in black, where Plasma's splash starts. (The lock screen ends on the
    // un-blurred wallpaper instead: the desktop behind it has the same one.)
    Rectangle {
        anchors.fill: parent
        color: "#000000"
        opacity: root.lockMode ? 0 : 0.85 * root.seg(root.unlockStyle === "aperture" ? 0.8 : 0.6, 1)
    }

    // ------------------------------------------------------------ small parts
    // text that types itself out, with a caret that blinks for a moment afterwards
    component Typewriter: Item {
        id: tw
        property string full: ""
        property int speed: 40              // ms per character
        property color textColor: "#ffffff"
        property color caretColor: "#3daee9"
        property string family: "Inter"
        property int pixelSize: 14
        property int weight: Font.Normal
        property int caretHold: 2600        // how long the caret stays after typing (0: none)
        property int count: 0
        readonly property bool typing: count < full.length
        property bool caretOn: false
        // the full width from the start, so centred text doesn't slide while it types
        implicitWidth: Math.ceil(metrics.advanceWidth) + 4
        implicitHeight: label.implicitHeight
        onFullChanged: {
            count = root.reducedMotion ? full.length : 0
            caretOn = !root.reducedMotion && !root.previewSettings && full !== ""
            if (!root.reducedMotion && !root.previewSettings) typer.restart()
        }
        Timer {
            id: typer
            interval: tw.speed
            repeat: true
            onTriggered: {
                if (tw.count < tw.full.length) tw.count++
                else { stop(); if (tw.caretHold > 0) hide.restart(); else tw.caretOn = false }
            }
        }
        Timer { id: hide; interval: tw.caretHold; onTriggered: tw.caretOn = false }
        TextMetrics { id: metrics; text: tw.full; font: label.font }
        Text {
            id: label
            text: root.reducedMotion || root.previewSettings ? tw.full : tw.full.substring(0, tw.count)
            color: tw.textColor
            font.family: tw.family
            font.pixelSize: tw.pixelSize
            font.weight: tw.weight
        }
        Rectangle {
            x: label.contentWidth + 2       // right after the last typed letter
            width: 2
            height: Math.round(tw.pixelSize * 1.15)
            anchors.verticalCenter: label.verticalCenter
            radius: 1
            color: tw.caretColor
            visible: tw.caretOn
            opacity: tw.typing ? 1 : blink.value
            QtObject { id: blink; property real value: 1 }
            SequentialAnimation {
                running: !bg.liveLock && tw.caretOn && !tw.typing
                loops: Animation.Infinite
                NumberAnimation { target: blink; property: "value"; to: 0; duration: 480; easing.type: Easing.InOutQuad }
                NumberAnimation { target: blink; property: "value"; to: 1; duration: 480; easing.type: Easing.InOutQuad }
            }
        }
    }

    component SquareButton: Rectangle {
        id: sb
        property string glyph: ""
        property string tip: ""
        property bool danger: false
        signal clicked()
        width: 42; height: 42; radius: 12
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: tip
        Accessible.onPressAction: sb.clicked()
        Keys.onSpacePressed: sb.clicked()
        Keys.onReturnPressed: sb.clicked()
        color: sbMouse.containsMouse ? (danger ? Qt.rgba(0.85, 0.27, 0.33, 0.35) : Qt.rgba(1, 1, 1, 0.16)) : Qt.rgba(1, 1, 1, 0.08)
        border.width: 1
        border.color: activeFocus ? root.accent : Qt.rgba(1, 1, 1, 0.08)
        scale: !root.reducedMotion && sbMouse.pressed ? 0.92 : 1
        Behavior on color { enabled: !root.reducedMotion; ColorAnimation { duration: 140 } }
        Behavior on scale { enabled: !root.reducedMotion; NumberAnimation { duration: 120 } }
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
            opacity: sb.activeFocus || sbMouse.containsMouse ? 1 : 0
            color: "#ffffff"
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 11
            Behavior on opacity { enabled: !root.reducedMotion; NumberAnimation { duration: 140 } }
        }
    }

    component Pill: Rectangle {
        id: pill
        property string glyph: ""
        property string label: ""
        property bool clickable: false
        signal clicked()
        height: 34
        activeFocusOnTab: clickable
        Accessible.role: clickable ? Accessible.Button : Accessible.StaticText
        Accessible.name: label
        Accessible.onPressAction: if (clickable) pill.clicked()
        Keys.onSpacePressed: if (clickable) pill.clicked()
        Keys.onReturnPressed: if (clickable) pill.clicked()
        width: pillRow.implicitWidth + 26
        radius: 10
        color: pillMouse.containsMouse && clickable ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.08)
        border.width: 1
        border.color: activeFocus ? root.accent : Qt.rgba(1, 1, 1, 0.08)
        Behavior on color { enabled: !root.reducedMotion; ColorAnimation { duration: 140 } }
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

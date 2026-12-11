// The lock screen: the login screen (Main.qml, the same file SDDM uses) on top of
// Plasma's screen locker. This file only translates between the two: the locker's
// `authenticator` (PAM, password and fingerprint) stands in for SDDM.
import QtQuick
import org.kde.plasma.private.sessions
import org.kde.plasma.private.keyboardindicator as KeyboardIndicator

Item {
    id: lock
    // what the screen locker expects on the root item
    property bool debug: false
    property string notification
    property bool viewVisible: false
    signal clearPassword()
    signal notificationRepeated()
    implicitWidth: 800
    implicitHeight: 600

    property string pending: ""     // typed before PAM was ready for it
    // unlocked: the animation is playing. From here on the locker only tears down its
    // password/fingerprint checks, which report "failed": none of that is shown.
    property bool unlocking: false

    SessionManagement { id: sessionManagement }
    KeyboardIndicator.KeyState { id: caps; key: Qt.Key_CapsLock }

    // ---- what Main.qml expects from SDDM
    QtObject {
        id: sddm
        readonly property string hostName: ""
        readonly property bool canSuspend: sessionManagement.canSuspend
        readonly property bool canReboot: false
        readonly property bool canPowerOff: false
        signal loginFailed()
        signal loginSucceeded()
        signal resetRequested()
        signal informationMessage(string message)
        function login(user, password, session) {
            if (authenticator.pamTimeout) lock.pending = password
            else authenticator.respond(password)
        }
        function suspend() { sessionManagement.suspend() }
        function reboot() {}
        function powerOff() {}
    }
    QtObject {
        id: config
        property string lockMode: "true"
        property string fingerprint: "@FINGERPRINT@"
        property string background: "background.jpg"
        // Appearance (Setup Store) rewrites these
        property string blur: "0.55"
        property string darken: "0.12"
        property string accent: "#3daee9"
        property string clockFormat: "HH:mm"
        property string position: "high"
        property string motion: "lively"
        property string unlockStyle: "notch"
    }
    QtObject {
        id: keyboard
        readonly property bool capsLock: caps.locked
        property var layouts: []
        property int currentLayout: 0
    }
    ListModel { id: userModel }
    Component.onCompleted: userModel.append({
        name: kscreenlocker_userName,
        realName: kscreenlocker_userName,
        icon: kscreenlocker_userImage !== "" ? "file://" + kscreenlocker_userImage : ""
    })

    // Release the reader when the greeter goes idle. The timer starts a new
    // authentication attempt as soon as the greeter becomes visible again.
    onViewVisibleChanged: {
        if (!viewVisible && !unlocking && !authenticator.unlocked) {
            lock.pending = ""
            authenticator.stopAuthenticating()
            sddm.resetRequested()
        }
    }

    // ---- the locker's side
    Connections {
        target: authenticator
        function onFailed(kind) {
            if (lock.unlocking || !lock.viewVisible) return
            if (kind === 0) sddm.loginFailed()                       // the password
            else sddm.informationMessage("Fingerprint not recognised") // fingerprint etc.
            authenticator.startAuthenticating()
        }
        function onSucceeded() {
            if (lock.unlocking) return
            lock.unlocking = true
            authenticator.stopAuthenticating()
            sddm.loginSucceeded()               // plays the unlock animation, then the locker closes
            closeLater.interval = ui.item && ui.item.unlockMs ? ui.item.unlockMs + 50 : 0
            closeLater.start()
        }
        function onInfoMessageChanged() { if (!lock.unlocking && lock.viewVisible && authenticator.infoMessage) sddm.informationMessage(authenticator.infoMessage) }
        function onErrorMessageChanged() { if (!lock.unlocking && lock.viewVisible && authenticator.errorMessage) sddm.informationMessage(authenticator.errorMessage) }
        function onPamTimeoutChanged() {
            if (!authenticator.pamTimeout && lock.pending.length > 0) {
                authenticator.respond(lock.pending)
                lock.pending = ""
            }
        }
    }
    Timer { id: closeLater; onTriggered: Qt.quit() }
    // keeps PAM (and the fingerprint reader) listening while the lock screen is on screen
    Timer {
        interval: 1000
        repeat: true
        triggeredOnStart: true
        running: lock.viewVisible && !authenticator.unlocked && !lock.unlocking
        onTriggered: authenticator.startAuthenticating()
    }

    Loader {
        id: ui
        anchors.fill: parent
        focus: true
        source: "Main.qml"
    }

    // what's playing, at the bottom (lock screen only). Loaded on its own: if it fails, unlocking still works.
    Loader {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 28
        source: "MediaCard.qml"
        asynchronous: true
        onLoaded: {
            item.accent = Qt.binding(() => config.accent)
            item.opacityScale = Qt.binding(() => ui.item ? ui.item.introCard * (1 - ui.item.seg(0, 0.4)) : 1)
        }
    }
}

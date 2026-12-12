// Ported from caelestia-dev-suite/components/animated-timer (7e68864).
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window

Rectangle {
    id: root
    property bool increase: true
    property bool motion: true
    property bool holding: false
    property int repeats: 0
    signal stepped(int delta)
    signal scrolled(var event)
    implicitWidth: 32
    implicitHeight: 20
    radius: 8
    color: mouse.containsMouse || holding ? Theme.card : "transparent"
    opacity: enabled ? 1 : 0.25
    border.color: activeFocus ? Theme.accentInk : "transparent"
    Behavior on color { ColorAnimation { duration: root.motion ? 140 : 0 } }
    function beginHold() {
        if (!enabled || !visible || holding) return;
        holding = true; repeats = 0;
        stepped(increase ? 1 : -1);
        repeatTimer.interval = 340; repeatTimer.restart();
    }
    function endHold() { holding = false; repeatTimer.stop(); }
    onEnabledChanged: if (!enabled) endHold()
    onVisibleChanged: if (!visible) endHold()
    Component.onDestruction: endHold()
    Timer {
        id: repeatTimer
        repeat: true
        onTriggered: {
            if (!root.holding || !root.enabled || !root.visible) { root.endHold(); return; }
            root.repeats++;
            root.stepped(root.increase ? 1 : -1);
            interval = Math.max(35, Math.round(180 * Math.pow(0.84, root.repeats - 1)));
        }
    }
    Icon {
        anchors.centerIn: parent
        text: Theme.icon(root.increase ? 0xF0143 : 0xF0140)
        size: 17
        color: Theme.subtext
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true; preventStealing: true
        cursorShape: Qt.PointingHandCursor
        onPressed: root.beginHold()
        onReleased: root.endHold()
        onCanceled: root.endHold()
        onExited: root.endHold()
        onWheel: event => root.scrolled(event)
    }
    activeFocusOnTab: true
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return) {
            if (!event.isAutoRepeat) beginHold();
            event.accepted = true;
        }
    }
    Keys.onReleased: event => {
        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return) {
            if (!event.isAutoRepeat) endHold();
            event.accepted = true;
        }
    }
    onActiveFocusChanged: if (!activeFocus && !mouse.pressed) endHold()
    Connections {
        target: root.Window.window
        function onActiveChanged() { if (!root.Window.window.active) root.endHold(); }
    }
    Accessible.role: Accessible.Button
    Accessible.onPressAction: stepped(increase ? 1 : -1)
}

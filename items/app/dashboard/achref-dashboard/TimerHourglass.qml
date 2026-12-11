// Ported from caelestia-dev-suite/components/animated-timer (7e68864).
pragma ComponentBehavior: Bound
import QtQuick

Item {
    id: root
    required property var controller
    property bool animationActive: true
    property real fraction: controller.snapshot.fraction
    readonly property color outlineColor: Theme.subtext
    onOutlineColorChanged: { if (glass) glass.requestPaint(); }
    onSandColorChanged: { if (glass) glass.requestPaint(); }
    readonly property color sandColor: Theme.accentInk
    property real turn: 0
    property real phase: 0
    property int lastCycle: -1
    readonly property bool running: controller.snapshot.state === "Running"
    readonly property bool motion: controller.motion
    readonly property bool paintSand: !flip.running
    implicitWidth: 42; implicitHeight: 54

    function sync() {
        const state = controller.snapshot.state;
        const cycle = controller.snapshot.cycle;
        if (cycle !== lastCycle && state === "Running" && motion && animationActive && visible)
            flip.restart();
        lastCycle = cycle;
    }
    Connections { target: root.controller; function onSnapshotChanged() { root.sync(); } }
    Component.onCompleted: lastCycle = controller.snapshot.cycle
    onPaintSandChanged: glass.requestPaint()
    onAnimationActiveChanged: if (!animationActive) flip.stop()
    onMotionChanged: if (!motion) flip.stop()

    NumberAnimation {
        id: flip
        target: root
        property: "turn"
        from: 0
        to: 180
        duration: 380
        easing.type: Easing.InOutCubic
        onStopped: root.turn = 0
    }
    // Render at countdown speed. Qt Quick rotates the item without repainting every frame.
    Canvas {
        id: glass
        anchors.fill: parent
        rotation: root.turn
        onPaint: {
            const c = getContext("2d");
            c.reset();
            c.scale(width / 42, height / 54);
            const f = Math.max(0, Math.min(1, root.fraction));
            const sand = root.sandColor;
            c.fillStyle = sand;
            // Clip into the two transparent, rounded chambers.
            if (root.paintSand) {
                c.save();
                c.beginPath(); c.moveTo(8, 6); c.lineTo(34, 6); c.quadraticCurveTo(34, 17, 23, 26); c.lineTo(19, 26); c.quadraticCurveTo(8, 17, 8, 6); c.closePath(); c.clip();
                c.fillRect(6, 26 - 20 * Math.sqrt(f), 30, 22);
                c.restore();
                c.save();
                c.beginPath(); c.moveTo(19, 28); c.lineTo(23, 28); c.quadraticCurveTo(34, 37, 34, 48); c.lineTo(8, 48); c.quadraticCurveTo(8, 37, 19, 28); c.closePath(); c.clip();
                c.fillRect(6, 48 - 20 * Math.sqrt(1 - f), 30, 22);
                c.restore();
            }
            c.save();
            c.strokeStyle = root.outlineColor; c.lineWidth = 1.4;
            c.beginPath(); c.moveTo(9, 5); c.lineTo(33, 5); c.quadraticCurveTo(35, 18, 23, 27); c.quadraticCurveTo(35, 36, 33, 49); c.lineTo(9, 49); c.quadraticCurveTo(7, 36, 19, 27); c.quadraticCurveTo(7, 18, 9, 5); c.closePath(); c.stroke();
            c.lineCap = "round"; c.lineWidth = 2.5;
            c.beginPath(); c.moveTo(7, 3); c.lineTo(35, 3); c.moveTo(7, 51); c.lineTo(35, 51); c.stroke(); c.restore();
        }
    }
    onFractionChanged: glass.requestPaint()
    onVisibleChanged: if (visible) glass.requestPaint()
    // Six bounded grains; a paused animation preserves every grain's position.
    Repeater {
        model: 6
        Rectangle {
            required property int index
            width: Math.max(1, root.width / 28); height: width
            radius: width / 2
            color: root.sandColor
            x: root.width * 0.5 + ((index % 3) - 1) * width - width / 2
            y: root.height * (0.49 + ((root.phase + index / 6) % 1) * 0.33)
            visible: root.motion && root.animationActive && root.paintSand && root.fraction > 0
                     && (root.running || root.controller.snapshot.state === "Paused")
            opacity: 0.7
        }
    }
    NumberAnimation on phase {
        id: falling
        from: 0; to: 1; duration: 900; loops: Animation.Infinite
        running: root.motion && root.animationActive && root.visible
                 && (root.running || root.controller.snapshot.state === "Paused")
        paused: running && (!root.running || flip.running)
    }
}

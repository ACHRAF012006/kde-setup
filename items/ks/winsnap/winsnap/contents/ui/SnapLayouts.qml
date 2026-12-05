// Snap Layouts – Windows 11 style snap picker for KWin 6.
// Hover the maximize button for `hoverDelay` ms (or press Meta+Z) to pick a layout.
import QtQuick
import QtQuick.Layouts
import org.kde.kwin
import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore

Item {
    id: root

    property var cfg: ({})
    property var hoverWindow: null
    property var targetWindow: null
    property rect hotspot: Qt.rect(0, 0, 0, 0)
    property bool openedByShortcut: false
    property bool cursorEnteredPopup: false
    property bool closing: false
    // internalId -> { snapped: rect, restore: size }
    property var snapState: ({})
    property var hookedWindows: ({})

    // zones are fractions of the work area
    readonly property var layouts: [
        [{x: 0, y: 0, w: 1/2, h: 1}, {x: 1/2, y: 0, w: 1/2, h: 1}],
        [{x: 0, y: 0, w: 2/3, h: 1}, {x: 2/3, y: 0, w: 1/3, h: 1}],
        [{x: 0, y: 0, w: 1/3, h: 1}, {x: 1/3, y: 0, w: 1/3, h: 1}, {x: 2/3, y: 0, w: 1/3, h: 1}],
        [{x: 0, y: 0, w: 1/2, h: 1}, {x: 1/2, y: 0, w: 1/2, h: 1/2}, {x: 1/2, y: 1/2, w: 1/2, h: 1/2}],
        [{x: 0, y: 0, w: 1/2, h: 1/2}, {x: 1/2, y: 0, w: 1/2, h: 1/2}, {x: 0, y: 1/2, w: 1/2, h: 1/2}, {x: 1/2, y: 1/2, w: 1/2, h: 1/2}],
        [{x: 0, y: 0, w: 1/4, h: 1}, {x: 1/4, y: 0, w: 1/2, h: 1}, {x: 3/4, y: 0, w: 1/4, h: 1}]
    ]

    function loadConfig() {
        cfg = {
            hoverDelay: KWin.readConfig("hoverDelay", 500),
            buttonIndex: KWin.readConfig("buttonIndex", 1),
            buttonWidth: KWin.readConfig("buttonWidth", 0),
            buttonOffset: KWin.readConfig("buttonOffset", 0),
            gap: KWin.readConfig("gap", 8),
            restoreOnDrag: KWin.readConfig("restoreOnDrag", true),
            showHotspot: KWin.readConfig("showHotspot", false)
        };
    }

    // ---------- geometry helpers ----------
    function contains(r, p) {
        return r && p.x >= r.x && p.x < r.x + r.width && p.y >= r.y && p.y < r.y + r.height;
    }
    function clamp(v, lo, hi) { return Math.max(lo, Math.min(hi, v)); }
    function sameRect(a, b) {
        return a && b && Math.abs(a.x - b.x) < 2 && Math.abs(a.y - b.y) < 2
            && Math.abs(a.width - b.width) < 2 && Math.abs(a.height - b.height) < 2;
    }
    function isVisibleHere(w) {
        if (!w || w.deleted || w.minimized) return false;
        if (!(w.onAllDesktops || w.desktops.indexOf(Workspace.currentDesktop) !== -1)) return false;
        if (w.activities && w.activities.length > 0 && w.activities.indexOf(Workspace.currentActivity) === -1) return false;
        return true;
    }
    function windowAt(p) {
        const order = Workspace.stackingOrder;
        for (let i = order.length - 1; i >= 0; i--) {
            const w = order[i];
            if (isVisibleHere(w) && contains(w.frameGeometry, p)) return w;
        }
        return null;
    }
    // Area of the maximize button, estimated from the titlebar geometry.
    function hotspotFor(w) {
        if (!w || !w.normalWindow || !w.resizeable || !w.moveable || w.fullScreen) return null;
        const f = w.frameGeometry, c = w.clientGeometry;
        const titleH = c.y - f.y;
        if (titleH < 12) return null;               // no server-side titlebar
        const rightBorder = (f.x + f.width) - (c.x + c.width);
        const bw = cfg.buttonWidth > 0 ? cfg.buttonWidth : titleH;
        const right = f.x + f.width - rightBorder - cfg.buttonOffset - cfg.buttonIndex * bw;
        return Qt.rect(right - bw, f.y, bw, titleH);
    }

    // ---------- cursor tracking ----------
    function trackCursor() {
        const p = Workspace.cursorPos;

        if (closing) return;
        if (popup.visible) {
            const inPopup = contains(Qt.rect(popup.x, popup.y, popup.width, popup.height), p);
            if (inPopup) cursorEnteredPopup = true;
            if (inPopup || contains(hotspot, p)) closeTimer.stop();
            else if ((!openedByShortcut || cursorEnteredPopup) && !closeTimer.running) closeTimer.start();
            return;
        }

        const w = windowAt(p);
        const hs = (w && !w.move && !w.resize) ? hotspotFor(w) : null;

        if (cfg.showHotspot) {
            debugBox.visible = !!hs;
            if (hs) { debugBox.x = hs.x; debugBox.y = hs.y; debugFrame.width = hs.width; debugFrame.height = hs.height; }
        }

        if (hs && contains(hs, p)) {
            hotspot = hs;
            if (hoverWindow !== w) { hoverWindow = w; hoverTimer.restart(); }
        } else {
            hoverWindow = null;
            hoverTimer.stop();
        }
    }

    // ---------- popup ----------
    function openPopup(w, anchor, byShortcut) {
        targetWindow = w;
        hotspot = anchor;
        openedByShortcut = byShortcut;
        cursorEnteredPopup = false;
        closeTimer.stop();
        fadeOut.stop();
        closing = false;

        const area = Workspace.clientArea(KWin.MaximizeArea, w);
        popup.opacity = 0;
        popupContent.scale = 0.92;
        popup.visible = true;
        const pw = popup.width, ph = popup.height;
        popup.x = Math.round(clamp(anchor.x + anchor.width / 2 - pw / 2, area.x + 4, area.x + area.width - pw - 4));
        popup.y = Math.round(clamp(anchor.y + anchor.height + 4, area.y + 4, area.y + area.height - ph - 4));
        fadeIn.restart();
        if (byShortcut) shortcutTimeout.restart();
    }
    function closePopup() {
        if (popup.visible && !closing) {
            closing = true;
            fadeIn.stop();
            fadeOut.restart();
        }
        closeTimer.stop();
        shortcutTimeout.stop();
        hoverWindow = null;
    }

    // ---------- snapping ----------
    function snap(z) {
        const w = targetWindow;
        closePopup();
        if (!w || w.deleted) return;

        const area = Workspace.clientArea(KWin.MaximizeArea, w);
        const g = cfg.gap;
        const left = area.x + z.x * area.width + (z.x > 0.001 ? g / 2 : g);
        const top = area.y + z.y * area.height + (z.y > 0.001 ? g / 2 : g);
        const right = area.x + (z.x + z.w) * area.width - ((z.x + z.w) < 0.999 ? g / 2 : g);
        const bottom = area.y + (z.y + z.h) * area.height - ((z.y + z.h) < 0.999 ? g / 2 : g);
        const geo = Qt.rect(Math.round(left), Math.round(top), Math.round(right - left), Math.round(bottom - top));

        const id = w.internalId.toString();
        const prev = snapState[id];
        const restore = prev && sameRect(prev.snapped, w.frameGeometry)
            ? prev.restore
            : { width: w.frameGeometry.width, height: w.frameGeometry.height };

        if (w.maximizeMode !== 0) w.setMaximize(false, false);
        // mark the window so the "Snap Wobble" effect animates this geometry change
        const oldOpacity = w.opacity;
        w.opacity = 0.991;
        w.frameGeometry = geo;
        const unmark = Qt.createQmlObject('import QtQuick; Timer { interval: 900 }', root);
        unmark.triggered.connect(function () {
            if (!w.deleted && Math.abs(w.opacity - 0.991) < 0.003) w.opacity = oldOpacity;
            unmark.destroy();
        });
        unmark.start();
        snapState[id] = { snapped: geo, restore: restore };
        hookWindow(w);
        Workspace.activeWindow = w;
    }

    // Windows-like: dragging a snapped window gives it back its old size.
    function hookWindow(w) {
        const id = w.internalId.toString();
        if (hookedWindows[id]) return;
        hookedWindows[id] = true;
        w.interactiveMoveResizeStarted.connect(function () {
            const st = snapState[id];
            if (!st) return;
            delete snapState[id];
            if (!cfg.restoreOnDrag || !w.move || !sameRect(st.snapped, w.frameGeometry)) return;
            const p = Workspace.cursorPos, f = w.frameGeometry;
            const rel = (p.x - f.x) / f.width;
            w.frameGeometry = Qt.rect(Math.round(p.x - rel * st.restore.width), f.y,
                                      st.restore.width, st.restore.height);
        });
        w.closed.connect(function () { delete snapState[id]; delete hookedWindows[id]; });
    }

    Component.onCompleted: loadConfig()

    Connections {
        target: Workspace
        ignoreUnknownSignals: true
        function onCursorPosChanged() { root.trackCursor(); }
        function onWindowActivated(w) {
            if (popup.visible && w && w.normalWindow && w !== root.targetWindow) root.closePopup();
        }
        function onCurrentDesktopChanged() { root.closePopup(); }
    }

    Timer {
        id: hoverTimer
        interval: root.cfg.hoverDelay || 500
        onTriggered: {
            const w = root.hoverWindow;
            if (w && !w.deleted && !w.move && !w.resize && root.contains(root.hotspot, Workspace.cursorPos))
                root.openPopup(w, root.hotspot, false);
        }
    }
    Timer { id: closeTimer; interval: 350; onTriggered: root.closePopup() }
    Timer { id: shortcutTimeout; interval: 6000; onTriggered: if (!root.cursorEnteredPopup) root.closePopup() }

    ShortcutHandler {
        name: "Snap Layouts: Show for active window"
        text: "Snap Layouts: Show for active window"
        sequence: "Meta+Z"
        onActivated: {
            if (popup.visible) { root.closePopup(); return; }
            const w = Workspace.activeWindow;
            if (!w || !w.normalWindow || !w.resizeable) return;
            const f = w.frameGeometry;
            const hs = root.hotspotFor(w) || Qt.rect(f.x + f.width / 2, f.y, 1, 1);
            root.openPopup(w, hs, true);
            if (root.cfg.showHotspot && root.hotspotFor(w)) {
                debugBox.x = hs.x; debugBox.y = hs.y; debugFrame.width = hs.width; debugFrame.height = hs.height; debugBox.visible = true;
            }
        }
    }

    // ---------- UI ----------
    PlasmaCore.Dialog {
        id: popup
        title: "Snap Layouts"
        location: PlasmaCore.Types.Floating
        type: PlasmaCore.Dialog.PopupMenu
        flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.WindowDoesNotAcceptFocus
        hideOnWindowDeactivate: false
        visible: false

        mainItem: GridLayout {
            id: popupContent
            columns: 3
            rowSpacing: Kirigami.Units.largeSpacing
            columnSpacing: Kirigami.Units.largeSpacing

            Repeater {
                model: root.layouts.length
                delegate: Rectangle {
                    id: thumb
                    required property int index
                    readonly property var zones: root.layouts[index]
                    implicitWidth: 108
                    implicitHeight: 64
                    radius: 8
                    color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.05)
                    border.width: 1
                    border.color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.12)

                    Repeater {
                        model: thumb.zones.length
                        delegate: Rectangle {
                            required property int index
                            readonly property var zone: thumb.zones[index]
                            readonly property real pad: 4
                            readonly property real gp: 2
                            x: pad + zone.x * (thumb.width - 2 * pad) + gp
                            y: pad + zone.y * (thumb.height - 2 * pad) + gp
                            width: zone.w * (thumb.width - 2 * pad) - 2 * gp
                            height: zone.h * (thumb.height - 2 * pad) - 2 * gp
                            radius: 4
                            color: zoneMouse.containsMouse
                                   ? Kirigami.Theme.highlightColor
                                   : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.22)
                            Behavior on color { ColorAnimation { duration: 90 } }

                            MouseArea {
                                id: zoneMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.snap(parent.zone)
                            }
                        }
                    }
                }
            }
        }
    }

    ParallelAnimation {
        id: fadeIn
        NumberAnimation { target: popup; property: "opacity"; to: 1; duration: 170; easing.type: Easing.OutCubic }
        NumberAnimation { target: popupContent; property: "scale"; to: 1; duration: 220; easing.type: Easing.OutBack }
    }
    SequentialAnimation {
        id: fadeOut
        ParallelAnimation {
            NumberAnimation { target: popup; property: "opacity"; to: 0; duration: 120; easing.type: Easing.InCubic }
            NumberAnimation { target: popupContent; property: "scale"; to: 0.96; duration: 120; easing.type: Easing.InCubic }
        }
        ScriptAction { script: { popup.visible = false; root.closing = false; } }
    }

    // calibration outline (enable "showHotspot" in the script settings)
    PlasmaCore.Dialog {
        id: debugBox
        type: PlasmaCore.Dialog.OnScreenDisplay
        location: PlasmaCore.Types.Floating
        backgroundHints: PlasmaCore.Types.NoBackground
        flags: Qt.BypassWindowManagerHint | Qt.FramelessWindowHint
        outputOnly: true
        visible: false
        mainItem: Rectangle {
            id: debugFrame
            color: "transparent"
            border.color: "red"
            border.width: 2
        }
    }
}

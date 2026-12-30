import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import "DashboardLayout.js" as LayoutSpec

// One per screen: a small notch at the top centre that grows into the dashboard on hover.
// Playing music: the notch shows the cover and beats, and opens on the Media tab.
// Otherwise: it shows the time, and opens on the Dashboard tab (the time grows into the big clock).
PanelWindow {
    id: win
    required property var modelData
    screen: modelData
    property bool tracksFullscreen: false
    property bool fullscreen: false
    readonly property bool shown: osdShown || (!fullscreen && (open || notch.mode !== "hidden"))
    readonly property bool edgeActive: !fullscreen && !shown && Stats.openOnHover
    property real notchVisibility: shown ? 1 : 0
    Behavior on notchVisibility {
        NumberAnimation { duration: Theme.duration(240); easing.type: Easing.InOutCubic }
    }
    onFullscreenChanged: if (fullscreen) open = false

    property bool open: false
    property bool pinned: false
    readonly property bool pointerInside: panelHover.hovered || bridgeHover.hovered
    onPointerInsideChanged: if (pointerInside) pinned = false
    onPinnedChanged: if (!pinned) shortcutTimeout.stop()
    property int tab: 0
    property bool contentShown: false  // panel content fades in a moment after the shape starts growing
    property bool settled: false       // fully open: size follows tab changes without the morph animation

    readonly property int contentWidth: LayoutSpec.width
    readonly property int panelPad: 16
    readonly property int shadowPad: 30
    readonly property int topGap: 8
    readonly property int tabBarHeight: 40
    readonly property int maxPageHeight: Math.max(458, dash.implicitHeight)

    readonly property real layoutWidth: contentWidth + 2 * panelPad
    readonly property real layoutHeight: tabBarHeight + Theme.gap + maxPageHeight + 2 * panelPad
    readonly property real fitScale: screen ? Math.max(0.1, Math.min(Stats.dashboardScale,
        (screen.width - 2 * shadowPad) / layoutWidth,
        (screen.height - topGap - shadowPad) / layoutHeight)) : 1
    readonly property real fullW: layoutWidth * fitScale
    readonly property real fullH: (column.height + 2 * panelPad) * fitScale
    // a pop-up (volume, Bluetooth, Wi-Fi...) widens the closed notch for a moment
    readonly property bool osdShown: Osd.active && !open
    readonly property int notchH: osdShown ? 42 : 32
    readonly property int notchTop: 0          // attached to the top edge of the screen
    readonly property int notchRadius: osdShown ? 20 : 14   // its rounded bottom corners
    readonly property int earSize: 10          // the curves where it meets the screen edge
    readonly property real notchW: osdShown ? 340 : notch.media ? 164 : notch.alarm ? 132
        : notch.mode === "clock" ? Math.max(112, notch.clockWidth + 32) : 112
    readonly property var availableTabs: LayoutSpec.tabs.filter(entry =>
        Stats.dashboardTabs[entry.key] !== false && (entry.key !== "timer" || FocusTimer.available))
    readonly property var enabledTabs: availableTabs.length ? availableTabs : [LayoutSpec.tabs[0]]
    readonly property int tabCount: enabledTabs.length
    readonly property string activeTab: (enabledTabs[tab] || enabledTabs[0]).key
    readonly property var tabIcons: ({ dashboard: Theme.iDashboard, media: Theme.iMusic,
                                      performance: Theme.iGauge, timer: Theme.iClock })
    onEnabledTabsChanged: if (tab >= tabCount) tab = 0
    readonly property int growMs: Theme.duration(360)
    readonly property int shrinkMs: Theme.duration(240)

    function openFromNotch() {
        if (fullscreen) return
        const requested = notch.alarm ? "timer" : notch.media ? "media" : notch.focusActive ? "timer" : "dashboard"
        tab = Math.max(0, enabledTabs.findIndex(entry => entry.key === requested))
        pinned = false
        if (!osdShown && Stats.showClock) fly()
        open = true
    }
    function selectTab(key) {
        const index = enabledTabs.findIndex(entry => entry.key === key)
        if (index < 0) return
        tab = index
        if (!open) toggle()
    }

    function toggle(fromShortcut = false) {
        if (fullscreen) return
        if (open) {
            open = false
            return
        }
        pinned = !pointerInside
        open = true
        if (fromShortcut && pinned) shortcutTimeout.restart()
    }

    onOpenChanged: {
        if (open) desktopSlide.stop()
        if (!open) clockFlight.stop()
        if (open) {
            reveal.restart()
            settle.restart()
        } else {
            shortcutTimeout.stop()
            reveal.stop(); settle.stop()
            contentShown = false
            settled = false
        }
    }
    Connections {
        target: Ui
        function onCloseRequested() { win.open = false }
    }
    Timer { id: reveal; interval: Theme.duration(110); onTriggered: win.contentShown = true }
    Timer { id: settle; interval: win.growMs; onTriggered: win.settled = true }

    anchors.top: true
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.keyboardFocus: open && pinned ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    WlrLayershell.layer: tracksFullscreen ? WlrLayer.Overlay : WlrLayer.Top
    WlrLayershell.namespace: "dock"

    // KWin leaves all-desktop surfaces in place. Move the closed island out
    // and bring it back from the opposite side on each desktop change.
    property real desktopOffset: 0
    function slideDesktop(direction) {
        if (Stats.fixedPosition || Theme.reduceMotion || fullscreen || open) return
        desktopSlide.stop()
        const distance = direction * (win.width + panel.width + 2 * earSize) / 2
        leaveDesktop.to = -distance
        enterDesktop.from = distance
        desktopSlide.restart()
    }
    SequentialAnimation {
        id: desktopSlide
        NumberAnimation {
            id: leaveDesktop
            target: win; property: "desktopOffset"
            duration: 150; easing.type: Easing.InQuad
        }
        NumberAnimation {
            id: enterDesktop
            target: win; property: "desktopOffset"; to: 0
            duration: 180; easing.type: Easing.OutCubic
        }
        onStopped: win.desktopOffset = 0
    }

    implicitWidth: fullW + 2 * shadowPad
    implicitHeight: topGap + layoutHeight * fitScale + shadowPad

    // The panel slides in with a Translate transform. An item-based Region
    // can keep its offscreen bounds until a later resize (e.g. media playback).
    // Publish the resting geometry only once the entrance finishes. Include
    // the bridge to the top edge while open, and pass all input through when hidden.
    mask: Region {
        x: Math.round(panel.x)
        y: 0
        width: Math.round(panel.width)
        height: win.edgeActive ? 3 : win.fullscreen || win.notchVisibility < 1 || !win.shown ? 0 : Math.ceil(panel.y + panel.height)
    }
    // blur only behind the open dashboard; the closed island stays see-through
    BackgroundEffect.blurRegion: win.open && Theme.panelOpacity < 1 ? openBlur : null
    Region { id: openBlur; item: panel; radius: Theme.radius * win.fitScale }

    TapHandler {
        enabled: !win.fullscreen && !win.open
        onTapped: win.openFromNotch()
    }

    Timer {
        id: openDelay
        interval: 140
        onTriggered: if (!desktopSlide.running && Stats.openOnHover && !win.fullscreen && !win.open && (panelHover.hovered || bridgeHover.hovered)) win.openFromNotch()
    }
    Timer {
        id: shortcutTimeout
        interval: 2500
        onTriggered: if (!win.pointerInside) win.open = false
    }
    Timer {
        id: closeDelay
        interval: 350
        running: win.open && !win.pinned && !win.pointerInside
        onTriggered: win.open = false
    }

    // The open panel sits a few pixels below the screen edge. A mouse resting on the very top
    // would fall into that gap, close the panel, re-hover the notch and flicker: the gap counts as the panel.
    Item {
        id: topBridge
        x: panel.x
        y: 0
        width: panel.width
        height: win.open ? Math.max(0, panel.y) + 1 : win.edgeActive ? 3 : 0
        HoverHandler {
            id: bridgeHover
            onHoveredChanged: {
                if (hovered && win.edgeActive) openDelay.restart()
            }
        }
    }

    // ---------------------------------------------------------------- the morphing shape
    Item {
        id: panel
        width: win.open ? win.fullW : win.notchW
        height: win.open ? win.fullH : win.notchH
        x: Math.round((win.width - width) / 2 + win.desktopOffset)
        y: win.open ? win.topGap : win.notchTop
        opacity: win.notchVisibility
        visible: opacity > 0
        transform: Translate { y: (win.notchVisibility - 1) * (panel.height + win.shadowPad) }
        clip: true

        Behavior on width {
            enabled: !win.settled
            NumberAnimation {
                duration: win.open ? win.growMs : win.osdShown ? Theme.duration(260) : win.shrinkMs
                easing.type: Easing.OutCubic
            }
        }
        Behavior on height {
            enabled: !win.settled
            NumberAnimation {
                duration: win.open ? win.growMs : win.osdShown ? Theme.duration(260) : win.shrinkMs
                easing.type: Easing.OutCubic
            }
        }
        Behavior on y { NumberAnimation { duration: win.open ? win.growMs : win.shrinkMs; easing.type: Easing.OutCubic } }

        HoverHandler {
            id: panelHover
            onHoveredChanged: {
                if (hovered && !win.open) openDelay.restart()
                else openDelay.stop()
            }
        }

        Rectangle {
            id: bg
            anchors.fill: parent
            // closed: square top corners on the screen edge, rounded bottom; open: rounded all round
            topLeftRadius: win.open ? Theme.radius : 0
            topRightRadius: win.open ? Theme.radius : 0
            bottomLeftRadius: win.open ? Theme.radius : win.notchRadius
            bottomRightRadius: win.open ? Theme.radius : win.notchRadius
            color: win.open ? Theme.bg : Theme.island
            border.width: win.open ? 1 : 0
            border.color: Theme.border
            Behavior on topLeftRadius { NumberAnimation { duration: win.open ? Theme.anim : win.shrinkMs; easing.type: Easing.OutCubic } }
            Behavior on topRightRadius { NumberAnimation { duration: win.open ? Theme.anim : win.shrinkMs; easing.type: Easing.OutCubic } }
            Behavior on bottomLeftRadius { NumberAnimation { duration: win.open ? Theme.anim : win.shrinkMs; easing.type: Easing.OutCubic } }
            Behavior on bottomRightRadius { NumberAnimation { duration: win.open ? Theme.anim : win.shrinkMs; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: Theme.duration(300) } }
            layer.enabled: true
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: win.open ? Theme.shadow : "transparent"
                shadowBlur: Theme.shadowBlur
                shadowVerticalOffset: Theme.shadowDrop
                autoPaddingEnabled: true
            }
        }

        // ---- closed: the notch
        NotchContent {
            id: notch
            moving: clockFlight.running
            anchors.fill: parent
            opacity: win.open || win.osdShown || notch.mode === "hidden" ? 0 : 1
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: Theme.duration(win.open || win.osdShown ? 120 : 260) } }
        }

        // ---- closed, for a moment: volume / Bluetooth / Wi-Fi pop-up
        OsdContent {
            anchors.fill: parent
            opacity: win.osdShown ? 1 : 0
            visible: opacity > 0
            Behavior on opacity {
                SequentialAnimation {
                    PauseAnimation { duration: Theme.duration(win.osdShown ? 120 : 0) }
                    NumberAnimation { duration: Theme.duration(win.osdShown ? 220 : 120) }
                }
            }
        }

        // ---- open: the dashboard, fixed in place on screen while the shape grows around it
        Item {
            id: stage
            x: (win.width - win.fullW) / 2 - panel.x
            y: win.topGap - panel.y
            width: win.layoutWidth
            height: column.height + 2 * win.panelPad
            scale: win.fitScale
            transformOrigin: Item.TopLeft
            focus: win.open && win.pinned
            Keys.priority: Keys.AfterItem
            Keys.onEscapePressed: win.open = false
            Keys.onLeftPressed: win.tab = (win.tab + win.tabCount - 1) % win.tabCount
            Keys.onRightPressed: win.tab = (win.tab + 1) % win.tabCount
            opacity: win.contentShown ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: Theme.duration(win.contentShown ? 180 : 100) } }

            // the playing album's colours, very soft, across the whole panel
            Image {
                id: panelArt
                anchors.fill: parent
                source: Media.art
                fillMode: Image.PreserveAspectCrop
                visible: false
                sourceSize: Qt.size(120, 120)
            }
            MultiEffect {
                anchors.fill: parent
                source: panelArt
                visible: panelArt.status === Image.Ready && Media.hasPlayer
                opacity: Media.playing ? 0.16 : 0.08
                Behavior on opacity { NumberAnimation { duration: Theme.duration(600) } }
                blurEnabled: true
                blur: 1
                blurMax: 64
                saturation: 0.3
                maskEnabled: true
                maskSource: panelMask
            }
            Item {
                id: panelMask
                anchors.fill: parent
                layer.enabled: true
                visible: false
                Rectangle { anchors.fill: parent; radius: Theme.radius }
            }

            Column {
                id: column
                x: win.panelPad
                y: win.panelPad
                width: win.contentWidth
                spacing: Theme.gap

                // ---- tabs
                Rectangle {
                    id: tabBar
                    width: parent.width
                    height: win.tabBarHeight
                    radius: Theme.radiusSmall
                    color: Theme.card
                    border.width: 1
                    border.color: Theme.border
                    readonly property real tabWidth: (width - 8) / tabs.count

                    Rectangle {
                        x: 4 + win.tab * tabBar.tabWidth
                        y: 4
                        width: tabBar.tabWidth
                        height: parent.height - 8
                        radius: Theme.radiusSmall - 4
                        color: Theme.accentSoft
                        border.width: 1
                        border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45)
                        Behavior on x { NumberAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }
                    }
                    Row {
                        x: 4
                        height: parent.height
                        Repeater {
                            id: tabs
                            model: win.enabledTabs
                            Item {
                                required property var modelData
                                required property int index
                                width: tabBar.tabWidth
                                height: tabBar.height
                                readonly property bool current: win.tab === index
                                Row {
                                    anchors.centerIn: parent
                                    spacing: 8
                                    Icon { text: win.tabIcons[modelData.key]; size: 16; color: current ? Theme.accentInk : Theme.subtext; height: 20 }
                                    Txt {
                                        text: modelData.label
                                        height: 20
                                        color: current ? Theme.text : Theme.subtext
                                        font.weight: current ? Font.DemiBold : Font.Normal
                                    }
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: win.tab = index
                                }
                            }
                        }
                    }
                    WheelHandler {
                        onWheel: e => win.tab = Math.max(0, Math.min(win.tabCount - 1, win.tab + (e.angleDelta.y < 0 ? 1 : -1)))
                    }
                }

                // ---- pages
                Item {
                    id: pages
                    width: parent.width
                    height: ({dashboard: dash, media: media, performance: perf, timer: focusPage})[win.activeTab].implicitHeight
                    clip: true
                    Behavior on height { enabled: win.settled; NumberAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }

                    DashboardTab { id: dash; moving: clockFlight.running; width: parent.width; opacity: win.activeTab === "dashboard" ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.animFast } } }
                    MediaTab { id: media; width: parent.width; opacity: win.activeTab === "media" ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.animFast } } }
                    PerformanceTab { id: perf; opacity: win.activeTab === "performance" ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Theme.animFast } } }
                    FocusTab {
                        id: focusPage
                        onKeyboardRequested: win.pinned = true
                        width: parent.width
                        opacity: win.activeTab === "timer" && FocusTimer.available ? 1 : 0
                        visible: opacity > 0
                        Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
                    }
                }
            }
        }
    }


    // ---------------------------------------------------------------- notch "ears"
    // Small inward curves joining the notch to the screen edge (like a laptop notch).
    NotchEar { x: panel.x - size; size: win.earSize; hidden: win.open; reveal: win.notchVisibility }
    NotchEar { x: panel.x + panel.width; size: win.earSize; hidden: win.open; reveal: win.notchVisibility; mirrored: true }

    // ---------------------------------------------------------------- shared-element flights
    // Both pieces share a baseline and a single animation timeline.
    property real travel: 0
    property real secondsFade: 0
    function fly() {
        if (Theme.reduceMotion || notch.mode !== "clock" || activeTab !== "dashboard") return
        secondsFade = 0
        travel = 0
        digits.place()
        marker.place()
        clockFlight.restart()
    }
    component ClockPiece: Txt {
        required property Item origin
        required property Item destination
        property point start
        property point finish
        property real startScale
        property real endScale
        function place() {
            start = origin.mapToItem(win.contentItem, 0, origin.baselineOffset)
            finish = destination.mapToItem(win.contentItem, destination.leftPadding, destination.baselineOffset)
            startScale = origin.font.pixelSize / destination.font.pixelSize
            endScale = win.fitScale * dash.clockScale
        }
        visible: clockFlight.running
        z: 10
        text: destination.text
        font: destination.font
        transformOrigin: Item.TopLeft
        scale: startScale + (endScale - startScale) * win.travel
        x: start.x + (finish.x - start.x) * win.travel
        y: start.y + (finish.y - start.y) * win.travel - baselineOffset * scale
    }
    ClockPiece { id: digits; origin: notch.timeItem; destination: dash.clockText }
    ClockPiece {
        id: marker
        opacity: Stats.twelveHour ? 1 : 0
        origin: notch.periodItem
        destination: dash.periodText
        color: Qt.tint(origin.color, Qt.alpha(destination.color, win.travel))
    }
    Txt {
        visible: clockFlight.running
        z: 10
        text: dash.secondsText.text
        font: dash.secondsText.font
        color: dash.secondsText.color
        opacity: Stats.showSeconds ? win.secondsFade : 0
        transformOrigin: Item.TopLeft
        scale: marker.scale
        x: digits.x + digits.width * digits.scale
        y: marker.y + (marker.baselineOffset - baselineOffset) * scale
    }
    onActiveTabChanged: if (activeTab !== "dashboard") clockFlight.stop()
    Connections {
        target: Theme
        function onReduceMotionChanged() { if (Theme.reduceMotion) clockFlight.stop() }
    }
    ParallelAnimation {
        id: clockFlight
        NumberAnimation {
            target: win; property: "travel"; from: 0; to: 1
            duration: win.growMs
            easing.type: Easing.OutCubic
        }
        SequentialAnimation {
            PauseAnimation { duration: Math.round(win.growMs * 0.48) }
            NumberAnimation {
                target: win; property: "secondsFade"; from: 0; to: 1
                duration: Math.round(win.growMs * 0.52)
                easing.type: Easing.InOutSine
            }
        }
    }
}

// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: techonerd
// main.qml: Sunbeam Live. The Sunbeam room with steam over the coffee and Casper asleep: he
// breathes and now and then moves the tip of his tail. By day clouds pass the window and dust
// drifts in the sun; by night the stars twinkle, with a rare shooting star.
// It moves only while no window is open on this screen; otherwise the last picture stays and
// nothing is redrawn. One Timer drives everything from clockMs, so tests can set any moment.
// Parts are made by ../../../tools/live_parts.py; positions are pixels of the 3840 x 2160 picture.

pragma ComponentBehavior: Bound

import QtQuick
import org.kde.plasma.plasmoid
import org.kde.kirigami as Kirigami
import "stars.js" as Stars

WallpaperItem {
    id: root

    // For tests and previews
    property real clockMs: 0
    property bool still: Kirigami.Units.longDuration === 0
    property int seed: 2005

    readonly property bool covered: watch.item !== null && watch.item.covered
    // Logging in is busy enough: for the first seconds it is a still picture, loaded off the main
    // thread, so it never competes with the rest of the desktop starting
    property bool settled: false
    readonly property bool moving: visible && settled && !still && !covered

    // Day or night follows the colour scheme; it changes once the new picture is ready
    readonly property bool wantNight: Application.styleHints.colorScheme === Qt.ColorScheme.Dark
    property bool night: wantNight
    readonly property string folder: "../images/" + (night ? "night/" : "day/")

    // Motion, worked out from clockMs in updateMotion()
    property real breath: 0             // 0 breathed out, 1 breathed in
    property real tailAngle: 0          // degrees, up is positive
    property bool tailBusy: false
    property real streak: -1            // shooting star: 0 to 1 on its way, -1 not there
    property int streakIndex: 0

    // 12 updates a second, 30 for the short moments that need it
    readonly property int tickInterval: tailBusy || streak >= 0 ? 33 : 83

    // Fills the screen; when it is narrower than the picture, more of the plain right wall is cut
    readonly property real k: Math.max(width / 3840, height / 2160)
    readonly property real dpr: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1

    property real _lastWallMs: 0
    property var _breathStarts: [0]
    property var _tailStarts: []
    property var _streakStarts: []

    Accessible.ignored: true

    onClockMsChanged: updateMotion()
    onStillChanged: updateMotion()
    Component.onCompleted: {
        loading = !shown            // the splash screen stays until the wallpaper is complete
        if ("retainWhileLoading" in room)
            room.retainWhileLoading = true      // Qt 6.8: no blank moment when the screen size changes
        updateMotion()
    }

    // The room is the largest picture and arrives last, so nothing shows until every part is there
    property bool shown: false
    readonly property bool complete: ![room, frame, breathing, tailTip, steam].some(part => part.status === Image.Loading || part.status === Image.Null)
    onCompleteChanged: if (complete) show()
    function show() {
        shown = true
        loading = false
    }
    Timer {
        interval: 8000              // never hold up a login, whatever happens
        running: !root.shown
        onTriggered: root.show()
    }

    Loader {
        id: watch
        Component.onCompleted: setSource("DesktopWatch.qml", {
            screenGeometry: Qt.binding(() => Qt.rect(root.Screen.virtualX, root.Screen.virtualY, root.Screen.width, root.Screen.height))
        })
    }

    Timer {
        interval: 15000
        running: !root.settled
        onTriggered: root.settled = true
    }

    Timer {
        interval: root.tickInterval
        running: root.moving
        repeat: true
        onRunningChanged: root._lastWallMs = running ? Date.now() : 0
        onTriggered: {
            // Wall-clock time, so a late tick never slows anything down; a suspend does not jump
            const now = Date.now()
            root.clockMs += root._lastWallMs > 0 ? Math.min(1000, Math.max(0, now - root._lastWallMs)) : interval
            root._lastWallMs = now
        }
    }

    // Deterministic random numbers per seed, index and stream
    function rand(i, stream) {
        let h = ((seed * 1000003) ^ (i * 374761393) ^ (stream * 668265263)) >>> 0
        h = Math.imul(h ^ (h >>> 13), 1274126177) >>> 0
        h = Math.imul(h ^ (h >>> 16), 2246822519) >>> 0
        return ((h ^ (h >>> 13)) >>> 0) / 4294967296
    }
    function breathLength(i) { return 3700 + rand(i, 1) * 700 }
    function tailGap(i) { return 7000 + rand(i, 2) * 9000 }          // 7 to 16 s between moves
    function streakGap(i) { return 25000 + rand(i, 3) * 35000 }      // 25 to 60 s

    // Index of the event running at t, or -1; only the last few starts are kept
    function eventAt(starts, gap, t) {
        if (starts.length === 0)
            starts.push({ i: 0, at: gap(0) })
        let last = starts[starts.length - 1]
        while (last.at <= t) {
            last = { i: last.i + 1, at: last.at + gap(last.i + 1) }
            starts.push(last)
            if (starts.length > 3)
                starts.shift()
        }
        for (let n = starts.length - 1; n >= 0; --n) {
            if (starts[n].at <= t)
                return starts[n]
        }
        return null
    }

    // A place in one of the 6 x 3 cells of the sunbeam, clear of Casper and his cushion
    // and of the shaded front of the bench
    function dustSpot(cell, key) {
        let x = 0, y = 0, benchEdge = 0
        for (let n = 0; n < 10; ++n) {
            const down = (Math.floor(cell / 6) + rand(key, 20 + n)) / 3
            const over = (cell % 6 + rand(key, 30 + n)) / 6
            x = 2080 + 820 * over - down * (1130 - 480 * over)
            y = 1000 + 620 * over + down * (900 - 400 * over)
            benchEdge = 1317 + 0.478 * (x - 2027)
            const onBench = x > 2010 && y > benchEdge - 95 && y < benchEdge + 215
            if (!onBench && Math.hypot((x - 2510) / 350, (y - 1330) / 270) > 1)
                return Qt.point(x, y)
        }
        return Qt.point(x, benchEdge + 225 + 150 * rand(key, 40))
    }

    // Eased up over riseMs, back over fallMs, 0 outside
    function swell(u, riseMs, fallMs) {
        if (u <= 0 || u >= riseMs + fallMs)
            return 0
        return u < riseMs ? 0.5 * (1 - Math.cos(Math.PI * u / riseMs))
                          : 0.5 * (1 + Math.cos(Math.PI * (u - riseMs) / fallMs))
    }

    // A sleeping cat's tail: a lift that settles, a double twitch, or a slow curl
    function tailMove(i, u) {
        const kind = rand(i, 4)
        const size = 0.75 + 0.25 * rand(i, 5)
        if (kind < 0.45)
            return { busy: u < 2300, angle: size * (20 * swell(u, 600, 950) - 5 * swell(u - 1350, 350, 600)) }
        if (kind < 0.75)
            return { busy: u < 1900, angle: size * (13 * swell(u, 260, 420) + 18 * swell(u - 720, 320, 860)) }
        return { busy: u < 5200, angle: size * 17 * swell(u, 2300, 2900) }
    }

    function updateMotion() {
        const t = Math.max(0, clockMs)

        while (_breathStarts.length < 2 || _breathStarts[1] <= t) {
            if (_breathStarts.length < 2)
                _breathStarts.push(_breathStarts[0] + breathLength(Math.round(_breathStarts[0])))
            else
                _breathStarts.shift()
        }
        breath = still ? 0 : swell(t - _breathStarts[0], 1500, 1900)

        const tail = still ? null : eventAt(_tailStarts, tailGap, t)
        const move = tail ? tailMove(tail.i, t - tail.at) : { busy: false, angle: 0 }
        tailAngle = move.busy ? move.angle : 0
        tailBusy = move.busy

        const star = still || !night ? null : eventAt(_streakStarts, streakGap, t)
        const u = star ? (t - star.at) / 800 : 2
        streak = u < 1 ? u : -1
        streakIndex = star ? star.i : 0
    }

    // The other picture, loaded ahead of a light/dark switch so there is no blank moment
    Image {
        visible: false
        asynchronous: true
        source: "../images/" + (root.wantNight ? "night/" : "day/") + "room.jpg"
        sourceSize: room.sourceSize
        onStatusChanged: if (status === Image.Ready) root.night = root.wantNight
    }

    Item {
        id: scene
        visible: root.shown
        width: 3840 * root.k
        height: 2160 * root.k
        x: Math.round((root.width - width) * 0.25)
        y: Math.round((root.height - height) / 2)

        Image {
            id: room
            anchors.fill: parent
            source: root.folder + "room.jpg"
            // Never decoded larger than the screen shows it
            sourceSize.width: Math.min(3840, Math.ceil(scene.width * root.dpr))
            asynchronous: true
        }

        // Behind the glass
        Item {
            x: 2320 * root.k
            y: 280 * root.k
            width: 720 * root.k
            height: 890 * root.k
            clip: true
            visible: frame.status === Image.Ready

            // Clouds cross in three to five minutes and come back on the left
            Repeater {
                model: root.night ? [] : [
                    { image: "cloud-a", w: 420, h: 260, y: 435, speed: 4.2, start: 330 },
                    { image: "cloud-b", w: 300, h: 190, y: 660, speed: 3.1, start: 800 },
                    { image: "cloud-b", w: 225, h: 142, y: 205, speed: 2.4, start: 560 }
                ]

                Image {
                    required property var modelData
                    readonly property real across: (modelData.start + modelData.speed * root.clockMs / 1000) % (720 + modelData.w + 80)
                    width: modelData.w * root.k
                    height: modelData.h * root.k
                    x: (across - modelData.w) * root.k
                    // They slide along the window's perspective, like the painted ones
                    y: (modelData.y + 0.19 * (across - modelData.w)) * root.k
                    source: "../images/" + modelData.image + ".png"
                    asynchronous: !root.settled
                }
            }

            Repeater {
                model: root.night ? Stars.list : []

                Rectangle {
                    required property int index
                    required property var modelData
                    readonly property real pace: 2 * Math.PI / (2600 + root.rand(index, 6) * 4200)
                    readonly property real dim: 0.45 + 0.35 * root.rand(index, 7)
                    readonly property real wave: 0.5 + 0.5 * Math.sin(root.clockMs * pace + root.rand(index, 8) * 2 * Math.PI)
                    width: Math.max(1.2, modelData[2] * 1.15 * root.k)
                    height: width
                    radius: width / 2
                    x: (modelData[0] - 2320) * root.k - width / 2
                    y: (modelData[1] - 280) * root.k - height / 2
                    color: "#e1e4f0"
                    opacity: root.still ? 0.9 : 1 - dim * wave * wave
                }
            }

            Rectangle {
                visible: root.streak >= 0
                // Just under the slanted top of the window, and above the moon
                readonly property real fromX: 40 + 290 * root.rand(root.streakIndex, 9)
                readonly property real fromY: 62 + 0.46 * fromX + 45 * root.rand(root.streakIndex, 10)
                readonly property real gone: 330 * Math.max(0, root.streak)
                width: 120 * root.k
                height: Math.max(1.2, 4 * root.k)
                radius: height / 2
                rotation: 26
                x: (fromX + gone * 0.899) * root.k - width / 2
                y: (fromY + gone * 0.438) * root.k - height / 2
                opacity: Math.sin(Math.PI * Math.max(0, root.streak))
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: "#00e1e4f0" }
                    GradientStop { position: 1; color: "#e1e4f0" }
                }
            }
        }

        // Window frame and wall, in front of the sky
        Image {
            id: frame
            x: 2320 * root.k
            y: 280 * root.k
            width: 720 * root.k
            height: 890 * root.k
            source: root.folder + "window.png"
            asynchronous: !root.settled
        }

        Frames {
            id: breathing
            x: 2330 * root.k
            y: 1120 * root.k
            width: 480 * root.k
            height: 272 * root.k
            source: root.folder + "breath.png"
            asynchronous: !root.settled
            frame: Math.round(root.breath * 15)
        }

        Frames {
            id: tailTip
            x: 2476 * root.k
            y: 1316 * root.k
            width: 200 * root.k
            height: 120 * root.k
            rows: 8
            source: root.folder + "tail.png"
            asynchronous: !root.settled
            frame: Math.max(0, Math.min(31, 8 + Math.round(root.tailAngle)))
        }

        // Steam: a 5.4 second loop
        Frames {
            id: steam
            x: 884 * root.k
            y: 1010 * root.k
            width: 160 * root.k
            height: 240 * root.k
            columns: 8
            rows: 8
            source: "../images/steam.png"
            asynchronous: !root.settled
            opacity: root.night ? 0.6 : 0.85
            frame: Math.floor(root.clockMs / 84) % 64
        }

        // Dust in the sunlight, from the window down to the rug. Each grain has its own cell of the
        // beam for one life, so they stay evenly spread, and none appear in front of Casper
        Repeater {
            model: root.night || root.still ? 0 : 18

            Rectangle {
                id: mote
                required property int index
                readonly property real life: root.clockMs / (9000 + 7000 * root.rand(index, 11)) + root.rand(index, 12)
                readonly property int turn: Math.floor(life)
                readonly property real part: life - turn
                readonly property point spot: root.dustSpot((index + turn * 7) % 18, turn * 31 + index)
                width: (3 + 3 * root.rand(index, 14)) * root.k
                height: width
                radius: width / 2
                x: (spot.x - 60 * part + 14 * Math.sin(part * 9 + index)) * root.k
                y: (spot.y + 50 * part) * root.k
                color: "#fff6e0"
                opacity: 0.45 * Math.pow(Math.sin(Math.PI * part), 2)
            }
        }
    }
}

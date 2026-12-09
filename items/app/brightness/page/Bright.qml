pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// Screens' brightness (through Plasma's PowerDevil) and KWin's night light, read while the page is open.
Singleton {
    id: br
    property bool active: false
    property var screens: []          // [{ name, label, value 0..1, max, internal }]
    property bool nightAvailable: false
    property bool nightOn: false      // the setting (kwinrc)
    property bool nightRunning: false // warming the screen right now
    property bool daylight: true
    property int nightTemp: 4500
    property int currentTemp: 6500
    property string nightMode: "Automatic"

    readonly property string script: Qt.resolvedUrl("brightness.sh").toString().replace("file://", "")

    Process {
        id: reader
        command: ["sh", br.script]
        stdout: StdioCollector {
            onStreamFinished: {
                const list = []
                for (const line of text.split("\n")) {
                    if (line.startsWith("SCREEN ")) {
                        const f = line.slice(7).split("|")
                        const max = Number(f[3]) || 0
                        if (max > 0) list.push({ name: f[0], label: f[1] || f[0], value: Number(f[2]) / max, max: max, internal: f[4] === "true" })
                    } else if (line.startsWith("NIGHT ")) {
                        const kv = line.slice(6), i = kv.indexOf("=")
                        const k = kv.slice(0, i), v = kv.slice(i + 1).trim()
                        if (k === "available") br.nightAvailable = v === "true"
                        else if (k === "running") br.nightRunning = v === "true"
                        else if (k === "daylight") br.daylight = v === "true"
                        else if (k === "current") br.currentTemp = Number(v) || 6500
                        else if (k === "active" && !nightHold.running) br.nightOn = v === "true"
                        else if (k === "temp" && !tempHold.running) br.nightTemp = Number(v) || 4500
                        else if (k === "mode" && !nightHold.running) br.nightMode = v
                    }
                }
                // the laptop's own screen first
                list.sort((a, b) => (b.internal ? 1 : 0) - (a.internal ? 1 : 0))
                // keep what the user is dragging
                if (setter.running || pending.length > 0) {
                    for (const s of list) { const old = br.screens.find(o => o.name === s.name); if (old) s.value = old.value }
                }
                br.screens = list
            }
        }
    }
    Timer {
        interval: 1500
        repeat: true
        running: br.active
        triggeredOnStart: true
        onTriggered: if (!reader.running) reader.running = true
    }

    // setting brightness: one call at a time, the newest value wins
    property var pending: []
    Process {
        id: setter
        onExited: br.next()
    }
    function next() {
        if (setter.running || pending.length === 0) return
        const job = pending.shift()
        setter.command = ["sh", script].concat(job)
        setter.running = true
    }
    function run(args) { pending = pending.filter(j => j[0] !== args[0] || j[1] !== args[1] || args[0] === "night" && j[2] !== args[2]).concat([args]); next() }

    function setScreen(name, value) {
        const s = screens.find(x => x.name === name)
        if (!s) return
        screens = screens.map(x => x.name === name ? Object.assign({}, x, { value: value }) : x)
        run(["set", name, String(Math.max(1, Math.round(value * s.max)))])
    }
    function setAll(value) { for (const s of screens) setScreen(s.name, value) }

    Timer { id: nightHold; interval: 2500 }
    Timer { id: tempHold; interval: 2500 }
    function setNight(on) { nightOn = on; nightHold.restart(); run(["night", on ? "on" : "off"]) }
    function setNightMode(mode) { nightMode = mode; nightHold.restart(); run(["night", "mode", mode]) }
    function setNightTemp(k) { nightTemp = k; tempHold.restart(); run(["night", "temp", String(k)]) }
}

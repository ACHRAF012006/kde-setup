pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: clock

    readonly property var presets: [
        { name: "Focus", seconds: 25 * 60 },
        { name: "Deep focus", seconds: 50 * 60 },
        { name: "Break", seconds: 5 * 60 }
    ]
    property int selected: 0
    property real deadline: 0
    property int pausedSeconds: 0
    property real now: Date.now()
    property bool finished: false
    property bool ready: false
    property bool available: false
    readonly property bool running: deadline > 0
    readonly property bool paused: pausedSeconds > 0
    readonly property int totalSeconds: presets[selected].seconds
    readonly property int seconds: running ? Math.max(0, Math.ceil((deadline - now) / 1000))
        : paused ? pausedSeconds : finished ? 0 : totalSeconds
    readonly property string display: String(Math.floor(seconds / 60)).padStart(2, "0")
        + ":" + String(seconds % 60).padStart(2, "0")
    readonly property string configHome: Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config"

    readonly property string stateFile: configHome + "/kde-setup/focus-timer.json"

    FileView {
        id: saved
        path: clock.stateFile
        atomicWrites: true
        blockWrites: true
        printErrors: false
    }
    Process {
        running: true
        command: ["test", "-f", clock.configHome + "/kde-setup/focus-timer.enabled"]
        onExited: code => clock.available = code === 0
    }

    Process {
        running: clock.available && !clock.ready
        command: ["cat", clock.stateFile]
        stdout: StdioCollector { onStreamFinished: clock.restore(text) }
    }

    function save() {
        saved.setText(JSON.stringify({ selected, deadline, pausedSeconds, finished }) + "\n")
    }

    function restore(contents) {
        try {
            const state = JSON.parse(contents)
            if (Number.isInteger(state.selected) && state.selected >= 0 && state.selected < presets.length)
                selected = state.selected
            if (Number.isFinite(state.deadline) && state.deadline > 0)
                deadline = state.deadline
            if (!running && Number.isInteger(state.pausedSeconds)
                    && state.pausedSeconds > 0 && state.pausedSeconds <= totalSeconds)
                pausedSeconds = state.pausedSeconds
            finished = !running && !paused && state.finished === true
        } catch (error) {
            // A new profile or a damaged preferences file starts with the default preset.
        }
        ready = true
        tick()
    }

    function tick() {
        now = Date.now()
        if (running && seconds === 0) {
            deadline = 0
            finished = true
            save()
            Quickshell.execDetached(["notify-send", "--app-name=Focus Timer", "--icon=chronometer",
                                      presets[selected].name + " complete",
                                      selected === 2 ? "Ready for another session?" : "Take a moment to reset."])
        }
    }

    function choose(index) {
        if (!ready || running || paused || index < 0 || index >= presets.length) return
        selected = index
        finished = false
        save()
    }

    function start() {
        if (!ready || running) return
        now = Date.now()
        deadline = now + (paused ? pausedSeconds : totalSeconds) * 1000
        pausedSeconds = 0
        finished = false
        save()
    }

    function pause() {
        if (!running) return
        tick()
        if (!running) return
        pausedSeconds = seconds
        deadline = 0
        save()
    }

    function reset() {
        deadline = 0
        pausedSeconds = 0
        finished = false
        save()
    }

    Timer { interval: 250; repeat: true; running: clock.running; onTriggered: clock.tick() }
}

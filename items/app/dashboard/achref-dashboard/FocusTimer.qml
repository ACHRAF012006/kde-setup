pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: clock

    readonly property int maximumSeconds: 99 * 3600 + 59 * 60 + 59
    property int totalSeconds: 0
    property real deadline: 0
    property int cycle: 0
    property int pausedSeconds: 0
    property real now: Date.now()
    property bool finished: false
    property bool ringing: false
    property bool ready: false
    property bool available: false
    readonly property bool running: deadline > 0
    readonly property bool paused: pausedSeconds > 0
    readonly property int seconds: running ? Math.max(0, Math.ceil((deadline - now) / 1000))
        : paused ? pausedSeconds : finished ? 0 : totalSeconds
    readonly property string display: format(seconds)
    function format(value) {
        const hours = Math.floor(value / 3600)
        const minutes = String(Math.floor(value / 60) % 60).padStart(2, "0")
        const remainder = String(value % 60).padStart(2, "0")
        return (hours > 0 ? String(hours).padStart(2, "0") + ":" : "") + minutes + ":" + remainder
    }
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
        id: availability
        running: true
        command: ["test", "-f", clock.configHome + "/kde-setup/focus-timer.enabled"]
        onExited: code => {
            clock.available = code === 0
            if (!clock.available) {
                clock.ready = false
                clock.deadline = 0
                clock.pausedSeconds = 0
                clock.totalSeconds = 0
                clock.finished = false
                stopAlarm()
            }
        }
    }

    Process {
        running: clock.available && !clock.ready
        command: ["cat", clock.stateFile]
        stdout: StdioCollector { onStreamFinished: clock.restore(text) }
    }

    Process {
        id: alarmSound
        command: ["pw-play", "--media-role", "Alarm", "--volume", "0.85",
                  "--properties", "application.name=NotchTimerAlarm",
                  Quickshell.shellPath("timer-chime.wav")]
        stderr: SplitParser { onRead: message => console.warn("Timer alarm: " + message) }
    }

    Timer {
        interval: 2400
        repeat: true
        triggeredOnStart: true
        running: clock.ringing
        onTriggered: if (!alarmSound.running) alarmSound.running = true
    }

    function stopAlarm() {
        ringing = false
        alarmSound.running = false
    }

    function refreshAvailability() { availability.running = true }

    function save() {
        saved.setText(JSON.stringify({ totalSeconds, deadline, pausedSeconds, finished }) + "\n")
    }

    function restore(contents) {
        try {
            const state = JSON.parse(contents)
            const previousDurations = [1500, 3000, 300]
            const duration = state.totalSeconds ?? previousDurations[state.selected]
            if (Number.isInteger(duration) && duration >= 0 && duration <= maximumSeconds)
                totalSeconds = duration
            if (totalSeconds > 0 && Number.isFinite(state.deadline) && state.deadline > 0)
                deadline = state.deadline
            if (!running && Number.isInteger(state.pausedSeconds)
                    && state.pausedSeconds > 0 && state.pausedSeconds <= totalSeconds)
                pausedSeconds = state.pausedSeconds
            finished = !running && !paused && state.finished === true
        } catch (error) {
            // A new profile or a damaged preferences file starts with an empty timer.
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
            ringing = true
            Quickshell.execDetached(["notify-send", "--app-name=Timer", "--icon=chronometer",
                                      "Time’s up", format(totalSeconds) + " countdown complete."])
        }
    }

    function setDuration(value) {
        if (!ready || running || paused || !Number.isInteger(value)
                || value < 0 || value > maximumSeconds || value === totalSeconds) return
        stopAlarm()
        totalSeconds = value
        finished = false
        save()
    }

    function start() {
        if (!ready || running || totalSeconds === 0) return
        now = Date.now()
        const resuming = paused
        deadline = now + (resuming ? pausedSeconds : totalSeconds) * 1000
        if (!resuming) cycle++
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
        stopAlarm()
        deadline = 0
        pausedSeconds = 0
        finished = false
        save()
    }

    Timer { interval: 250; repeat: true; running: clock.running; onTriggered: clock.tick() }
}

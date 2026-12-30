pragma Singleton
import QtQuick
import "DashboardLayout.js" as LayoutSpec
import Quickshell
import Quickshell.Io

// System readings: every 1.5 s while the dashboard is open, every 5 s otherwise.
Singleton {
    id: s

    property bool active: false

    // user
    property string userName: ""
    property string fullName: ""
    property string hostName: ""
    property string avatar: ""
    property real uptime: 0           // seconds

    // cpu / memory / disk
    property real cpu: 0              // 0..1
    property var cpuHistory: []
    property real memUsed: 0
    property real memTotal: 0
    property real swapUsed: 0
    property real swapTotal: 0
    property real diskUsed: 0
    property real diskTotal: 0
    property real temp: 0             // °C
    property var tempHistory: []

    // network, bytes per second
    property real netRx: 0
    property real netTx: 0
    property var rxHistory: []
    property var txHistory: []

    // battery
    property int battery: -1
    property string batteryStatus: ""

    // quick toggles
    property bool wifiOn: false
    property bool btOn: false
    property bool btAvailable: false
    property bool hotspotAvailable: false
    property bool hotspotOn: false

    // weather
    property int weatherCode: 0
    property string weatherFeels: ""
    property var forecast: []          // [{ day, code, max, min }]
    property string weatherIcon: ""
    property string weatherTemp: ""
    property string weatherText: ""
    property string weatherPlace: ""
    property string weatherHumidity: ""
    property string weatherWind: ""
    property var cardLayout: ({})
    property var dashboardTabs: ({})
    property real dashboardScale: 1

    property bool twelveHour: false
    property bool showDate: false
    property bool dashboardDate: true
    property bool showSeconds: true
    property bool showClock: true
    property bool showNotifications: true
    property bool showMedia: true
    property bool showTimer: true
    property bool mediaCard: true
    property bool fixedPosition: false
    property bool configLoaded: false
    property bool openOnHover: true
    property string weatherLocation: ""   // from config.json, empty = automatic

    readonly property real memFrac: memTotal > 0 ? memUsed / memTotal : 0
    readonly property real swapFrac: swapTotal > 0 ? swapUsed / swapTotal : 0
    readonly property real diskFrac: diskTotal > 0 ? diskUsed / diskTotal : 0

    property var _cpuPrev: null
    property var _netPrev: null
    readonly property int historyLength: 40

    function push(list, v) {
        const l = list.slice(-(historyLength - 1))
        l.push(v)
        return l
    }

    function bytes(b, perSecond) {
        const u = ["B", "KB", "MB", "GB", "TB"]
        let i = 0
        while (b >= 1024 && i < u.length - 1) { b /= 1024; i++ }
        return (b >= 100 || i === 0 ? Math.round(b) : b.toFixed(1)) + " " + u[i] + (perSecond ? "/s" : "")
    }

    function duration(sec) {
        const d = Math.floor(sec / 86400), h = Math.floor(sec % 86400 / 3600), m = Math.floor(sec % 3600 / 60)
        return d > 0 ? d + "d " + h + "h" : h > 0 ? h + "h " + m + "m" : m + "m"
    }

    // ---------------------------------------------------------------- user info (once)
    Process {
        running: true
        command: ["sh", "-c",
            "echo \"$USER\"; getent passwd \"$USER\" | cut -d: -f5 | cut -d, -f1; cat /etc/hostname 2>/dev/null || hostname; " +
            "for f in \"$HOME/.face.icon\" \"$HOME/.face\" \"/var/lib/AccountsService/icons/$USER\"; do " +
            "[ -r \"$f\" ] && { echo \"$f\"; break; }; done; true"]
        stdout: StdioCollector {
            onStreamFinished: {
                const l = text.split("\n")
                s.userName = l[0] || ""
                s.fullName = l[1] || l[0] || ""
                s.hostName = (l[2] || "").trim()
                s.avatar = l[3] ? "file://" + l[3] : ""
            }
        }
    }

    // ---------------------------------------------------------------- config.json
    Process {
        id: configProc
        running: true
        command: ["sh", "-c", "cat \"${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/achref-dashboard/config.json\" 2>/dev/null || echo '{}'"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const c = JSON.parse(text)
                    s.weatherLocation = c.weatherLocation || ""
                    s.twelveHour = c.twelveHour === true
                    s.showDate = c.showDate === true
                    s.dashboardDate = c.dashboardDate !== false
                    s.showSeconds = c.showSeconds !== false
                    s.showClock = c.showClock !== false
                    s.showNotifications = c.showNotifications !== false
                    s.showMedia = c.showMedia !== false
                    s.showTimer = c.showTimer !== false
                    s.mediaCard = c.mediaCard !== false
                    s.fixedPosition = c.fixedPosition === true
                    s.openOnHover = c.openOnHover !== false
                    if (c.cardLayout && LayoutSpec.valid(c.cardLayout)) s.cardLayout = c.cardLayout
                    s.dashboardTabs = c.dashboardTabs || {}
                    if (typeof c.dashboardScale === "number" && c.dashboardScale >= 0.75 && c.dashboardScale <= 1.15)
                        s.dashboardScale = c.dashboardScale
                } catch (e) {}
                s.configLoaded = true
                weatherProc.running = true
            }
        }
    }

    // ---------------------------------------------------------------- live stats
    readonly property string statsScript: [
        "head -1 /proc/stat",
        "grep -E '^(MemTotal|MemAvailable|SwapTotal|SwapFree):' /proc/meminfo",
        "echo UPTIME $(cut -d' ' -f1 /proc/uptime)",
        "echo DISK $(df -B1 --output=used,size / | tail -1)",
        "awk 'NR>2 && $1 ~ /^(wl|en|eth|ww)/ {rx+=$2; tx+=$10} END {print \"NET\", rx+0, tx+0}' /proc/net/dev",
        "t=''; for z in /sys/class/thermal/thermal_zone*; do [ \"$(cat $z/type 2>/dev/null)\" = x86_pkg_temp ] && t=$(cat $z/temp); done",
        "[ -z \"$t\" ] && for h in /sys/class/hwmon/hwmon*; do case $(cat $h/name) in coretemp|k10temp|zenpower) t=$(cat $h/temp1_input);; esac; done",
        "[ -z \"$t\" ] && t=$(cat /sys/class/thermal/thermal_zone0/temp 2>/dev/null)",
        "echo TEMP ${t:-0}",
        "for b in /sys/class/power_supply/BAT*; do [ -r $b/capacity ] && echo BAT $(cat $b/capacity) $(cat $b/status) && break; done",
        "echo WIFI $(nmcli radio wifi 2>/dev/null)",
        "command -v bluetoothctl >/dev/null && echo BT $(timeout 2 bluetoothctl show 2>/dev/null | awk '/Powered:/{print $2; exit}')",
        "command -v create_ap >/dev/null && echo HOTSPOT $(systemctl is-active create_ap.service)",
        "true"
    ].join("; ")

    Process {
        id: statsProc
        command: ["sh", "-c", s.statsScript]
        stdout: StdioCollector { onStreamFinished: s.parseStats(text) }
    }

    // fast while the dashboard is open, slow in the background so the graphs are ready
    Timer {
        interval: s.active ? 1500 : 5000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!statsProc.running) statsProc.running = true
    }

    function parseStats(out) {
        const now = Date.now() / 1000
        let mem = {}
        if (out.indexOf("HOTSPOT") < 0) hotspotAvailable = false
        if (out.indexOf("\nBT") < 0) btAvailable = false
        for (const line of out.split("\n")) {
            const p = line.trim().split(/\s+/)
            if (p[0] === "cpu") {
                const v = p.slice(1, 9).map(Number)
                const total = v.reduce((a, b) => a + b, 0), idle = v[3] + v[4]
                if (_cpuPrev) {
                    const dt = total - _cpuPrev.total, di = idle - _cpuPrev.idle
                    cpu = dt > 0 ? Math.max(0, Math.min(1, 1 - di / dt)) : 0
                    cpuHistory = push(cpuHistory, cpu)
                }
                _cpuPrev = { total: total, idle: idle }
            } else if (p[0].endsWith(":")) {
                mem[p[0].slice(0, -1)] = Number(p[1]) * 1024
            } else if (p[0] === "UPTIME") {
                uptime = Number(p[1])
            } else if (p[0] === "DISK") {
                diskUsed = Number(p[1]); diskTotal = Number(p[2])
            } else if (p[0] === "NET") {
                const rx = Number(p[1]), tx = Number(p[2])
                if (_netPrev && now > _netPrev.t) {
                    netRx = Math.max(0, (rx - _netPrev.rx) / (now - _netPrev.t))
                    netTx = Math.max(0, (tx - _netPrev.tx) / (now - _netPrev.t))
                    rxHistory = push(rxHistory, netRx)
                    txHistory = push(txHistory, netTx)
                }
                _netPrev = { rx: rx, tx: tx, t: now }
            } else if (p[0] === "TEMP") {
                temp = Number(p[1]) / 1000
                tempHistory = push(tempHistory, temp)
            } else if (p[0] === "WIFI") {
                wifiOn = p[1] === "enabled"
            } else if (p[0] === "BT") {
                btAvailable = p.length > 1 && p[1] !== ""
                btOn = p[1] === "yes"
            } else if (p[0] === "HOTSPOT") {
                hotspotAvailable = true
                hotspotOn = p[1] === "active" || p[1] === "activating"
            } else if (p[0] === "BAT") {
                battery = Number(p[1]); batteryStatus = p.slice(2).join(" ")
            }
        }
        if (mem.MemTotal) {
            memTotal = mem.MemTotal
            memUsed = mem.MemTotal - (mem.MemAvailable || 0)
            swapTotal = mem.SwapTotal || 0
            swapUsed = swapTotal - (mem.SwapFree || 0)
        }
    }

    // ---------------------------------------------------------------- actions
    Process { id: runner }
    Timer { id: soon; interval: 700; onTriggered: if (!statsProc.running) statsProc.running = true }
    function run(cmd) {
        runner.command = cmd
        runner.running = true
        soon.restart()
    }
    function toggleWifi() { wifiOn = !wifiOn; run(["nmcli", "radio", "wifi", wifiOn ? "on" : "off"]) }
    function toggleBluetooth() { btOn = !btOn; run(["bluetoothctl", "power", btOn ? "on" : "off"]) }
    function toggleHotspot() { hotspotOn = !hotspotOn; run(["systemctl", hotspotOn ? "start" : "stop", "create_ap.service"]) }
    function lock() { run(["loginctl", "lock-session"]) }
    function sleep() { run(["systemctl", "suspend"]) }
    function power() { run(["qdbus6", "org.kde.LogoutPrompt", "/LogoutPrompt", "org.kde.LogoutPrompt.promptAll"]) }

    // ---------------------------------------------------------------- weather (wttr.in, every 30 min)
    Process {
        id: weatherProc
        command: ["sh", "-c",
            "loc=\"$1\"; curl -sf --max-time 10 \"https://wttr.in/$loc?format=%l\"; echo; " +
            "curl -sf --max-time 12 \"https://wttr.in/$loc?format=j1\"", "sh", encodeURIComponent(s.weatherLocation)]
        stdout: StdioCollector {
            onStreamFinished: {
                const nl = text.indexOf("\n")
                if (nl < 0) return
                try {
                    const d = JSON.parse(text.slice(nl + 1))
                    const c = d.current_condition[0]
                    s.weatherCode = Number(c.weatherCode)
                    s.weatherTemp = c.temp_C + "°"
                    s.weatherFeels = c.FeelsLikeC + "°"
                    s.weatherText = c.weatherDesc[0].value.trim()
                    s.weatherHumidity = c.humidity + "%"
                    s.weatherWind = c.windspeedKmph + " km/h"
                    const place = text.slice(0, nl).split(",")[0].trim()
                    s.weatherPlace = place && place.indexOf("<") < 0 ? place : d.nearest_area[0].areaName[0].value
                    s.forecast = d.weather.slice(0, 3).map(w => ({
                        day: Qt.locale().dayName(new Date(w.date + "T12:00").getDay(), Locale.ShortFormat),
                        code: Number(w.hourly[4].weatherCode),
                        max: w.maxtempC + "°",
                        min: w.mintempC + "°"
                    }))
                } catch (e) {}
            }
        }
    }
    Timer {
        interval: 30 * 60 * 1000
        running: true
        repeat: true
        onTriggered: if (!weatherProc.running) weatherProc.running = true
    }
}

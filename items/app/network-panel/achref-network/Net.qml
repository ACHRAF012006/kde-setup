pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Network state from NetworkManager (nmcli), refreshed while the network panel is open.
Singleton {
    id: net

    property bool active: false
    property string connectivity: "unknown"      // full | limited | portal | none | unknown
    property bool wifiHardware: false
    property bool wifiOn: false
    property var devices: []          // [{ device, type, state, connection }]
    property var connections: []      // saved: [{ name, uuid, type, device, active }]
    property var wifi: []             // [{ ssid, signal, secure, inUse, known }]
    property var addresses: ({})      // device -> IPv4
    property string busy: ""          // ssid / connection being (dis)connected

    // the connection that carries the internet: wifi first, then anything wired
    readonly property var primary: {
        const up = devices.filter(d => d.state === "connected" && d.type !== "loopback" && d.type !== "bridge" && d.type !== "wifi-p2p")
        return up.find(d => d.type === "wifi") || up.find(d => d.type === "vlan") || up.find(d => d.type === "ethernet") || up[0] || null
    }
    readonly property string primaryAddress: primary ? (addresses[primary.device] || "") : ""
    readonly property bool online: connectivity === "full"

    // nmcli -t escapes ':' as '\:'
    function fields(line) {
        const out = []
        let cur = ""
        for (let i = 0; i < line.length; i++) {
            const c = line[i]
            if (c === "\\" && i + 1 < line.length) { cur += line[++i]; continue }
            if (c === ":") { out.push(cur); cur = ""; continue }
            cur += c
        }
        out.push(cur)
        return out
    }

    function typeName(t) {
        return t === "wifi" || t === "802-11-wireless" ? "Wi-Fi"
             : t === "ethernet" || t === "802-3-ethernet" ? "Wired"
             : t === "vlan" ? "VLAN"
             : t === "vpn" || t === "wireguard" ? "VPN"
             : t === "bridge" ? "Bridge" : t
    }
    function typeGlyph(t) {
        return t === "wifi" || t === "802-11-wireless" ? Theme.iWifi
             : t === "vpn" || t === "wireguard" ? Theme.iVpn
             : t === "vlan" ? Theme.iLan : Theme.iEthernet
    }

    Process {
        id: poll
        command: ["sh", "-c",
            "echo \"CONN $(nmcli networking connectivity 2>/dev/null)\"; " +
            "echo \"RADIO $(nmcli -t -f WIFI-HW,WIFI general 2>/dev/null)\"; " +
            "nmcli -t -f DEVICE,TYPE,STATE,CONNECTION device 2>/dev/null | sed 's/^/DEV /'; " +
            "nmcli -t -f NAME,UUID,TYPE,DEVICE,ACTIVE connection show 2>/dev/null | sed 's/^/SAVED /'; " +
            "nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY device wifi list --rescan no 2>/dev/null | sed 's/^/WIFI /'; " +
            "ip -4 -o addr show 2>/dev/null | awk '{split($4,a,\"/\"); print \"ADDR \" $2 \" \" a[1]}'"]
        stdout: StdioCollector {
            onStreamFinished: {
                const devs = [], saved = [], wl = [], addr = {}
                for (const line of text.split("\n")) {
                    const sp = line.indexOf(" ")
                    if (sp < 0) continue
                    const tag = line.slice(0, sp), rest = line.slice(sp + 1)
                    if (tag === "CONN") net.connectivity = rest.trim() || "unknown"
                    else if (tag === "RADIO") {
                        const f = net.fields(rest.trim())
                        net.wifiOn = f[1] === "enabled"
                    } else if (tag === "DEV") {
                        const f = net.fields(rest)
                        devs.push({ device: f[0], type: f[1], state: f[2], connection: f[3] || "" })
                    } else if (tag === "SAVED") {
                        const f = net.fields(rest)
                        if (f[2] === "loopback") continue
                        saved.push({ name: f[0], uuid: f[1], type: f[2], device: f[3] || "", active: f[4] === "yes" })
                    } else if (tag === "WIFI") {
                        const f = net.fields(rest)
                        if (!f[1]) continue
                        const sec = (f[3] || "").trim()
                        if (wl.some(w => w.ssid === f[1])) continue
                        wl.push({ ssid: f[1], signal: Number(f[2]) || 0, secure: sec !== "" && sec !== "--", inUse: f[0] === "*" })
                    } else if (tag === "ADDR") {
                        const p = rest.trim().split(" ")
                        if (p[0] !== "lo") addr[p[0]] = p[1]
                    }
                }
                for (const w of wl) w.known = saved.some(c => c.type === "802-11-wireless" && c.name === w.ssid)
                wl.sort((a, b) => (b.inUse - a.inUse) || (b.signal - a.signal))
                net.devices = devs
                net.wifiHardware = devs.some(d => d.type === "wifi")
                net.connections = saved.filter(c => c.type !== "802-11-wireless" || c.active)
                net.wifi = wl.slice(0, 10)
                net.addresses = addr
            }
        }
    }
    Timer {
        interval: 3000
        repeat: true
        running: net.active
        triggeredOnStart: true
        onTriggered: if (!poll.running) poll.running = true
    }
    function refresh() { if (!poll.running) poll.running = true }

    // ---------------------------------------------------------------- actions
    Process {
        id: act
        onExited: { net.busy = ""; net.refresh() }
        stderr: StdioCollector { onStreamFinished: if (text.trim()) net.lastError = text.trim().split("\n").pop() }
    }
    property string lastError: ""
    function run(label, cmd) {
        if (act.running) return
        lastError = ""
        busy = label
        act.command = cmd
        act.running = true
    }
    function setWifi(on) { wifiOn = on; run("radio", ["nmcli", "radio", "wifi", on ? "on" : "off"]) }
    function rescan() { run("scan", ["nmcli", "device", "wifi", "rescan"]) }
    function connectWifi(ssid, password) {
        run(ssid, password ? ["nmcli", "device", "wifi", "connect", ssid, "password", password]
                           : ["nmcli", "device", "wifi", "connect", ssid])
    }
    function toggleConnection(c) {
        run(c.name, ["nmcli", "connection", c.active ? "down" : "up", "uuid", c.uuid])
    }
    function openSettings() { Quickshell.execDetached(["kcmshell6", "kcm_networkmanagement"]) }

    // ---------------------------------------------------------------- live speed (bytes per second)
    property real netRx: 0
    property real netTx: 0
    property var rxHistory: []
    property var txHistory: []
    property var _prev: null
    function _push(list, v) { const l = list.slice(-39); l.push(v); return l }
    Process {
        id: speed
        command: ["sh", "-c", "awk 'NR>2 && $1 !~ /^lo:/ {rx+=$2; tx+=$10} END {print rx+0, tx+0}' /proc/net/dev"]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = text.trim().split(" ").map(Number)
                const now = Date.now() / 1000
                if (net._prev && now > net._prev.t) {
                    net.netRx = Math.max(0, (p[0] - net._prev.rx) / (now - net._prev.t))
                    net.netTx = Math.max(0, (p[1] - net._prev.tx) / (now - net._prev.t))
                    net.rxHistory = net._push(net.rxHistory, net.netRx)
                    net.txHistory = net._push(net.txHistory, net.netTx)
                }
                net._prev = { rx: p[0], tx: p[1], t: now }
            }
        }
    }
    Timer {
        interval: 1000
        repeat: true
        running: net.active
        triggeredOnStart: true
        onTriggered: if (!speed.running) speed.running = true
    }
    onActiveChanged: if (!active) { _prev = null; rxHistory = []; txHistory = []; netRx = 0; netTx = 0 }
}

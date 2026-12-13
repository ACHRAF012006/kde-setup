pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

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
            "export LC_ALL=C; echo \"CONN $(nmcli networking connectivity 2>/dev/null)\"; " +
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
    function disconnectDevice(device) {
        if (device && devices.some(d => d.device === device && d.state === "connected"))
            run("disconnect", ["nmcli", "--wait", "10", "device", "disconnect", device])
    }
    function rescan() { run("scan", ["nmcli", "device", "wifi", "rescan"]) }

    function connectWifi(ssid, password, hidden, security) {
        const command = ["nmcli", "device", "wifi", "connect", ssid]
        if (password) command.push("password", password)
        if (hidden) command.push("hidden", "yes")
        if (security === "WEP") {
            const isKey = /^[\x20-\x7e]{5}$|^[\x20-\x7e]{13}$|^[a-fA-F0-9]{10}$|^[a-fA-F0-9]{26}$/.test(password)
            command.push("wep-key-type", isKey ? "key" : "phrase")
        }
        run(ssid, command)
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

    // ---------------------------------------------------------------- details of the connection in use
    property var details: []          // [{ k, v }] rows for the Details card
    property string headline: ""      // short summary, e.g. "Wi-Fi 6 · 5 GHz" or "1 Gb/s"

    function rate(mbps) {
        if (!(mbps > 0)) return ""
        return mbps >= 1000 ? (Math.round(mbps / 100) / 10) + " Gb/s" : Math.round(mbps) + " Mb/s"
    }
    // best per-stream rate for each Wi-Fi generation and channel width (Mb/s, short guard interval)
    readonly property var maxPerStream: ({
        "4": { 20: 72.2, 40: 150 },
        "5": { 20: 86.7, 40: 200, 80: 433.3, 160: 866.7 },
        "6": { 20: 143.4, 40: 286.8, 80: 600.5, 160: 1201 },
        "7": { 20: 172.1, 40: 344.1, 80: 720.6, 160: 1441.2, 320: 2882.4 }
    })

    function parseDetails(text, type) {
        const nm = {}, iw = [], modes = []
        let speed = 0, duplex = "", parent = "", driver = "", ap = null, chan = ""
        for (const line of text.split("\n")) {
            const sp = line.indexOf(" ")
            if (sp < 0) continue
            const tag = line.slice(0, sp), rest = line.slice(sp + 1).trim()
            if (tag === "NM") { const c = rest.indexOf(":"); const k = rest.slice(0, c).replace(/\[\d+\]$/, ""); (nm[k] = nm[k] || []).push(rest.slice(c + 1)) }
            else if (tag === "SPEED") speed = Number(rest) || 0
            else if (tag === "DUPLEX") duplex = rest
            else if (tag === "PARENT") parent = rest
            else if (tag === "DRIVER") driver = rest
            else if (tag === "MODE") { const m = rest.match(/^(\d+)base/); if (m) modes.push(Number(m[1])) }
            else if (tag === "IW") iw.push(rest)
            else if (tag === "IWI") chan = rest
            else if (tag === "AP") ap = net.fields(rest)
        }
        const one = k => (nm[k] || []).filter(x => x)[0] || ""
        const rows = []
        let head = ""

        if (type === "wifi") {
            const get = re => { for (const l of iw) { const m = l.match(re); if (m) return m } return null }
            const ssid = (get(/^SSID: (.*)$/) || [])[1] || one("GENERAL.CONNECTION")
            const freq = Number((get(/^freq: ([\d.]+)/) || [])[1] || (ap ? ap[5] : 0)) || 0
            const signal = (get(/^signal: (-?\d+) dBm/) || [])[1]
            const tx = get(/^tx bitrate: ([\d.]+) MBit\/s(.*)$/)
            const rx = get(/^rx bitrate: ([\d.]+) MBit\/s(.*)$/)
            const flags = (tx ? tx[2] : "") + " " + (rx ? rx[2] : "")
            const gen = /EHT/.test(flags) ? "7" : /HE-/.test(flags) ? "6" : /VHT/.test(flags) ? "5" : /MCS/.test(flags) ? "4" : ""
            const std = gen === "7" ? "Wi-Fi 7 (802.11be)"
                : gen === "6" ? (freq >= 5925 ? "Wi-Fi 6E (802.11ax)" : "Wi-Fi 6 (802.11ax)")
                : gen === "5" ? "Wi-Fi 5 (802.11ac)" : gen === "4" ? "Wi-Fi 4 (802.11n)"
                : freq > 0 && freq < 3000 ? "802.11g" : freq > 0 ? "802.11a" : ""
            const band = freq >= 5925 ? "6 GHz" : freq >= 4900 ? "5 GHz" : freq > 0 ? "2.4 GHz" : ""
            let width = Number(((chan.match(/width: (\d+) MHz/) || flags.match(/(\d+)MHz/) || [])[1])) || 20
            const channel = (chan.match(/channel (\d+)/) || [])[1] || (ap ? ap[4] : "")
            let nss = Number((flags.match(/NSS (\d)/) || [])[1]) || 0
            if (!nss && gen === "4") nss = Math.floor((Number((flags.match(/MCS (\d+)/) || [])[1]) || 0) / 8) + 1
            nss = nss || 1
            const table = maxPerStream[gen]
            const max = table ? (table[width] || table[Object.keys(table).map(Number).filter(w => w <= width).pop()]) * nss : 54

            head = [gen ? "Wi-Fi " + gen + (std.indexOf("6E") >= 0 ? "E" : "") : "", band].filter(x => x).join(" · ")
            rows.push({ k: "Network", v: ssid })
            if (std) rows.push({ k: "Standard", v: std })
            if (band) rows.push({ k: "Band", v: [band, channel ? "channel " + channel : "", width + " MHz"].filter(x => x).join(" · ") })
            if (signal) rows.push({ k: "Signal", v: signal + " dBm" + (ap ? "  (" + ap[6] + "%)" : "") })
            if (tx || rx) rows.push({ k: "Link speed", v: (tx ? "↑ " + rate(Number(tx[1])) : "") + (tx && rx ? "   " : "") + (rx ? "↓ " + rate(Number(rx[1])) : "") })
            rows.push({ k: "Max theoretical", v: rate(max) + (gen ? "  (" + nss + (nss > 1 ? " streams" : " stream") + ", " + width + " MHz)" : "") })
            if (ap && ap[3] && ap[3] !== "--") rows.push({ k: "Security", v: ap[3] })
        } else {
            const best = modes.length ? Math.max(...modes) : 0
            head = speed > 0 ? rate(speed) : ""
            rows.push({ k: "Connection", v: one("GENERAL.CONNECTION") })
            rows.push({ k: "Type", v: type === "vlan" ? "VLAN on " + (parent || "?") : typeName(type) })
            if (speed > 0) rows.push({ k: "Link speed", v: rate(speed) + (duplex ? ", " + duplex + " duplex" : "") })
            if (best > 0) rows.push({ k: "Port maximum", v: rate(best) + (driver ? "  (" + driver + ")" : "") })
        }
        const fields = {
            "IP4.ADDRESS": "IPv4", "IP4.GATEWAY": "IPv4 gateway", "IP4.DNS": "IPv4 DNS",
            "IP6.ADDRESS": "IPv6", "IP6.GATEWAY": "IPv6 gateway", "IP6.DNS": "IPv6 DNS",
            "GENERAL.HWADDR": "MAC address"
        }
        for (const key of Object.keys(fields)) {
            for (const value of nm[key] || []) {
                if (value && value !== "--") rows.push({ k: fields[key], v: value })
            }
        }
        for (const opt of nm["DHCP4.OPTION"] || []) {
            const parts = opt.match(/^(dhcp_server_identifier|dhcp_lease_time) = (.+)$/)
            if (!parts) continue
            rows.push(parts[1] === "dhcp_server_identifier"
                ? { k: "DHCP server", v: parts[2] }
                : { k: "DHCP lease", v: parts[2] + " s" })
        }
        details = rows
        headline = head
    }

    Process {
        id: detailsProc
        property string type: ""
        property string device: ""
        stdout: StdioCollector {
            onStreamFinished: {
                if (net.primary && net.primary.device === detailsProc.device)
                    net.parseDetails(text, detailsProc.type)
            }
        }
    }
    function refreshDetails() {
        if (!primary || detailsProc.running) { if (!primary) { details = []; headline = "" } return }
        detailsProc.device = primary.device
        detailsProc.type = primary.type
        detailsProc.command = ["sh", Qt.resolvedUrl("net-details.sh").toString().replace("file://", ""), primary.device]
        detailsProc.running = true
    }
    onPrimaryChanged: refreshDetails()
    Timer {
        interval: 3000
        repeat: true
        running: net.active
        triggeredOnStart: true
        onTriggered: net.refreshDetails()
    }
}

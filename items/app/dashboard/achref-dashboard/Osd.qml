pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import Quickshell.Bluetooth
import Quickshell.Networking

// Short pop-ups in the closed notch when something changes:
// volume / mute, mic mute, audio output, Bluetooth devices, Wi-Fi and internet.
Singleton {
    id: osd

    // what the notch shows right now
    property bool active: false
    property string kind: ""            // volume | mic | output | bluetooth | network
    property string glyph: ""
    property string systemIcon: ""
    property string title: ""
    property string detail: ""
    property real value: -1             // 0..1 shows a bar, -1 none
    property var device: null           // Bluetooth device, for its battery
    property color tint: Theme.accent
    property string valueText: ""       // shown instead of the percentage, e.g. "+0:10"

    function show(k, g, t, d, v, dev, c) {
        kind = k; glyph = g; systemIcon = ""; title = t; detail = d || ""; valueText = ""
        value = v === undefined ? -1 : v
        device = dev || null
        tint = c || Theme.accent
        active = true
        hide.interval = k === "volume" ? 1500 : 2600
        hide.restart()
    }
    Timer { id: hide; onTriggered: osd.active = false }

    function showSystem(icon, text, percent, maximum) {
        const volume = icon.startsWith("audio-volume")
        // PipeWire already reports the default output's volume and mute state.
        // A second popup from Plasma would replace its name and level formatting.
        if (volume && sink && sink.audio) return
        const label = text || (icon.includes("keyboard-brightness") ? "Keyboard brightness"
            : icon.includes("brightness") ? "Brightness" : volume ? "Volume"
            : icon.includes("microphone") ? "Microphone" : "System")
        const value = percent >= 0 && maximum > 0 ? Math.max(0, Math.min(1, percent / maximum)) : -1
        show(volume ? "volume" : "system", Theme.icon(0xF009A), label, "", value)
        systemIcon = /^[a-zA-Z0-9_.-]+$/.test(icon) ? icon : ""
        if (value >= 0) valueText = percent + "%"
    }

    // pop-ups asked for by other apps (Trackpad Edges): ipc call dashboard popup <kind> <title> <detail> <value 0..1 or -1> <value text>
    function popup(k, t, d, v, vt) {
        const g = k === "brightness" ? Theme.icon(0xF00DF)
            : k === "seek-forward" ? Theme.icon(0xF0211)
            : k === "seek-backward" ? Theme.icon(0xF045F)
            : k === "stopped" ? Theme.icon(0xF04DB)
            : k === "touchpad" ? Theme.icon(0xF0B95)
            : Theme.icon(0xF02FC)
        show(k, g, t, d, v, null, k === "stopped" ? Theme.dim : Theme.accent)
        valueText = vt || ""
    }

    // nothing pops up for what's already there when the shell starts
    property bool ready: false
    Timer { running: true; interval: 2500; onTriggered: osd.ready = true }

    // ------------------------------------------------------------ audio
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    PwObjectTracker { objects: [osd.sink, osd.source] }

    readonly property real volume: sink && sink.audio ? sink.audio.volume : 0
    readonly property bool muted: sink && sink.audio ? sink.audio.muted : false
    readonly property bool micMuted: source && source.audio ? source.audio.muted : false

    function nodeName(n) {
        if (!n) return ""
        const d = (n.description || n.nickname || n.name || "").trim()
        return d || "Speakers"
    }
    function isBtNode(n) { return n && (n.name || "").indexOf("bluez") >= 0 }
    function volumeGlyph() {
        if (muted || volume <= 0.001) return Theme.iVolMute
        return volume < 0.34 ? Theme.iVolLow : volume < 0.67 ? Theme.iVolMed : Theme.iVolHigh
    }
    function showVolume() {
        show("volume", volumeGlyph(), muted ? "Muted" : nodeName(sink), "",
             muted ? 0 : Math.min(1, volume), null, muted ? Theme.dim : Theme.accent)
    }
    // scroll on the closed notch: step the volume
    function nudgeVolume(steps) {
        if (!sink || !sink.audio) return
        if (sink.audio.muted && steps > 0) sink.audio.muted = false
        sink.audio.volume = Math.max(0, Math.min(1, Math.round((volume + steps * 0.05) * 20) / 20))
        showVolume()
    }

    onVolumeChanged: if (ready && !lastSinkChange.running) showVolume()
    onMutedChanged: if (ready) showVolume()
    onMicMutedChanged: if (ready) show("mic", micMuted ? Theme.iMicOff : Theme.iMic,
        micMuted ? "Microphone muted" : "Microphone on", nodeName(source), -1, null, micMuted ? Theme.bad : Theme.good)

    // switching output (e.g. headphones connect) also changes "volume": show the output instead
    property string sinkKey: sink ? sink.name : ""
    onSinkKeyChanged: {
        lastSinkChange.restart()
        if (ready && sink) show("output", isBtNode(sink) ? Theme.iHeadphones : Theme.iSpeaker, nodeName(sink), "Audio output", -1)
    }
    Timer { id: lastSinkChange; interval: 800 }

    // ------------------------------------------------------------ bluetooth
    Instantiator {
        model: Bluetooth.devices
        delegate: Connections {
            required property var modelData
            target: modelData
            function onConnectedChanged() {
                if (!osd.ready) return
                const d = modelData
                osd.show("bluetooth", Theme.iBt, d.name || d.deviceName || "Bluetooth device",
                    d.connected ? "Connected" : "Disconnected", -1, d.connected ? d : null,
                    d.connected ? Theme.accent : Theme.dim)
            }
        }
    }

    // ------------------------------------------------------------ network
    readonly property var wifiDevice: {
        const list = Networking.devices ? Networking.devices.values : []
        for (const d of list) if (d.type === DeviceType.Wifi) return d
        return null
    }
    readonly property string wifiName: {
        if (!wifiDevice || !wifiDevice.networks) return ""
        for (const n of wifiDevice.networks.values) if (n.connected) return n.name
        return ""
    }
    property string lastWifi: ""
    onWifiNameChanged: {
        if (ready) {
            if (wifiName) show("network", Theme.iWifi, wifiName, "Wi-Fi connected", -1, null, Theme.accent)
            else if (lastWifi) show("network", Theme.iWifiOff, lastWifi, "Wi-Fi disconnected", -1, null, Theme.dim)
        }
        if (wifiName) lastWifi = wifiName
    }
    readonly property bool wifiOn: Networking.wifiEnabled
    onWifiOnChanged: if (ready && wifiDevice) show("network", wifiOn ? Theme.iWifi : Theme.iWifiOff,
        wifiOn ? "Wi-Fi on" : "Wi-Fi off", "", -1, null, wifiOn ? Theme.accent : Theme.dim)

    // internet up / down (works for wired and VLAN connections too)
    readonly property bool online: Networking.connectivity === NetworkConnectivity.Full
    property bool hadConnectivity: false
    onOnlineChanged: {
        if (ready && hadConnectivity)
            show("network", online ? Theme.iNet : Theme.iNetOff, online ? "Back online" : "No internet",
                 online ? (wifiName || "Connected") : "Check your connection", -1, null, online ? Theme.good : Theme.bad)
        hadConnectivity = true
    }
}

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire

// Each app's volume, remembered by app name and put back whenever the app plays again.
// Runs all the time (Background.qml), not only while the panel is open.
Singleton {
    id: av

    // apps playing sound (playback streams). isSink is known before a node is tracked; its
    // properties (name, icon…) only arrive once it is, which the tracker below does.
    readonly property var apps: (Pipewire.nodes ? Pipewire.nodes.values : []).filter(n => n.audio && n.isStream && n.isSink)
    PwObjectTracker { objects: av.apps }

    // { key: { name, icon, binary, volume, muted } }, key = the app's name in lower case
    property var saved: ({})
    FileView {
        path: Quickshell.env("HOME") + "/.local/state/achref-tray-app-volumes.json"
        id: file
        blockLoading: true
        printErrors: false
        onLoaded: { try { av.saved = JSON.parse(text()) || {} } catch (e) { av.saved = {} } }
    }
    Timer { id: saveLater; interval: 500; onTriggered: file.setText(JSON.stringify(av.saved, null, 1)) }

    function keyOf(n) {
        const p = n && n.properties ? n.properties : {}
        return String(p["application.name"] || p["application.process.binary"] || "").toLowerCase()
    }
    function remember(key, patch) {
        if (!key) return
        const all = Object.assign({}, saved)
        all[key] = Object.assign({}, all[key] || {}, patch)
        saved = all
        saveLater.restart()
    }

    // running programs, to keep silent apps in the list; checked while the Apps tab is open
    property bool watchRunning: false
    property var running: ({})
    Process {
        id: ps
        command: ["ps", "-eo", "comm="]
        stdout: StdioCollector {
            onStreamFinished: {
                const r = {}
                for (const l of text.split("\n")) if (l.trim()) r[l.trim()] = true
                av.running = r
            }
        }
    }
    Timer { interval: 3000; repeat: true; triggeredOnStart: true; running: av.watchRunning; onTriggered: ps.running = true }

    readonly property var liveKeys: apps.map(n => keyOf(n))
    // remembered apps that are running but have no sound stream right now
    readonly property var idleApps: Object.keys(saved)
        .filter(k => liveKeys.indexOf(k) < 0 && saved[k].binary && running[String(saved[k].binary).slice(0, 15)])
        .map(k => Object.assign({ key: k }, saved[k]))

    // each stream: once its details are in, put back the app's saved volume, then keep saving it
    Instantiator {
        model: av.apps
        delegate: Scope {
            id: st
            required property var modelData
            readonly property var props: modelData.properties || {}
            readonly property string key: av.keyOf(modelData)
            property bool restored: false
            onKeyChanged: if (key !== "" && !restored) restoreLater.restart()
            Component.onCompleted: if (key !== "") restoreLater.restart()
            Timer {
                id: restoreLater
                interval: 350
                onTriggered: {
                    const a = st.modelData.audio
                    if (!a || st.key === "") return
                    const s = av.saved[st.key]
                    if (s && s.volume !== undefined) {
                        if (Math.abs(a.volume - s.volume) > 0.004) a.volume = s.volume
                        if (a.muted !== !!s.muted) a.muted = !!s.muted
                    }
                    av.remember(st.key, {
                        name: st.props["application.name"] || st.modelData.description || st.key,
                        icon: st.props["application.icon-name"] || String(st.props["application.process.binary"] || "").toLowerCase(),
                        binary: st.props["application.process.binary"] || "",
                        volume: s && s.volume !== undefined ? s.volume : a.volume,
                        muted: s ? !!s.muted : a.muted
                    })
                    st.restored = true
                }
            }
            Connections {
                target: st.modelData.audio
                function onVolumeChanged() { if (st.restored) av.remember(st.key, { volume: st.modelData.audio.volume }) }
                function onMutedChanged() { if (st.restored) av.remember(st.key, { muted: st.modelData.audio.muted }) }
            }
        }
    }
}

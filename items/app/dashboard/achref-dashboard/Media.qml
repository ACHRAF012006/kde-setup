pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Mpris

// The media player the dashboard shows: the one playing, else the last one used.
Singleton {
    id: m

    // how much useful info a player gives (browsers often show the same song twice)
    function richness(p) {
        return (p.trackTitle ? 4 : 0) + (p.trackArtist ? 2 : 0) + (p.trackArtUrl ? 2 : 0)
    }
    function sameMedia(a, b) {
        if (!a.lengthSupported || !b.lengthSupported || a.length <= 0) return false
        if (Math.abs(a.length - b.length) > 1.5) return false
        const ta = (a.trackTitle || "").toLowerCase(), tb = (b.trackTitle || "").toLowerCase()
        return ta && tb && (ta.indexOf(tb) >= 0 || tb.indexOf(ta) >= 0)
    }
    // all players, minus poorer duplicates of the same song
    readonly property var players: {
        const all = Mpris.players.values
        return all.filter(p => !all.some(o => o !== p && sameMedia(o, p)
            && (richness(o) > richness(p) || (richness(o) === richness(p) && all.indexOf(o) < all.indexOf(p)))))
    }
    property var chosen: null
    readonly property var player: {
        const list = players
        if (chosen && list.indexOf(chosen) >= 0) return chosen
        let best = null, bestScore = -1
        for (const p of list) {
            const score = (p.isPlaying ? 100 : 0) + richness(p)
            if (score > bestScore) { best = p; bestScore = score }
        }
        return best
    }
    readonly property bool hasPlayer: player !== null
    readonly property bool playing: hasPlayer && player.isPlaying
    readonly property string title: hasPlayer ? (player.trackTitle || player.identity || "") : ""
    readonly property string artist: hasPlayer ? (player.trackArtist || "") : ""
    readonly property string trackTitle: hasPlayer ? (player.trackTitle || "") : ""   // real song title only
    readonly property string album: hasPlayer ? (player.trackAlbum || "") : ""
    readonly property string art: hasPlayer ? (player.trackArtUrl || "") : ""
    readonly property real length: hasPlayer && player.lengthSupported ? player.length : 0
    property real position: 0

    function time(sec) {
        if (!(sec > 0)) return "0:00"
        sec = Math.floor(sec)
        const h = Math.floor(sec / 3600), mm = Math.floor(sec % 3600 / 60), ss = sec % 60
        return (h > 0 ? h + ":" + String(mm).padStart(2, "0") : mm) + ":" + String(ss).padStart(2, "0")
    }

    function toggle() { if (hasPlayer && player.canTogglePlaying) player.togglePlaying() }
    function next() { if (hasPlayer && player.canGoNext) player.next() }
    function previous() { if (hasPlayer && player.canGoPrevious) player.previous() }
    function seek(frac) {
        if (hasPlayer && player.canSeek && length > 0) {
            player.position = frac * length
            position = frac * length
        }
    }

    // MPRIS doesn't push position updates: read it while something plays
    Timer {
        interval: 250
        repeat: true
        running: m.hasPlayer && Stats.active
        triggeredOnStart: true
        onTriggered: m.position = m.player && m.player.positionSupported ? m.player.position : 0
    }
}

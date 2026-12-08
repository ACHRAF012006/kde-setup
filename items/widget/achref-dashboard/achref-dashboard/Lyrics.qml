pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Lyrics for the playing track from LRCLIB (lrclib.net): synced when available, plain otherwise.
Singleton {
    id: ly

    property string status: "idle"     // idle | loading | ok | none | error
    property bool synced: false
    property var lines: []              // [{ t: seconds or -1, text }]
    property string trackKey: ""
    property var cache: ({})
    readonly property real offset: 0.35 // show a line slightly early

    readonly property int current: {
        if (!synced || lines.length === 0) return -1
        const p = Media.position + offset
        let lo = 0, hi = lines.length - 1, ans = -1
        while (lo <= hi) {
            const mid = (lo + hi) >> 1
            if (lines[mid].t <= p) { ans = mid; lo = mid + 1 } else hi = mid - 1
        }
        return ans
    }
    readonly property string currentLine: current >= 0 ? lines[current].text : ""

    // "(99) Artist - “Song” (Official Video) - YouTube" -> "Artist Song"
    function cleanQuery(title, artist) {
        let t = title || ""
        t = t.replace(/^\(\d+\)\s*/, "")
             .replace(/\s*[-–|]\s*YouTube( Music)?\s*$/i, "")
             .replace(/\s*[\(\[][^\)\]]*[\)\]]/g, "")
             .replace(/[“”"«»]/g, "")
             .replace(/\b(ft\.?|feat\.?)\s.*$/i, "")
             .replace(/\s+/g, " ")
             .trim()
        const a = (artist || "").replace(/\s*-\s*Topic$/i, "").replace(/VEVO$/i, "").trim()
        if (t.indexOf(" - ") < 0 && a && t.toLowerCase().indexOf(a.toLowerCase()) < 0) t = a + " " + t
        return t.replace(" - ", " ")
    }

    function parse(text) {
        const out = []
        for (const raw of text.split("\n")) {
            const tags = [], re = /\[(\d+):(\d+(?:\.\d+)?)\]/g
            let m, last = 0
            while ((m = re.exec(raw)) !== null) { tags.push(Number(m[1]) * 60 + Number(m[2])); last = re.lastIndex }
            const words = raw.slice(last).trim()
            for (const t of tags) out.push({ t: t, text: words || "♪" })
        }
        out.sort((a, b) => a.t - b.t)
        return out
    }

    function apply(entry) {
        if (!entry) { lines = []; synced = false; status = "none"; return }
        if (entry.syncedLyrics) {
            lines = parse(entry.syncedLyrics); synced = true
        } else if (entry.plainLyrics) {
            lines = entry.plainLyrics.split("\n").map(s => ({ t: -1, text: s.trim() })); synced = false
        } else if (entry.instrumental) {
            lines = [{ t: -1, text: "♪ Instrumental ♪" }]; synced = false
        } else { lines = []; synced = false; status = "none"; return }
        status = lines.length ? "ok" : "none"
    }

    function norm(x) { return (x || "").toLowerCase().replace(/[^\p{L}\p{N}]+/gu, "") }

    function pick(results, query) {
        if (!Array.isArray(results) || results.length === 0) return null
        const len = Media.length
        const q = norm(query)
        let best = null, bestScore = 1e9
        for (const r of results) {
            // the song's own name must appear in what's playing, or it's a wrong match
            const name = norm(r.trackName)
            if (!name || q.indexOf(name) < 0) continue
            let score = (r.syncedLyrics ? 0 : 1000) + (r.plainLyrics || r.syncedLyrics ? 0 : 5000)
            if (len > 0 && r.duration) score += Math.abs(r.duration - len)
            if (score < bestScore) { best = r; bestScore = score }
        }
        return best
    }

    function refresh() {
        const key = Media.trackTitle + "|" + Media.artist
        if (key === trackKey) return
        trackKey = key
        lines = []; synced = false
        if (!Media.hasPlayer || !Media.trackTitle) { status = "idle"; return }
        if (cache[key] !== undefined) { apply(cache[key]); return }
        status = "loading"
        fetch.key = key
        fetch.query = cleanQuery(Media.trackTitle, Media.artist)
        fetch.command = ["curl", "-sf", "--max-time", "12", "-G", "-A", "achref-dashboard/1.0 (Quickshell)",
                         "--data-urlencode", "q=" + fetch.query,
                         "https://lrclib.net/api/search"]
        fetch.running = true
    }

    Process {
        id: fetch
        property string key: ""
        property string query: ""
        stdout: StdioCollector {
            onStreamFinished: {
                let entry = null
                try { entry = ly.pick(JSON.parse(text), fetch.query) } catch (e) {}
                ly.cache[fetch.key] = entry
                if (fetch.key === ly.trackKey) ly.apply(entry)
            }
        }
        onExited: code => { if (code !== 0 && fetch.key === ly.trackKey) ly.status = "error" }
    }

    // wait for the title/artist to settle (players update them one by one)
    Timer { id: debounce; interval: 700; onTriggered: ly.refresh() }
    Connections {
        target: Media
        function onTrackTitleChanged() { debounce.restart() }
        function onArtistChanged() { debounce.restart() }
    }
    Component.onCompleted: debounce.start()
}

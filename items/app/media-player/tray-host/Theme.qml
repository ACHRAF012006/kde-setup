pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Colours and sizes from achref's "Clean" theme (Willow Dark Blur + Darkly).
Singleton {
    id: theme

    readonly property string configHome: Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config"
    readonly property var appearance: {
        try { return JSON.parse(preferences.text()) || {} }
        catch (error) { return {} }
    }
    FileView {
        id: preferences
        path: theme.configHome + "/kde-setup/desktop-appearance.json"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
    }
    // Plasma updates this file for wallpaper changes, including changes made
    // outside the Store. Keep the user's manual panel color as a fallback.
    FileView {
        id: kde
        path: theme.configHome + "/kdeglobals"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
    }
    readonly property string wallpaperAccent: {
        const general = (kde.text().split(/^\[General\]$/m)[1] || "").split(/^\[/m)[0]
        if (!/^accentColorFromWallpaper=true$/m.test(general)) return ""
        const match = /^AccentColor=(\d+),(\d+),(\d+)(?:,255)?$/m.exec(general)
        if (!match) return ""
        const rgb = match.slice(1).map(Number)
        if (rgb.some(channel => channel > 255)) return ""
        return "#" + rgb.map(channel => channel.toString(16).padStart(2, "0")).join("")
    }

    readonly property real panelOpacity: typeof appearance.panelOpacity === "number"
        ? Math.max(0.76, Math.min(1, appearance.panelOpacity)) : 0.80
    readonly property bool reduceMotion: appearance.reduceMotion === true
    readonly property color bg: wallpaperAccent
        ? Qt.rgba(0.09 + accent.r * 0.045, 0.09 + accent.g * 0.045, 0.09 + accent.b * 0.045, panelOpacity)
        : Qt.rgba(25 / 255, 25 / 255, 25 / 255, panelOpacity)
    // the closed notch: a bit darker than the taskbar (#191919) so it stands out, slightly see-through
    readonly property color island: Qt.rgba(12 / 255, 12 / 255, 12 / 255, 0.88)
    readonly property color card: Qt.rgba(1, 1, 1, 0.045)
    readonly property color cardHover: Qt.rgba(1, 1, 1, 0.08)
    readonly property color border: Qt.rgba(1, 1, 1, 0.08)
    readonly property color text: "#ffffff"
    readonly property color subtext: "#a3adb8"
    readonly property color dim: "#707d8a"
    readonly property color accent: wallpaperAccent || (
        typeof appearance.accent === "string" && /^#[0-9a-f]{6}$/i.test(appearance.accent)
        ? appearance.accent : "#3daee9")
    readonly property color accentSoft: Qt.rgba(accent.r, accent.g, accent.b, 0.18)
    readonly property color onAccent: luminance(accent) > 0.179 ? "#000000" : "#ffffff"
    // Retain the blue default and lift very dark custom accents for use on dark surfaces.
    readonly property color accentInk: {
        let color = accent
        // A 76%-opaque charcoal panel reaches about #505050 over a white wallpaper.
        // Keep accent glyphs readable over that surface.
        while (luminance(color) < 0.36)
            color = Qt.rgba(color.r * 0.75 + 0.25, color.g * 0.75 + 0.25, color.b * 0.75 + 0.25, 1)
        return color
    }

    function luminance(color) {
        function linear(channel) {
            return channel <= 0.04045 ? channel / 12.92 : Math.pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(color.r) + 0.7152 * linear(color.g) + 0.0722 * linear(color.b)
    }
    readonly property color track: Qt.rgba(1, 1, 1, 0.08)
    readonly property color warn: "#f67400"
    readonly property color bad: "#da4453"
    readonly property color good: "#27ae60"

    readonly property int radius: 16
    readonly property int radiusSmall: 12
    readonly property int gap: 10
    readonly property int pad: 14

    readonly property string font: "Noto Sans"
    readonly property string mono: "JetBrainsMono Nerd Font"

    readonly property int anim: duration(220)
    readonly property int animFast: duration(140)
    readonly property real shadowBlur: 0.9
    readonly property int shadowDrop: 4
    readonly property color shadow: "#99000000"

    function duration(milliseconds) { return reduceMotion ? 0 : milliseconds }

    // colour for a 0..1 load value: accent, then orange, then red
    function load(v) { return v > 0.9 ? bad : v > 0.7 ? warn : accent }

    // Nerd Font icons
    function icon(code) { return String.fromCodePoint(code) }
    readonly property string iDashboard: icon(0xF056E)
    readonly property string iMusic: icon(0xF075A)
    readonly property string iGauge: icon(0xF04C5)
    readonly property string iPlay: icon(0xF040A)
    readonly property string iPause: icon(0xF03E4)
    readonly property string iNext: icon(0xF04AD)
    readonly property string iPrev: icon(0xF04AE)
    readonly property string iShuffle: icon(0xF049D)
    readonly property string iRepeat: icon(0xF0456)
    readonly property string iRepeatOne: icon(0xF0458)
    readonly property string iCpu: icon(0xF0EE0)
    readonly property string iMemory: icon(0xF035B)
    readonly property string iDisk: icon(0xF02CA)
    readonly property string iTemp: icon(0xF050F)
    readonly property string iNet: icon(0xF06F3)
    readonly property string iDown: icon(0xF0045)
    readonly property string iUp: icon(0xF005D)
    readonly property string iBattery: icon(0xF0079)
    readonly property string iCharging: icon(0xF0084)
    readonly property string iLeft: icon(0xF0141)
    readonly property string iRight: icon(0xF0142)
    readonly property string iClock: icon(0xF0954)
    readonly property string iLocation: icon(0xF034E)
    readonly property string iWifi: icon(0xF05A9)
    readonly property string iWifiOff: icon(0xF05AA)
    readonly property string iBt: icon(0xF00AF)
    readonly property string iBtOff: icon(0xF00B2)
    readonly property string iSpeaker: icon(0xF04C3)
    readonly property string iSwap: icon(0xF04E1)
    readonly property string iVolHigh: icon(0xF057E)
    readonly property string iVolMed: icon(0xF0580)
    readonly property string iVolLow: icon(0xF057F)
    readonly property string iVolMute: icon(0xF075F)
    readonly property string iMic: icon(0xF036C)
    readonly property string iMicOff: icon(0xF036D)
    readonly property string iHeadphones: icon(0xF02CB)
    readonly property string iNetOff: icon(0xF0A8E)
    readonly property string iMonitor: icon(0xF0379)
    readonly property string iEthernet: icon(0xF0200)
    readonly property string iLan: icon(0xF0318)
    readonly property string iVpn: icon(0xF0582)
    readonly property string iSettings: icon(0xF0493)
    readonly property string iCheck: icon(0xF012C)
    readonly property string iApps: icon(0xF003B)
    readonly property string iWifi1: icon(0xF091F)
    readonly property string iWifi2: icon(0xF0922)
    readonly property string iWifi3: icon(0xF0925)
    readonly property string iWifi4: icon(0xF0928)
    function wifiGlyph(signal) { return signal > 75 ? iWifi4 : signal > 50 ? iWifi3 : signal > 25 ? iWifi2 : iWifi1 }
    readonly property string iHotspot: icon(0xF0003)
    readonly property string iLock: icon(0xF033E)
    readonly property string iSleep: icon(0xF0904)
    readonly property string iPower: icon(0xF0425)
    readonly property string iLyrics: icon(0xF0CB9)
    readonly property string iDrop: icon(0xF058C)
    readonly property string iWind: icon(0xF059D)

    // wttr.in / WWO weather code -> Nerd Font icon (night variants after dark)
    function weather(code, night) {
        if (code === 113) return night ? icon(0xF0594) : icon(0xF0599)
        if (code === 116) return night ? icon(0xF0F31) : icon(0xF0595)
        if (code === 119 || code === 122) return icon(0xF0590)
        if ([143, 248, 260].includes(code)) return icon(0xF0591)
        if ([200, 386, 389, 392, 395].includes(code)) return icon(0xF0593)
        if ([227, 230, 323, 326, 329, 332, 335, 338, 368, 371].includes(code)) return icon(0xF0598)
        if ([179, 182, 185, 281, 284, 311, 314, 317, 320, 350, 362, 365, 374, 377].includes(code)) return icon(0xF067F)
        if ([299, 302, 305, 308, 356, 359].includes(code)) return icon(0xF0596)
        return icon(0xF0597)
    }
    function weatherColor(code) {
        if (code === 113) return "#fdbc4b"
        if (code === 116) return "#f5d27a"
        if ([200, 386, 389, 392, 395].includes(code)) return "#c9a2f2"
        if ([119, 122, 143, 248, 260].includes(code)) return subtext
        return accent
    }
}

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import qs

// Battery, power profile and "keep awake" (blocks sleep and screen locking until turned off).
Singleton {
    id: pw
    readonly property var battery: UPower.displayDevice
    readonly property bool hasBattery: battery && battery.isLaptopBattery && battery.isPresent
    // UPower gives 0..100 on some versions and 0..1 on others
    function frac(p) { return p > 1 ? p / 100 : p }
    readonly property real percent: hasBattery ? frac(battery.percentage) : 0      // 0..1
    readonly property bool charging: hasBattery && battery.state === UPowerDeviceState.Charging
    readonly property bool full: hasBattery && (battery.state === UPowerDeviceState.FullyCharged
        || battery.state === UPowerDeviceState.PendingCharge && !UPower.onBattery)
    readonly property bool pluggedIn: !UPower.onBattery

    function duration(sec) {
        if (!(sec > 0)) return ""
        const h = Math.floor(sec / 3600), m = Math.round((sec % 3600) / 60)
        return h > 0 ? h + " h " + m + " min" : m + " min"
    }
    readonly property string status: !hasBattery ? ""
        : full ? "Fully charged"
        : charging ? (battery.timeToFull > 0 ? duration(battery.timeToFull) + " until full" : "Charging")
        : pluggedIn ? "Plugged in, not charging"
        : battery.timeToEmpty > 0 ? duration(battery.timeToEmpty) + " left" : "On battery"

    // other things with a battery: mouse, keyboard, headphones…
    readonly property var gadgets: {
        const out = []
        for (const d of UPower.devices.values) {
            if (!d || !d.ready || d.isLaptopBattery || d.type === UPowerDeviceType.LinePower || d.type === UPowerDeviceType.Battery) continue
            if (d.percentage <= 0) continue
            out.push(d)
        }
        return out
    }

    // ---- keep awake: a systemd-inhibit lock held for as long as it's on
    property bool keepAwake: false
    Process {
        running: pw.keepAwake
        command: ["systemd-inhibit", "--what=idle:sleep", "--who=Battery panel", "--why=Keep awake is on in the tray", "sleep", "infinity"]
    }
}

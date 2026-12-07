import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.extras as PlasmaExtras
import org.kde.plasma.plasma5support as P5Support
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    // ---- state -------------------------------------------------------------
    property string serviceState: "inactive"   // active | activating | deactivating | inactive | failed
    property bool busy: false                   // waiting for start/stop to finish
    property string channelText: ""
    property var clients: []                    // [{mac, name, ip, signal, connected}]
    property bool showSettings: false
    property string errorText: ""
    property bool hasCreateAp: true             // linux-wifi-hotspot installed
    property bool systemReady: true             // setup-system.sh has run
    readonly property bool needsPassword: Plasmoid.configuration.password.length < 8
    readonly property string setupScript: decodeURIComponent(Qt.resolvedUrl("../code/setup-system.sh").toString().replace(/^file:\/\//, ""))

    readonly property bool isOn: serviceState === "active" && channelText !== ""
    readonly property bool isStarting: busy || serviceState === "activating"
                                       || (serviceState === "active" && channelText === "")
    readonly property string ssid: Plasmoid.configuration.ssid
    readonly property string password: Plasmoid.configuration.password

    Plasmoid.icon: "network-wireless-hotspot"
    Plasmoid.status: PlasmaCore.Types.ActiveStatus
    toolTipMainText: i18n("Hotspot")
    toolTipSubText: isOn ? i18np("On · %2 · 1 device", "On · %2 · %1 devices", clients.length, ssid)
                         : isStarting ? i18n("Starting…") : i18n("Off")

    switchWidth: Kirigami.Units.gridUnit * 12
    switchHeight: Kirigami.Units.gridUnit * 12

    // ---- command runner ----------------------------------------------------
    P5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        property var callbacks: ({})
        onNewData: (source, data) => {
            disconnectSource(source)
            const cb = callbacks[source]
            delete callbacks[source]
            if (cb) cb(data["exit code"], data["stdout"] || "", data["stderr"] || "")
        }
        function run(cmd, cb) {
            // a unique comment keeps identical commands from being merged
            const src = cmd + " #" + Date.now() + Math.random()
            callbacks[src] = cb
            connectSource(src)
        }
    }

    function shq(s) { return "'" + String(s).replace(/'/g, "'\\''") + "'" }

    readonly property string statusCmd:
        "systemctl is-active create_ap.service; echo @@INFO; iw dev ap0 info 2>/dev/null; " +
        "echo @@STA; iw dev ap0 station dump 2>/dev/null; " +
        "echo @@LEASES; cat /tmp/create_ap.*.conf.*/dnsmasq.leases 2>/dev/null; " +
        "echo @@SETUP; command -v create_ap >/dev/null && echo CREATE_AP; " +
        "test -x /usr/local/bin/hotspot-config && echo HELPER; true"

    function refresh() {
        exec.run(statusCmd, (code, out) => parseStatus(out))
    }

    function parseStatus(out) {
        const sections = {}
        let cur = "state"
        sections[cur] = []
        for (const line of out.split("\n")) {
            if (line.startsWith("@@")) { cur = line.slice(2); sections[cur] = []; continue }
            sections[cur].push(line)
        }
        serviceState = (sections.state[0] || "inactive").trim()
        const setup = (sections.SETUP || []).join(" ")
        hasCreateAp = setup.includes("CREATE_AP")
        systemReady = hasCreateAp && setup.includes("HELPER")

        // channel: "channel 149 (5745 MHz), width: 80 MHz, center1: ..."
        channelText = ""
        for (const l of (sections.INFO || [])) {
            const m = l.match(/channel (\d+) \((\d+)(?:\.\d+)? MHz\)(?:, width: (\d+) MHz)?/)
            if (m) {
                const f = parseInt(m[2])
                const band = f < 3000 ? "2.4 GHz" : f < 5900 ? "5 GHz" : "6 GHz"
                channelText = band + " · " + i18n("Channel %1", m[1]) + (m[3] ? " · " + m[3] + " MHz" : "")
            }
        }

        // leases: "expiry mac ip hostname clientid"
        const leases = {}
        for (const l of (sections.LEASES || [])) {
            const p = l.trim().split(/\s+/)
            if (p.length >= 4) leases[p[1].toLowerCase()] = { ip: p[2], name: p[3] === "*" ? "" : p[3] }
        }

        const list = []
        let c = null
        for (const l of (sections.STA || [])) {
            let m = l.match(/^Station ([0-9a-f:]{17})/i)
            if (m) { c = { mac: m[1].toLowerCase(), signal: 0, connected: 0 }; list.push(c); continue }
            if (!c) continue
            if ((m = l.match(/^\s*signal:\s*(-?\d+)/))) c.signal = parseInt(m[1])
            else if ((m = l.match(/^\s*connected time:\s*(\d+)/))) c.connected = parseInt(m[1])
        }
        for (const s of list) {
            const lease = leases[s.mac] || {}
            s.name = lease.name || ""
            s.ip = lease.ip || ""
        }
        clients = list

        if (busy && (isOn || serviceState === "inactive" || serviceState === "failed")) busy = false
        if (serviceState === "failed") errorText = i18n("The hotspot failed to start. Check: journalctl -u create_ap")
    }

    function setEnabled(on) {
        errorText = ""
        busy = true
        exec.run("systemctl " + (on ? "start" : "stop") + " create_ap.service", (code, out, err) => {
            if (code !== 0) { busy = false; errorText = err.trim() || i18n("Could not change the hotspot state") }
            refresh()
        })
    }

    function saveSettings(newSsid, newPass) {
        errorText = ""
        busy = true
        exec.run("pkexec /usr/local/bin/hotspot-config " + shq(newSsid) + " " + shq(newPass), (code, out, err) => {
            busy = false
            if (code === 0) {
                Plasmoid.configuration.ssid = newSsid
                Plasmoid.configuration.password = newPass
                showSettings = false
            } else if (code === 126 || code === 127) {
                errorText = i18n("Not saved: authentication was cancelled")
            } else {
                errorText = err.trim() || i18n("Could not save the settings")
            }
            refresh()
        })
    }

    function runSetup() {
        errorText = ""
        busy = true
        exec.run("pkexec bash " + shq(setupScript), (code, out, err) => {
            busy = false
            if (code === 126 || code === 127) errorText = i18n("Setup was cancelled")
            else if (code !== 0) errorText = err.trim() || i18n("Setup failed")
            refresh()
        })
    }

    function formatDuration(sec) {
        if (sec < 60) return i18n("just now")
        if (sec < 3600) return i18np("%1 min", "%1 min", Math.floor(sec / 60))
        return i18n("%1 h %2 min", Math.floor(sec / 3600), Math.floor(sec % 3600 / 60))
    }

    function signalIcon(dbm) {
        if (dbm === 0) return "network-wireless-connected-100"
        if (dbm >= -55) return "network-wireless-connected-100"
        if (dbm >= -65) return "network-wireless-connected-75"
        if (dbm >= -75) return "network-wireless-connected-50"
        return "network-wireless-connected-25"
    }

    Timer {
        interval: root.expanded || root.isStarting ? 1500 : 5000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    // ---- panel icon --------------------------------------------------------
    compactRepresentation: MouseArea {
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        onClicked: mouse => {
            if (mouse.button === Qt.MiddleButton) root.setEnabled(!root.isOn)
            else root.expanded = !root.expanded
        }
        Kirigami.Icon {
            anchors.fill: parent
            source: Plasmoid.icon
            active: parent.containsMouse
            opacity: root.isOn ? 1 : 0.45
            Behavior on opacity { NumberAnimation { duration: Kirigami.Units.shortDuration } }
        }
    }

    // ---- popup -------------------------------------------------------------
    fullRepresentation: PlasmaExtras.Representation {
        Layout.minimumWidth: Kirigami.Units.gridUnit * 18
        Layout.preferredWidth: Kirigami.Units.gridUnit * 20
        Layout.minimumHeight: Kirigami.Units.gridUnit * 14
        Layout.preferredHeight: Kirigami.Units.gridUnit * 22
        collapseMarginsHint: true

        header: PlasmaExtras.PlasmoidHeading {
            RowLayout {
                anchors.fill: parent
                spacing: Kirigami.Units.smallSpacing

                PlasmaComponents3.Switch {
                    id: toggle
                    text: i18n("Enable")
                    checked: root.isOn || root.isStarting
                    enabled: !root.busy && root.systemReady && !root.needsPassword
                    onToggled: root.setEnabled(checked)
                }
                Item { Layout.fillWidth: true }
                PlasmaComponents3.BusyIndicator {
                    visible: root.isStarting
                    Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
                    Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
                }
                PlasmaComponents3.ToolButton {
                    icon.name: "configure"
                    checkable: true
                    checked: root.showSettings
                    onToggled: root.showSettings = checked
                    PlasmaComponents3.ToolTip.text: i18n("Hotspot settings")
                    PlasmaComponents3.ToolTip.visible: hovered
                    PlasmaComponents3.ToolTip.delay: Kirigami.Units.toolTipDelay
                    Accessible.name: PlasmaComponents3.ToolTip.text
                }
            }
        }

        contentItem: ColumnLayout {
            spacing: 0

            // error banner
            PlasmaComponents3.Label {
                Layout.fillWidth: true
                Layout.margins: Kirigami.Units.largeSpacing
                visible: root.errorText !== ""
                text: root.errorText
                color: Kirigami.Theme.negativeTextColor
                wrapMode: Text.WordWrap
            }

            // ---------- settings page ----------
            ColumnLayout {
                visible: root.showSettings
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.margins: Kirigami.Units.largeSpacing
                spacing: Kirigami.Units.smallSpacing

                PlasmaExtras.Heading { level: 4; text: i18n("Network name") }
                PlasmaComponents3.TextField {
                    id: ssidField
                    Layout.fillWidth: true
                    text: root.ssid
                    maximumLength: 32
                }
                PlasmaExtras.Heading { level: 4; text: i18n("Password"); Layout.topMargin: Kirigami.Units.smallSpacing }
                PlasmaExtras.PasswordField {
                    id: passField
                    Layout.fillWidth: true
                    text: root.password
                    maximumLength: 63
                }
                PlasmaComponents3.Label {
                    Layout.fillWidth: true
                    readonly property bool nameOk: ssidField.text.length >= 1 && ssidField.text.trim() === ssidField.text
                    readonly property bool passOk: passField.text.length >= 8
                    readonly property bool charsOk: !/[\\$`"']/.test(ssidField.text + passField.text)
                    text: !root.systemReady ? i18n("Finish the one-time setup first (close settings to see it).")
                        : !nameOk ? i18n("Enter a name (no spaces at the start or end).")
                        : !passOk ? i18n("The password needs at least 8 characters.")
                        : !charsOk ? i18n("Quotes, backslashes and $ are not allowed.")
                        : i18n("Saving asks for your password once. A running hotspot restarts with the new settings.")
                    color: nameOk && passOk && charsOk ? Kirigami.Theme.disabledTextColor : Kirigami.Theme.neutralTextColor
                    wrapMode: Text.WordWrap
                    font: Kirigami.Theme.smallFont
                    id: hint
                }
                Item { Layout.fillHeight: true }
                RowLayout {
                    Layout.fillWidth: true
                    Item { Layout.fillWidth: true }
                    PlasmaComponents3.Button {
                        text: i18n("Cancel")
                        icon.name: "dialog-cancel"
                        onClicked: { ssidField.text = root.ssid; passField.text = root.password; root.showSettings = false }
                    }
                    PlasmaComponents3.Button {
                        text: i18n("Save")
                        icon.name: "document-save"
                        enabled: hint.nameOk && hint.passOk && hint.charsOk && !root.busy && root.systemReady
                        onClicked: root.saveSettings(ssidField.text, passField.text)
                    }
                }
            }

            // ---------- off / starting ----------
            Item {
                visible: !root.showSettings && !root.isOn
                Layout.fillWidth: true
                Layout.fillHeight: true
                PlasmaExtras.PlaceholderMessage {
                    anchors.centerIn: parent
                    width: parent.width - Kirigami.Units.gridUnit * 4
                    // which screen to show, in order of what is missing
                    readonly property string mode: !root.hasCreateAp ? "missing"
                        : !root.systemReady ? "setup"
                        : root.isStarting ? "starting"
                        : root.needsPassword ? "password" : "off"
                    iconName: mode === "missing" ? "dialog-warning" : "network-wireless-hotspot"
                    text: ({
                        missing: i18n("linux-wifi-hotspot is not installed"),
                        setup: i18n("One-time setup needed"),
                        starting: i18n("Starting hotspot…"),
                        password: i18n("Choose a name and password"),
                        off: i18n("Hotspot is off")
                    })[mode]
                    explanation: ({
                        missing: i18n("Install it with your package manager, for example: paru -S linux-wifi-hotspot"),
                        setup: i18n("Lets this widget turn the hotspot on and off. Asks for your password once."),
                        starting: "",
                        password: i18n("Pick what other devices will see and type to connect."),
                        off: i18n("Share this PC's Wi-Fi connection as “%1”.", root.ssid)
                    })[mode]
                    helpfulAction: mode === "setup" ? setupAction
                        : mode === "password" ? passwordAction
                        : mode === "off" ? turnOnAction : null
                }
                Kirigami.Action {
                    id: turnOnAction
                    text: i18n("Turn On")
                    icon.name: "network-wireless-hotspot"
                    onTriggered: root.setEnabled(true)
                }
                Kirigami.Action {
                    id: setupAction
                    text: i18n("Finish Setup")
                    icon.name: "configure"
                    enabled: !root.busy
                    onTriggered: root.runSetup()
                }
                Kirigami.Action {
                    id: passwordAction
                    text: i18n("Set Up Hotspot")
                    icon.name: "configure"
                    onTriggered: root.showSettings = true
                }
            }

            // ---------- on ----------
            ColumnLayout {
                visible: !root.showSettings && root.isOn
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                // network card
                RowLayout {
                    Layout.fillWidth: true
                    Layout.margins: Kirigami.Units.largeSpacing
                    spacing: Kirigami.Units.largeSpacing
                    Kirigami.Icon {
                        source: "network-wireless-hotspot"
                        Layout.preferredWidth: Kirigami.Units.iconSizes.large
                        Layout.preferredHeight: Kirigami.Units.iconSizes.large
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        PlasmaExtras.Heading { level: 3; text: root.ssid; elide: Text.ElideRight; Layout.fillWidth: true }
                        PlasmaComponents3.Label {
                            text: root.channelText
                            opacity: 0.7
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                        }
                        RowLayout {
                            spacing: Kirigami.Units.smallSpacing
                            PlasmaComponents3.Label {
                                id: pwLabel
                                property bool shown: false
                                text: shown ? root.password : "••••••••"
                                font.family: shown ? "monospace" : Kirigami.Theme.defaultFont.family
                                opacity: 0.7
                            }
                            PlasmaComponents3.ToolButton {
                                icon.name: pwLabel.shown ? "password-show-off" : "password-show-on"
                                display: PlasmaComponents3.AbstractButton.IconOnly
                                text: pwLabel.shown ? i18n("Hide password") : i18n("Show password")
                                onClicked: pwLabel.shown = !pwLabel.shown
                                PlasmaComponents3.ToolTip.text: text
                                PlasmaComponents3.ToolTip.visible: hovered
                            }
                            PlasmaComponents3.ToolButton {
                                icon.name: "edit-copy"
                                display: PlasmaComponents3.AbstractButton.IconOnly
                                text: i18n("Copy password")
                                onClicked: { copyHelper.text = root.password; copyHelper.selectAll(); copyHelper.copy() }
                                PlasmaComponents3.ToolTip.text: text
                                PlasmaComponents3.ToolTip.visible: hovered
                            }
                            TextEdit { id: copyHelper; visible: false }
                        }
                    }
                }

                PlasmaExtras.ListSectionHeader {
                    Layout.fillWidth: true
                    text: i18np("1 connected device", "%1 connected devices", root.clients.length)
                }

                PlasmaComponents3.ScrollView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentWidth: availableWidth

                    ListView {
                        id: clientList
                        model: root.clients
                        spacing: 0
                        clip: true
                        delegate: PlasmaComponents3.ItemDelegate {
                            width: ListView.view.width
                            hoverEnabled: true
                            contentItem: RowLayout {
                                spacing: Kirigami.Units.largeSpacing
                                Kirigami.Icon {
                                    source: "smartphone"
                                    Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                                    Layout.preferredHeight: Kirigami.Units.iconSizes.medium
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0
                                    PlasmaComponents3.Label {
                                        Layout.fillWidth: true
                                        text: modelData.name || modelData.mac
                                        elide: Text.ElideRight
                                    }
                                    PlasmaComponents3.Label {
                                        Layout.fillWidth: true
                                        text: [modelData.ip, root.formatDuration(modelData.connected)].filter(x => x).join(" · ")
                                        font: Kirigami.Theme.smallFont
                                        opacity: 0.7
                                        elide: Text.ElideRight
                                    }
                                }
                                Kirigami.Icon {
                                    source: root.signalIcon(modelData.signal)
                                    Layout.preferredWidth: Kirigami.Units.iconSizes.small
                                    Layout.preferredHeight: Kirigami.Units.iconSizes.small
                                }
                            }
                        }

                        PlasmaExtras.PlaceholderMessage {
                            anchors.centerIn: parent
                            width: parent.width - Kirigami.Units.gridUnit * 4
                            visible: clientList.count === 0
                            iconName: "network-connect"
                            text: i18n("No devices connected")
                            explanation: i18n("Connect to “%1” from your phone or another device.", root.ssid)
                        }
                    }
                }
            }
        }
    }
}

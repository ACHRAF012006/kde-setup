import QtQuick
import QtQuick.Controls as QQC2
import QtMultimedia
import org.kde.prison.scanner
import qs

Rectangle {
    id: scanner
    signal joinRequested(string ssid, string password, bool hidden, string security)
    property var network: null
    property string scanMessage: ""
    property string cameraError: ""

    implicitHeight: body.implicitHeight + 24
    color: Theme.card
    border.color: Theme.border
    radius: Theme.radiusSmall

    function readCode(text) {
        if (!text.startsWith("WIFI:")) {
            scanMessage = "Point the camera at a Wi-Fi QR code."
            return
        }

        // Backslash escapes separators inside SSIDs and passwords.
        const fields = Object.create(null)
        const tokens = text.slice(5).match(/(?:\\[\s\S]|[^;\\])+/g) || []
        for (const token of tokens) {
            const separator = token.indexOf(":")
            if (separator > 0)
                fields[token.slice(0, separator)] = token.slice(separator + 1).replace(/\\([\s\S])/g, "$1")
        }

        const ssid = fields.S || ""
        const security = (fields.T || "nopass").toUpperCase()
        const password = security === "NOPASS" ? "" : (fields.P || "")
        if (!ssid || ssid.includes("\u0000") || password.includes("\u0000") ||
            (security !== "NOPASS" && !password)) {
            scanMessage = "This Wi-Fi QR code is missing valid network details."
            return
        }
        if (!["NOPASS", "WPA", "WPA2", "WEP"].includes(security)) {
            scanMessage = "This QR code uses an unsupported Wi-Fi security type."
            return
        }

        network = { ssid, password, security, hidden: (fields.H || "").toLowerCase() === "true" }
    }

    MediaDevices { id: media }

    CaptureSession {
        camera: Camera {
            cameraDevice: media.defaultVideoInput
            active: scanner.visible && !scanner.network && media.videoInputs.length > 0 && !scanner.cameraError
            onErrorOccurred: (_, message) => {
                scanner.cameraError = message || "Could not open the camera."
            }
        }
        videoOutput: preview
    }

    VideoScanner {
        formats: Format.QRCode
        videoSink: preview.videoSink
        onResultContentChanged: result => {
            if (!scanner.network && result.hasText)
                scanner.readCode(result.text)
        }
    }

    Column {
        id: body
        x: 12
        y: 12
        width: parent.width - 24
        spacing: 8

        VideoOutput {
            id: preview
            visible: !scanner.network && media.videoInputs.length > 0 && !scanner.cameraError
            width: parent.width
            height: Math.min(width * 0.62, 200)
            fillMode: VideoOutput.PreserveAspectFit
        }

        Txt {
            width: parent.width
            textFormat: Text.PlainText
            elide: Text.ElideNone
            wrapMode: Text.Wrap
            text: scanner.network ? "Join " + scanner.network.ssid + "?"
                : scanner.cameraError ? "Camera unavailable. " + scanner.cameraError
                : !media.videoInputs.length ? "No camera found."
                : scanner.scanMessage || "Point the camera at a Wi-Fi QR code."
        }

        Row {
            visible: !!scanner.network
            spacing: 8

            QQC2.Button {
                text: "Connect"
                enabled: !Net.busy
                onClicked: {
                    const network = scanner.network
                    scanner.joinRequested(network.ssid, network.password, network.hidden, network.security)
                }
            }
            QQC2.Button {
                text: "Scan again"
                onClicked: {
                    scanner.scanMessage = ""
                    scanner.network = null
                }
            }
        }
    }
}

// Thin loader: KWin caches QML by URL, so the real script is loaded with a
// unique query string each time; edits apply on reload without logging out.
import QtQuick

Item {
    Loader {
        source: Qt.resolvedUrl("SnapLayouts.qml") + "?v=" + Date.now()
        onStatusChanged: if (status === Loader.Error) console.warn("Snap Layouts failed to load", sourceComponent)
    }
}

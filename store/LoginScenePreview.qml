import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

ColumnLayout {
    id: preview
    required property var settings
    property bool showPlayback: false
    readonly property var loadedScene: screen.item
    readonly property var themeSettings: Object.assign({}, settings, {
        background: typeof settings.background === "string" && settings.background.startsWith("/")
            ? "file://" + settings.background : ""
    })
    spacing: Kirigami.Units.smallSpacing

    Rectangle {
        id: frame
        Layout.fillWidth: true
        Layout.preferredHeight: width * 9 / 16
        color: "#101418"
        clip: true

        Loader {
            id: screen
            objectName: "embeddedLoginScreen"
            width: 1280
            height: 720
            transformOrigin: Item.TopLeft
            scale: frame.width / width
            enabled: false
            Component.onCompleted: setSource(Qt.resolvedUrl("../items/theme/notch-login/achref-notch/Main.qml"),
                { previewSettings: Qt.binding(() => preview.themeSettings) })
        }

        QQC2.Label {
            anchors.centerIn: parent
            visible: screen.status === Loader.Error
            text: "Preview unavailable"
        }
    }

    RowLayout {
        Layout.fillWidth: true
        QQC2.Label {
            Layout.fillWidth: true
            text: "Sign-in preview"
            color: Kirigami.Theme.disabledTextColor
        }
        QQC2.Button {
            visible: preview.showPlayback
            enabled: screen.status === Loader.Ready
            text: "Play animation"
            icon.name: "media-playback-start"
            onClicked: if (preview.loadedScene?.playPreview) preview.loadedScene.playPreview()
        }
    }
}

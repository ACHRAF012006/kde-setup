pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

ColumnLayout {
    id: demo
    required property bool desktops
    required property var settings
    property real progress: 0
    onSettingsChanged: { animation.stop(); progress = 0 }
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 145
        radius: 8
        color: Kirigami.Theme.alternateBackgroundColor
        clip: true
        Image {
            width: parent.width * 1.4
            height: parent.height
            source: Qt.resolvedUrl("../items/theme/clean-desktop/dark.webp")
            fillMode: Image.PreserveAspectCrop
            opacity: 0.35
            x: demo.desktops && demo.settings.background && demo.settings.slide ? -0.4 * parent.width * demo.progress : 0
        }
        Repeater {
            model: demo.desktops ? 2 : 1
            Rectangle {
                id: windowSample
                required property int index
                width: parent.width * 0.55
                height: 98
                y: 22
                x: parent.width * (0.225 + (demo.desktops && demo.settings.slide ? index - demo.progress : 0))
                scale: demo.desktops ? 1 : 1 - demo.progress
                opacity: demo.desktops ? (demo.settings.slide ? 1 : index ? demo.progress : 1 - demo.progress) : 1 - demo.progress
                radius: 9
                color: Kirigami.Theme.backgroundColor
                border.color: Kirigami.Theme.highlightColor
                Kirigami.Icon {
                    anchors.centerIn: parent
                    width: 38
                    height: 38
                    source: windowSample.index ? "utilities-terminal" : "system-file-manager"
                }
            }
        }
    }
    QQC2.Button {
        objectName: "playMotionSample"
        text: "Play motion sample"
        icon.name: "media-playback-start"
        onClicked: animation.restart()
    }
    SequentialAnimation {
        id: animation
        NumberAnimation { target: demo; property: "progress"; from: 0; to: 1; duration: demo.settings.motion === "calm" ? 150 : 380; easing.type: Easing.InOutCubic }
        PauseAnimation { duration: 450 }
        NumberAnimation { target: demo; property: "progress"; to: 0; duration: demo.settings.motion === "calm" ? 150 : 380; easing.type: Easing.InOutCubic }
    }
}

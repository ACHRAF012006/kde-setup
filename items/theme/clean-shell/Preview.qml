pragma ComponentBehavior: Bound
import QtQuick
import org.kde.ksvg as KSvg
import org.kde.kirigami as Kirigami
import "switcher/contents/ui"

Rectangle {
    width: 824
    height: 420
    color: "#101724"
    KSvg.FrameSvgItem {
        x: 20; y: 20; width: 784; height: 46
        imagePath: styleRoot + "widgets/panel-background.svg"
        Kirigami.Icon { x: 12; y: 10; width: 26; height: 26; source: "start-here-kde" }
        Row {
            x: 58; y: 11; spacing: 4
            Repeater {
                model: ["active", "normal", "hover"]
                KSvg.FrameSvgItem {
                    required property string modelData
                    imagePath: styleRoot + "widgets/pager.svg"
                    prefix: modelData
                    width: 34; height: 24
                }
            }
        }
        Row {
            anchors.centerIn: parent
            spacing: 3
            Repeater {
                model: ["normal", "focus", "minimized", "attention", "hover", "progress"]
                KSvg.FrameSvgItem {
                    required property string modelData
                    required property int index
                    imagePath: styleRoot + "widgets/tasks.svg"
                    prefix: "north-" + modelData
                    width: 43; height: 38
                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 24; height: 24
                        source: ["system-file-manager","utilities-terminal","kate","mail-unread","systemsettings","folder-downloads"][parent.index]
                    }
                }
            }
        }
        Text { anchors.right: parent.right; anchors.rightMargin: 18; anchors.verticalCenter: parent.verticalCenter; color: "#f4f6fa"; text: "Wed 9 Dec    00:25" }
    }
    KSvg.FrameSvgItem {
        x: 20; y: 88; width: 260; height: 304
        imagePath: styleRoot + "dialogs/background.svg"
        Column {
            x: 12; y: 16; spacing: 5
            Repeater {
                model: ["Applications", "Development", "Graphics", "Internet", "Multimedia", "Utilities"]
                KSvg.FrameSvgItem {
                    required property int index
                    required property string modelData
                    width: 236; height: 41
                    imagePath: index === 1 || index === 2 ? styleRoot + "widgets/viewitem.svg" : ""
                    prefix: index === 1 ? "selected" : "hover"
                    Kirigami.Icon {
                        x: 10; y: 9; width: 22; height: 22
                        source: ["applications-all","applications-development","applications-graphics","applications-internet","applications-multimedia","applications-utilities"][parent.index]
                    }
                    Text { x: 44; anchors.verticalCenter: parent.verticalCenter; text: parent.modelData; color: "white" }
                }
            }
        }
    }
    KSvg.FrameSvgItem {
        x: 302; y: 88; width: 502; height: windows.implicitHeight + 28
        imagePath: styleRoot + "dialogs/background.svg"
        WindowList {
            id: windows
            objectName: "windows"
            x: 14; y: 14; width: parent.width - 28
            currentIndex: 1
            model: ListModel {
                ListElement { caption: "Projects — Dolphin"; icon: "system-file-manager"; minimized: false }
                ListElement { caption: "kde-setup — Konsole"; icon: "utilities-terminal"; minimized: false }
                ListElement { caption: "WindowList.qml — Kate"; icon: "kate"; minimized: true }
                ListElement { caption: "Plasma Style — System Settings"; icon: "systemsettings"; minimized: false }
                ListElement { caption: "Downloads — Dolphin"; icon: "folder-downloads"; minimized: false }
            }
        }
    }
}

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

ColumnLayout {
    id: root
    property var images: []
    property var layouts: []
    property bool large: false
    readonly property color imageOutline: Kirigami.Theme.backgroundColor.r + Kirigami.Theme.backgroundColor.g
        + Kirigami.Theme.backgroundColor.b < 1.5 ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.10)
    property int photoIndex: 0
    property int layoutIndex: 0
    readonly property var selectedPhoto: images[photoIndex] || null
    readonly property var selectedLayout: layouts[layoutIndex] || null

    onImagesChanged: photoIndex = 0
    onLayoutsChanged: layoutIndex = 0
    spacing: Kirigami.Units.smallSpacing

    RowLayout {
        Layout.fillWidth: true
        visible: root.images.length > 0
        Kirigami.Heading { text: "Preview"; level: 4; Layout.fillWidth: true }
        QQC2.ComboBox {
            visible: root.images.length > 1
            model: root.images
            textRole: "label"
            currentIndex: root.photoIndex
            onActivated: index => root.photoIndex = index
            Accessible.name: "Preview image"
        }
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(width * 9 / 16, Kirigami.Units.gridUnit * (root.large ? 25 : 17),
            photo.status === Image.Ready ? width * photo.implicitHeight / Math.max(1, photo.implicitWidth) + 2 : Infinity)
        visible: !!root.selectedPhoto
        color: Kirigami.Theme.alternateBackgroundColor
        radius: 12
        clip: true

        Image {
            id: photo
            anchors.fill: parent
            anchors.margins: 1
            source: root.selectedPhoto ? root.selectedPhoto.url : ""
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            sourceSize.width: root.large ? 1920 : 1200
            Accessible.name: root.selectedPhoto ? root.selectedPhoto.label : ""
        }

        QQC2.BusyIndicator { anchors.centerIn: parent; running: photo.status === Image.Loading }
        QQC2.Label { anchors.centerIn: parent; visible: photo.status === Image.Error; text: "Image unavailable" }
        Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            radius: 11
            border.color: root.imageOutline
            color: "transparent"
        }
    }

    RowLayout {
        Layout.fillWidth: true
        visible: root.layouts.length > 0
        Kirigami.Heading { text: "Layout diagram"; level: 4; Layout.fillWidth: true }
        QQC2.ComboBox {
            model: root.layouts
            textRole: "label"
            currentIndex: root.layoutIndex
            onActivated: index => root.layoutIndex = index
            Accessible.name: "Panel preset"
        }
    }

    RowLayout {
        Layout.fillWidth: true
        visible: !!root.selectedLayout
        Repeater {
            model: root.selectedLayout ? root.selectedLayout.screens : []
            delegate: ColumnLayout {
                id: diagram
                required property var modelData
                Layout.fillWidth: true
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: width * 9 / 16
                    color: "#20252b"
                    border.color: "#53606d"
                    radius: 10

                    Rectangle {
                        width: parent.width - (diagram.modelData.floating ? 14 : 2)
                        height: Math.max(6, parent.height * diagram.modelData.height / 720)
                        x: (parent.width - width) / 2
                        y: diagram.modelData.edge === "top" ? x : parent.height - height - x
                        color: "#343f4a"
                        radius: diagram.modelData.floating ? 4 : 1
                        Row {
                            anchors.centerIn: parent
                            spacing: 3
                            Repeater {
                                model: diagram.modelData.widgets.length
                                Rectangle {
                                    width: 4
                                    height: 4
                                    radius: 1
                                    color: index === 0 ? "#3daee9" : "#b9c2cc"
                                    required property int index
                                }
                            }
                        }
                    }
                }
                QQC2.Label {
                    Layout.fillWidth: true
                    text: diagram.modelData.label
                    wrapMode: Text.WordWrap
                }
                QQC2.Label {
                    Layout.fillWidth: true
                    text: diagram.modelData.widgets.join(" · ")
                    visible: text !== ""
                    wrapMode: Text.WordWrap
                    font: Kirigami.Theme.smallFont
                    opacity: 0.8
                }
            }
        }
    }

    QQC2.Label {
        Layout.fillWidth: true
        visible: text !== ""
        text: root.selectedLayout ? root.selectedLayout.description : ""
        wrapMode: Text.WordWrap
    }
}

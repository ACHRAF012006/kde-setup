import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Dialogs
import org.kde.kirigami as Kirigami

Kirigami.FormLayout {
    id: form
    property alias formLayout: form
    property string cfg_VideoUrl: ""
    Controls.Button {
        Kirigami.FormData.label: "Video:"
        text: "Choose MP4…"
        icon.name: "document-open"
        onClicked: picker.open()
    }
    Controls.Label {
        text: decodeURIComponent(form.cfg_VideoUrl.split("/").pop()) || "No video selected"
        elide: Text.ElideMiddle
    }
    FileDialog {
        id: picker
        title: "Select a looping wallpaper"
        nameFilters: ["MP4 videos (*.mp4 *.MP4)"]
        onAccepted: form.cfg_VideoUrl = selectedFile.toString()
    }
}

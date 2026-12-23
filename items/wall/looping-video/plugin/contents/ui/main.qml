import QtQuick
import QtMultimedia
import org.kde.plasma.plasmoid

WallpaperItem {
    id: wallpaper
    Rectangle {
        anchors.fill: parent
        color: "#14181d"
    }
    VideoOutput {
        id: output
        anchors.fill: parent
        fillMode: VideoOutput.PreserveAspectCrop
    }
    MediaPlayer {
        id: player
        readonly property string selected: wallpaper.configuration["VideoUrl"] || ""
        source: selected.startsWith("file:///") ? selected : ""
        videoOutput: output
        loops: MediaPlayer.Infinite
        autoPlay: true
    }
    Text {
        anchors.centerIn: parent
        color: "white"
        visible: !player.source.toString() || player.error !== MediaPlayer.NoError
        text: player.error === MediaPlayer.NoError ? "Choose a video in Wallpaper settings" : "Unable to play video"
    }
}

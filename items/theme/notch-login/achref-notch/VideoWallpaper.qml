import QtQuick
import QtMultimedia

VideoOutput {
    id: output
    property url videoUrl
    readonly property bool ready: player.hasVideo && player.error === MediaPlayer.NoError
    fillMode: VideoOutput.PreserveAspectCrop
    MediaPlayer {
        id: player
        source: output.videoUrl
        videoOutput: output
        loops: MediaPlayer.Infinite
        onSourceChanged: if (source.toString()) play()
    }
}

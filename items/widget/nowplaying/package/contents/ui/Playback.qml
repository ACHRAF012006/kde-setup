import QtQuick
import org.kde.plasma.private.mpris as M

Item {
    M.Mpris2Model { id: players }
    readonly property var player: players.currentPlayer
    readonly property bool playing: !!player && player.playbackStatus === M.PlaybackStatus.Playing
}

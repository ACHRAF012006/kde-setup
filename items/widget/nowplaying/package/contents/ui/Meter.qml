import QtQuick
import org.kde.plasma.private.volume as Audio

Item {
    Audio.VolumeMonitor { id: monitor; target: Audio.Server.defaultSink }
    readonly property real level: monitor.volume
}

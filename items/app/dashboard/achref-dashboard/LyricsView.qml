import QtQuick

// Scrolling lyrics; the current line stays in the middle. Click a line to jump there.
Item {
    id: lv
    property int fontSize: 15

    ListView {
        id: list
        anchors.fill: parent
        visible: Lyrics.status === "ok"
        model: Lyrics.lines
        clip: true
        spacing: 10
        interactive: !Lyrics.synced
        currentIndex: Lyrics.synced ? Math.max(0, Lyrics.current) : -1
        highlightFollowsCurrentItem: true
        highlightRangeMode: Lyrics.synced ? ListView.StrictlyEnforceRange : ListView.NoHighlightRange
        preferredHighlightBegin: height / 2 - 16
        preferredHighlightEnd: height / 2 + 16
        highlightMoveDuration: 450
        highlightMoveVelocity: -1
        boundsBehavior: Flickable.StopAtBounds

        delegate: Txt {
            required property var modelData
            required property int index
            readonly property int dist: Lyrics.synced && Lyrics.current >= 0 ? Math.abs(index - Lyrics.current) : 0
            readonly property bool active: Lyrics.synced && index === Lyrics.current
            width: ListView.view.width
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
            horizontalAlignment: Text.AlignHCenter
            text: modelData.text
            font.pixelSize: active ? lv.fontSize + 3 : lv.fontSize
            font.weight: active ? Font.Bold : Font.Medium
            color: active ? Theme.text : Theme.subtext
            opacity: !Lyrics.synced ? 0.9 : active ? 1 : Math.max(0.25, 0.75 - dist * 0.15)
            Behavior on font.pixelSize { NumberAnimation { duration: 200 } }
            Behavior on opacity { NumberAnimation { duration: 300 } }
            MouseArea {
                anchors.fill: parent
                enabled: Lyrics.synced && Media.player && Media.player.canSeek && Media.length > 0
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: Media.seek(Math.max(0, modelData.t - 0.2) / Media.length)
            }
        }
    }

    Column {
        anchors.centerIn: parent
        visible: Lyrics.status !== "ok"
        spacing: 8
        Icon { anchors.horizontalCenter: parent.horizontalCenter; text: Theme.iLyrics; size: 30; color: Theme.dim }
        Txt {
            anchors.horizontalCenter: parent.horizontalCenter
            color: Theme.dim
            text: Lyrics.status === "loading" ? "Looking for lyrics…"
                : Lyrics.status === "error" ? "Couldn't reach the lyrics service"
                : Lyrics.status === "none" ? "No lyrics found" : "Lyrics show up here"
        }
    }
}

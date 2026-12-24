// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: techonerd
// Frames.qml: one frame of a picture that holds many, in rows. Changing the frame only moves the
// picture behind a clip, so nothing is decoded or uploaded again.

import QtQuick

Item {
    id: frames

    property alias source: sheet.source
    property alias asynchronous: sheet.asynchronous
    readonly property alias status: sheet.status
    property int columns: 4
    property int rows: 4
    property int frame: 0

    clip: true

    Image {
        id: sheet
        width: frames.width * frames.columns
        height: frames.height * frames.rows
        x: -(frames.frame % frames.columns) * frames.width
        y: -Math.floor(frames.frame / frames.columns) * frames.height
        smooth: true
    }
}

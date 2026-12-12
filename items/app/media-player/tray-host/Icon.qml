import QtQuick

// A Nerd Font glyph, optically centred: icon fonts sit glyphs off the middle of their box
// (usually too high), so measure the drawn shape and shift it onto the centre.
Text {
    id: icon
    property real size: 18
    color: Theme.text
    font.family: Theme.mono
    font.pixelSize: size
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter

    FontMetrics { id: fm; font: icon.font }
    TextMetrics { id: tm; font: icon.font; text: icon.text }
    readonly property rect ink: tm.tightBoundingRect
    transform: Translate {
        x: icon.text === "" ? 0 : -Math.round(icon.ink.x + icon.ink.width / 2 - tm.advanceWidth / 2)
        y: icon.text === "" ? 0 : -Math.round(fm.ascent + icon.ink.y + icon.ink.height / 2 - fm.height / 2)
    }
}

.pragma library

var width = 820
var height = 520
var tabs = [
    { key: "dashboard", label: "Dashboard" },
    { key: "media", label: "Media" },
    { key: "performance", label: "Performance" },
    { key: "timer", label: "Timer" }
]
var cards = [
    { key: "profile", label: "Profile", x: 0, y: 0, w: 240, h: 120 },
    { key: "actions", label: "Quick actions", x: 0, y: 130, w: 240, h: 200 },
    { key: "clock", label: "Clock", x: 250, y: 0, w: 300, h: 150 },
    { key: "media", label: "Now playing", x: 250, y: 160, w: 300, h: 170 },
    { key: "calendar", label: "Calendar", x: 560, y: 0, w: 260, h: 330 },
    { key: "weather", label: "Weather", x: 0, y: 340, w: 550, h: 118 },
    { key: "resources", label: "Resources", x: 560, y: 340, w: 260, h: 118 }
]

function geometry(layout, card) {
    return layout[card.key] || card
}

function valid(layout) {
    const boxes = cards.map(card => geometry(layout, card))
    return boxes.every((a, i) =>
        [a.x, a.y, a.w, a.h].every(Number.isInteger)
        && a.x >= 0 && a.y >= 0 && a.w >= 140 && a.h >= 70
        && a.x + a.w <= width && a.y + a.h <= height
        && boxes.slice(i + 1).every(b =>
            a.x + a.w <= b.x || b.x + b.w <= a.x || a.y + a.h <= b.y || b.y + b.h <= a.y))
}

function mirrored() {
    const result = {}
    for (const card of cards)
        result[card.key] = { x: width - card.x - card.w, y: card.y, w: card.w, h: card.h }
    return result
}

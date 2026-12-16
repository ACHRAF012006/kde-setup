import QtQuick

// The outer surface already supplies the blur mask, shadow and thin edge.
Rectangle {
    anchors.fill: parent
    anchors.margins: 1
    radius: Theme.radius - 1
    opacity: Theme.panelOpacity === 1 ? 0 : 1
    gradient: Gradient {
        GradientStop { position: 0; color: Theme.dark ? "#12ffffff" : "#46ffffff" }
        GradientStop { position: 0.35; color: "#00ffffff" }
        GradientStop { position: 1; color: Theme.dark ? "#05000000" : "#07152840" }
    }
}

import QtQuick
import QtQuick.Shapes

// Inward curve joining the notch to the screen edge, like a laptop notch.
Shape {
    id: ear
    property int size: 10
    property bool mirrored: false
    property bool hidden: false
    property real reveal: 1
    property real openOpacity: hidden ? 0 : 1

    width: size
    height: size
    y: (reveal - 1) * size
    opacity: openOpacity * reveal
    visible: opacity > 0
    Behavior on openOpacity { NumberAnimation { duration: Theme.duration(ear.hidden ? 90 : 300) } }
    preferredRendererType: Shape.CurveRenderer
    transform: Scale { xScale: ear.mirrored ? -1 : 1; origin.x: ear.size / 2 }

    ShapePath {
        strokeWidth: 0
        strokeColor: "transparent"
        fillColor: Theme.island
        // the corner between the screen edge (top) and the notch (right), cut by a concave arc
        startX: 0; startY: 0
        PathLine { x: ear.size; y: 0 }
        PathLine { x: ear.size; y: ear.size }
        PathArc { x: 0; y: 0; radiusX: ear.size; radiusY: ear.size; direction: PathArc.Counterclockwise }
    }
}

import QtQuick
import qs.theme

// The body of the notch: a floating dark shape whose corners follow what is in it.
// `ink` (0..1) is how far it has gone from see-through to solid.
Item {
    id: root

    property real ink: 0
    property real bottomRadius: Theme.bar.radius
    property real topRadius: Theme.bar.radius
    readonly property color fill: Qt.alpha(Colors.surface, 0.87 + 0.13 * Math.max(0, Math.min(1, ink)))
    readonly property alias bgHovered: over.hovered
    default property alias inside: inner.data

    Rectangle {
        anchors.fill: parent
        topLeftRadius: root.topRadius; topRightRadius: root.topRadius
        bottomLeftRadius: root.bottomRadius; bottomRightRadius: root.bottomRadius
        color: root.fill
        border { width: 1; color: Qt.rgba(1, 1, 1, 0.09) }
        HoverHandler { id: over }
    }
    Item { id: inner; anchors.fill: parent }
}

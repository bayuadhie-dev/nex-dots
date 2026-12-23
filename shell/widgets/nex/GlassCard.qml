import QtQuick
import QtQuick.Effects
import qs.theme

// The slate-glass surface every popup sits on, with its soft drop shadow.
Item {
    id: root

    property real radius: Ink.cardRadius
    property color fill: Ink.glassStrong
    property bool shadow: true
    property bool dots: true                 // the faint dot-matrix pattern (dot-pixel style)
    default property alias content: inner.data

    RectangularShadow {
        anchors.fill: bg
        visible: root.shadow
        radius: bg.radius
        blur: 28
        offset.y: 6
        color: Qt.rgba(0, 0, 0, 0.30)
    }

    Rectangle {
        id: bg
        anchors.fill: parent
        radius: root.radius
        color: root.fill
        border.width: 1
        border.color: Ink.stroke
    }

    DotGrid {
        anchors.fill: bg
        visible: root.dots
        radius: bg.radius
    }

    Item {
        id: inner
        anchors.fill: parent
    }
}

import QtQuick
import qs.theme

// Round icon button: transparent until hovered.
Rectangle {
    id: root

    property string icon: ""
    property real iconSize: 20
    property bool filled: false
    property bool active: false
    property color tint: Ink.text
    property color base: "transparent"
    signal clicked(var mouse)

    implicitWidth: 36
    implicitHeight: 36
    radius: 8                      // dot-pixel: square-ish, not round
    color: active ? Ink.accent : mouse.pressed ? Ink.glassPress : mouse.containsMouse ? Ink.glassHover : base
    Behavior on color { ColorAnimation { duration: Ink.fast } }

    LIcon {
        anchors.centerIn: parent
        name: root.icon
        size: root.iconSize
        filled: root.filled || root.active
        color: root.active ? Ink.textOnAccent : root.tint
        scale: mouse.pressed ? 0.88 : 1
        Behavior on scale { NumberAnimation { duration: Ink.fast } }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor
        onClicked: m => root.clicked(m)
    }
}

import QtQuick
import qs.services
import qs.theme

// Small Control Center tile: a square key with a thin icon and its name in mono under it.
// Hovering shows the state ("Performance", "Muted") in place of the name.
Item {
    id: t
    required property var cc            // the ControlCenter: it knows each tile's icon, name, state, action
    property string key: ""
    readonly property bool on: t.cc.tileOn(key)
    readonly property bool hovered: area.containsMouse
    height: t.cc.tileH

    Rectangle {
        id: key
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(parent.width, 56)
        height: width
        radius: 10
        color: t.on ? (t.hovered ? Ink.accentHi : Ink.accent) : (t.hovered ? Ink.tint(0.15) : Ink.field)
        border.width: t.on ? 0 : 1
        border.color: Ink.stroke
        Behavior on color { ColorAnimation { duration: Ink.fast } }
        scale: area.pressed ? 0.94 : 1
        Behavior on scale { NumberAnimation { duration: Ink.fast } }

        LIcon {
            anchors.centerIn: parent
            name: t.cc.tileIcon(t.key)
            size: 22
            filled: t.on
            color: t.on ? Ink.textOnAccent : Ink.text
        }
        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: t.cc.tileClick(t.key)
            onPressAndHold: t.cc.tileHold(t.key)
        }
    }

    Item {
        anchors.top: key.bottom
        anchors.topMargin: 6
        anchors.horizontalCenter: parent.horizontalCenter
        width: parent.width
        height: 14
        LLabel {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: t.cc.tileShort(t.key)
            elide: Text.ElideRight
            font.pixelSize: 9
            font.letterSpacing: 0.8
            color: t.on ? Ink.text : Ink.textDim
            opacity: t.hovered && t.cc.tileSubtitle(t.key) !== "" ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: Ink.fast } }
        }
        LLabel {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: t.cc.tileSubtitle(t.key)
            elide: Text.ElideRight
            font.pixelSize: 9
            font.letterSpacing: 0.8
            color: Ink.text
            opacity: t.hovered && text !== "" ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Ink.fast } }
        }
    }
}

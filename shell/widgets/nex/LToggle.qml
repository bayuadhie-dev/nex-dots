import QtQuick
import qs.theme

// Control-center tile: blue when on, frosted when off.
Rectangle {
    id: root

    property string icon: ""
    property string title: ""
    property string subtitle: ""
    property bool on: false
    property bool more: false        // shows a › on the right that opens a page
    signal clicked()
    signal held()
    signal moreClicked()

    implicitHeight: 62
    radius: 10
    color: on ? Ink.accent : mouse.containsMouse ? Ink.tint(0.13) : Ink.field
    Behavior on color { ColorAnimation { duration: Ink.medium } }
    scale: mouse.pressed ? 0.97 : 1
    Behavior on scale { NumberAnimation { duration: Ink.fast } }

    Rectangle {
        id: badge
        width: 34; height: 34; radius: 10
        anchors.left: parent.left
        anchors.leftMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        color: root.on ? Qt.rgba(Ink.textOnAccent.r, Ink.textOnAccent.g, Ink.textOnAccent.b, 0.22) : Ink.tint(0.10)
        LIcon { anchors.centerIn: parent; name: root.icon; size: 19; filled: root.on; color: root.on ? Ink.textOnAccent : Ink.text }
    }

    Column {
        anchors.left: badge.right
        anchors.leftMargin: 10
        anchors.right: parent.right
        anchors.rightMargin: root.more ? 44 : 10
        anchors.verticalCenter: parent.verticalCenter
        spacing: 1
        LText { width: parent.width; text: root.title; font.weight: Font.DemiBold; font.pixelSize: 13; color: root.on ? Ink.textOnAccent : Ink.text }
        LText {
            width: parent.width
            text: root.subtitle
            visible: text !== ""
            font.pixelSize: 12
            color: root.on ? Qt.rgba(Ink.textOnAccent.r, Ink.textOnAccent.g, Ink.textOnAccent.b, 0.82) : Ink.textDim
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
        onPressAndHold: root.held()
    }

    // the ›: its own hit area, divided from the rest of the tile by a thin line
    Rectangle {
        visible: root.more
        anchors.right: parent.right
        anchors.rightMargin: 38
        anchors.verticalCenter: parent.verticalCenter
        width: 1; height: 26
        color: root.on ? Qt.rgba(Ink.textOnAccent.r, Ink.textOnAccent.g, Ink.textOnAccent.b, 0.3) : Ink.stroke
    }
    Rectangle {
        visible: root.more
        anchors.right: parent.right
        anchors.rightMargin: 4
        anchors.verticalCenter: parent.verticalCenter
        width: 32; height: 44; radius: 8
        color: moreMouse.containsMouse ? (root.on ? Qt.rgba(Ink.textOnAccent.r, Ink.textOnAccent.g, Ink.textOnAccent.b, 0.18) : Ink.tint(0.12)) : "transparent"
        Behavior on color { ColorAnimation { duration: Ink.fast } }
        LIcon {
            anchors.centerIn: parent
            name: "chevron_right"; size: 20
            color: root.on ? Ink.textOnAccent : Ink.text
            x: moreMouse.containsMouse ? 2 : 0
        }
        MouseArea {
            id: moreMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.moreClicked()
        }
    }
}

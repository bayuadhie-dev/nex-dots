import QtQuick
import qs.services
import qs.theme

// Big Control Center tile (Wi-Fi, Bluetooth): a square-cornered block with a dot-matrix
// icon, the name as a mono label and the network / device underneath.
// Click switches it; the ↗ corner (or a long press) opens its page.
Rectangle {
    id: t
    required property var cc
    property string key: ""
    readonly property bool on: cc.tileOn(key)
    readonly property bool more: (key === "wifi" && Wifi.available) || (key === "bluetooth" && BluetoothStatus.available)

    height: 96
    radius: 12
    color: on ? (main.containsMouse ? Ink.accentHi : Ink.accent) : (main.containsMouse ? Ink.tint(0.12) : Ink.field)
    border.width: on ? 0 : 1
    border.color: Ink.stroke
    scale: main.pressed ? 0.97 : 1
    Behavior on color { ColorAnimation { duration: Ink.fast } }
    Behavior on scale { NumberAnimation { duration: Ink.fast } }
    readonly property color ink: on ? Ink.textOnAccent : Ink.text

    MouseArea {
        id: main
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: t.cc.tileClick(t.key)
        onPressAndHold: if (t.more) t.cc.page = t.key
    }

    LIcon {
        x: 12; y: 10
        width: 32; height: 32
        name: t.cc.tileIcon(t.key)
        size: 30
        color: t.ink
    }

    // open the page
    Rectangle {
        visible: t.more
        anchors.right: parent.right; anchors.top: parent.top
        anchors.margins: 8
        width: 30; height: 30; radius: 7
        color: side.containsMouse ? (t.on ? Qt.rgba(0, 0, 0, 0.10) : Ink.tint(0.12)) : "transparent"
        LIcon {
            anchors.centerIn: parent
            name: "arrow_outward"; size: 18
            color: t.ink
        }
        MouseArea {
            id: side
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: t.cc.page = t.key
        }
    }

    Column {
        anchors.left: parent.left; anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 12
        spacing: 2
        LLabel {
            text: t.cc.tileTitle(t.key)
            color: t.on ? Qt.rgba(t.ink.r, t.ink.g, t.ink.b, 0.6) : Ink.textDim
        }
        LText {
            width: parent.width
            text: t.cc.tileSubtitle(t.key)
            elide: Text.ElideRight
            font.pixelSize: 15
            font.weight: Font.Medium
            color: t.ink
        }
    }
}

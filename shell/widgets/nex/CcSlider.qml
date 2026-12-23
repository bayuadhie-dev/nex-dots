import QtQuick
import qs.theme

// Control Center slider: thin track with a knob, the icon (click to mute) on the left,
// the value on the right.
Item {
    id: sl
    property real value: 0
    property string icon: ""
    signal moved(real value)
    signal iconClicked()
    implicitHeight: 36

    LButton {
        id: glyph
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        icon: sl.icon
        iconSize: 19
        onClicked: sl.iconClicked()
    }
    Item {
        id: track
        anchors.left: glyph.right
        anchors.leftMargin: 10
        anchors.right: num.left
        anchors.rightMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        height: 22
        readonly property real v: Math.max(0, Math.min(1, sl.value))
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width; height: 4; radius: 2
            color: Ink.tint(0.18)
        }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: knob.x + knob.width / 2; height: 4; radius: 2
            color: Ink.accent
        }
        Rectangle {
            id: knob
            width: 18; height: 18; radius: 6
            anchors.verticalCenter: parent.verticalCenter
            x: track.v * (track.width - width)
            Behavior on x { enabled: !area.pressed; NumberAnimation { duration: Ink.medium; easing.type: Easing.OutCubic } }
            color: Ink.glassStrong
            border.width: 4
            border.color: Ink.accent
            scale: area.pressed ? 1.15 : area.containsMouse ? 1.08 : 1
            Behavior on scale { NumberAnimation { duration: Ink.fast } }
        }
        MouseArea {
            id: area
            anchors.fill: parent
            anchors.topMargin: -8
            anchors.bottomMargin: -8
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            function set(x) { sl.moved(Math.max(0, Math.min(1, (x - knob.width / 2) / (track.width - knob.width)))); }
            onPressed: m => set(m.x)
            onPositionChanged: m => { if (pressed) set(m.x); }
        }
    }
    LText {
        id: num
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: 34
        horizontalAlignment: Text.AlignRight
        text: Math.round(track.v * 100)
        font.family: Ink.mono
        color: Ink.textDim
        font.pixelSize: Ink.small
        font.weight: Font.Medium
    }
    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: e => sl.moved(Math.max(0, Math.min(1, sl.value + (e.angleDelta.y > 0 ? 0.05 : -0.05))))
    }
}

import QtQuick
import qs.theme

// Thick pill slider with the icon riding inside the fill.
Item {
    id: root

    property real value: 0
    property string icon: ""
    property string label: ""
    signal moved(real value)
    signal iconClicked()

    implicitHeight: 40
    implicitWidth: 300

    Rectangle {
        id: track
        anchors.fill: parent
        radius: height / 2
        color: Ink.field
        clip: true

        Rectangle {
            width: Math.max(track.height, track.width * Math.max(0, Math.min(1, root.value)))
            height: parent.height
            radius: height / 2
            color: Ink.text
            Behavior on width { enabled: !drag.pressed; NumberAnimation { duration: Ink.medium; easing.type: Easing.BezierSpline; easing.bezierCurve: Ink.glide } }
        }
    }

    LIcon {
        id: glyph
        anchors.left: parent.left
        anchors.leftMargin: 11
        anchors.verticalCenter: parent.verticalCenter
        name: root.icon
        size: 19
        filled: true
        color: Ink.textInverse
    }

    LText {
        anchors.right: parent.right
        anchors.rightMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        text: root.label !== "" ? root.label : Math.round(root.value * 100) + "%"
        color: root.value > 0.86 ? Ink.textInverse : Ink.textDim
        font.pixelSize: Ink.small
        font.weight: Font.Medium
    }

    MouseArea {
        id: drag
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        function set(x) { root.moved(Math.max(0, Math.min(1, x / width))); }
        onPressed: m => {
            if (m.x < glyph.x + glyph.width + 6) { root.iconClicked(); return; }
            set(m.x);
        }
        onPositionChanged: m => { if (pressed && m.x >= glyph.x + glyph.width + 6) set(m.x); }
    }

    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: e => root.moved(Math.max(0, Math.min(1, root.value + (e.angleDelta.y > 0 ? 0.05 : -0.05))))
    }
}

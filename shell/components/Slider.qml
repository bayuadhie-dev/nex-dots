import QtQuick
import qs.theme

// A line to drag, 0..1. `value` may stay bound to its source: dragging only reports.
Item {
    id: root

    property real value: 0
    property real trackHeight: 6
    property bool animated: true
    readonly property alias pressed: area.pressed
    signal moved()

    implicitWidth: 120
    implicitHeight: 22

    property real at: value
    Behavior on at { enabled: root.animated && !area.pressed; NumberAnimation { duration: Theme.anim.medium; easing.type: Easing.OutCubic } }

    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width; height: root.trackHeight; radius: height / 2
        color: Colors.surfaceContainerHighest
        Rectangle { width: Math.max(height, root.at * parent.width); height: parent.height; radius: height / 2; color: Colors.primary }
    }
    Rectangle {
        property real d: area.pressed ? 16 : area.containsMouse ? 14 : 10
        width: d; height: d; radius: d / 2
        x: root.at * root.width - d / 2
        anchors.verticalCenter: parent.verticalCenter
        color: Colors.primary
        Behavior on d { NumberAnimation { duration: Theme.anim.fast } }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        preventStealing: true
        cursorShape: Qt.PointingHandCursor
        function go(x) { root.value = Math.max(0, Math.min(1, x / width)); root.moved(); }
        onPressed: m => go(m.x)
        onPositionChanged: m => { if (pressed) go(m.x); }
        onWheel: w => { root.value = Math.max(0, Math.min(1, root.value + (w.angleDelta.y > 0 ? 0.04 : -0.04))); root.moved(); }
    }
}

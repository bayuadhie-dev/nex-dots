import QtQuick
import qs.theme
import qs.widgets.nex

// Play and pause. Square while it runs, round while it waits.
Rectangle {
    id: root

    property bool playing: false
    property real size: 46
    property real iconSize: 24
    property color iconColor: Colors.textOnPrimary
    signal clicked()

    implicitWidth: size
    implicitHeight: size
    color: Colors.primary
    radius: playing ? size * 0.26 : size / 2
    scale: press.pressed ? 0.93 : 1
    Behavior on radius { NumberAnimation { duration: Theme.anim.medium; easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: Theme.anim.fast } }

    LIcon { anchors.centerIn: parent; name: root.playing ? "pause" : "play_arrow"; size: root.iconSize; filled: true; color: root.iconColor }
    HoverHandler { cursorShape: Qt.PointingHandCursor }
    TapHandler { id: press; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.clicked() }
}

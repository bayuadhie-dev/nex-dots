import QtQuick
import qs.theme
import qs.widgets.nex

// An icon to press, in the notch's greys
Item {
    id: root

    property string icon: ""
    signal clicked()

    implicitWidth: Theme.button.size
    implicitHeight: Theme.button.size
    opacity: enabled ? 1 : 0.35

    Rectangle {
        anchors.fill: parent
        radius: Math.min(width, height) * 0.28
        color: Colors.surfaceContainerHighest
        opacity: press.pressed ? 1 : over.hovered ? 0.7 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.anim.fast } }
    }
    LIcon { anchors.centerIn: parent; name: root.icon; size: Math.min(Theme.button.iconSize, root.height * 0.62); color: Colors.textOnSurface }

    HoverHandler { id: over; cursorShape: Qt.PointingHandCursor }
    TapHandler { id: press; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.clicked() }
}

import QtQuick
import qs.theme
import qs.widgets.nex

// A few words of which one is chosen; the mark slides to it
Rectangle {
    id: root

    property var options: []
    property int currentIndex: 0
    property bool dark: true                    // in the notch; the settings follow the shell
    signal selected(int index)

    implicitWidth: options.length * 88
    implicitHeight: 34
    radius: Ink.pillRadius
    color: dark ? Colors.surfaceContainer : Ink.field
    opacity: enabled ? 1 : 0.45
    readonly property real step: (width - 6) / Math.max(1, options.length)

    Rectangle {
        visible: root.currentIndex >= 0
        x: 3 + root.currentIndex * root.step; y: 3
        width: root.step; height: parent.height - 6; radius: root.radius - 2
        color: root.dark ? Colors.primary : Ink.text
        Behavior on x { NumberAnimation { duration: Ink.medium; easing.type: Easing.OutCubic } }
    }
    Repeater {
        model: root.options
        Item {
            id: cell
            required property var modelData
            required property int index
            x: 3 + index * root.step; width: root.step; height: root.height
            LText {
                anchors.centerIn: parent
                width: Math.min(implicitWidth, parent.width - 8)
                text: cell.modelData
                elide: Text.ElideRight
                font.pixelSize: 12
                color: cell.index === root.currentIndex ? (root.dark ? Colors.textOnPrimary : Ink.textInverse) : root.dark ? Colors.textOnSurfaceVariant : Ink.textDim
            }
            HoverHandler { cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: root.selected(cell.index) }
        }
    }
}

import QtQuick
import qs.theme
import qs.widgets.nex

// A button that says what it does; `filled` for the one that is probably wanted
Rectangle {
    id: root

    property string text: ""
    property bool filled: false
    property bool dark: true
    readonly property color ink: dark ? Colors.textOnSurface : Ink.text
    signal clicked()

    implicitWidth: word.implicitWidth + 28
    implicitHeight: 34
    radius: Ink.pillRadius
    color: filled ? ink : Qt.alpha(ink, over.hovered ? 0.16 : 0.08)
    opacity: enabled ? (filled && over.hovered ? 0.88 : 1) : 0.4

    LText { id: word; anchors.centerIn: parent; text: root.text; font.pixelSize: 13; font.weight: Font.Medium; color: root.filled ? (root.dark ? Colors.textOnPrimary : Ink.textInverse) : root.ink }
    HoverHandler { id: over; cursorShape: Qt.PointingHandCursor }
    TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.clicked() }
}

import QtQuick
import qs.services
import qs.theme

// An app's icon in the dot-pixel style: a thin monochrome line glyph on a dark square key
// (see services/AppGlyph.qml for which glyph each app gets).
// Big sizes (≥ 44) draw the glyph as a dot matrix, like LIcon does.
Rectangle {
    id: root
    property var entry: null          // a DesktopEntry, or…
    property string glyph: AppGlyph.forEntry(entry)
    property real size: 44
    property bool plain: false        // glyph only, no key behind it

    implicitWidth: size
    implicitHeight: size
    width: size
    height: size
    radius: Math.round(size * 0.24)
    color: plain ? "transparent" : Ink.tint(0.07)
    border.width: plain ? 0 : 1
    border.color: Ink.stroke

    LIcon {
        anchors.centerIn: parent
        name: root.glyph
        size: Math.round(root.size * (root.plain ? 0.9 : 0.54))
        dots: false
        color: Ink.text
    }
}

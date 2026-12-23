import QtQuick
import Quickshell
import qs.theme

// Icon glyph in the dot-pixel style.
//  - Small icons: Material Symbols Sharp, thin (wght 200) and never filled — geometric line icons.
//    `filled` only makes the line a little heavier (it marks the "on" state).
//  - Big icons (dots, default from 26 px): drawn solid, then broken into a dot matrix by
//    shaders/dotmask.frag — one round dot per cell, sized by how much of the cell is covered.
Text {
    id: icon
    property string name: ""
    property real size: 20
    property bool filled: false
    property bool dots: size >= 26

    text: name
    color: Ink.text
    font.family: Ink.icons
    font.pixelSize: size
    font.variableAxes: dots
        ? ({ "FILL": 1, "wght": 500, "opsz": 40 })
        : ({ "FILL": 0, "wght": filled ? 400 : 200, "opsz": size >= 24 ? 24 : 20 })
    verticalAlignment: Text.AlignVCenter
    horizontalAlignment: Text.AlignHCenter
    renderType: Text.CurveRendering   // grayscale AA (no colour fringes on thin lines)

    layer.enabled: dots
    layer.smooth: true
    layer.effect: ShaderEffect {
        property size size: Qt.size(icon.width, icon.height)
        property real cell: Math.max(2.6, icon.size / 10)
        property color ink: icon.color
        fragmentShader: Quickshell.shellDir + "/shaders/dotmask.frag.qsb"
    }
}

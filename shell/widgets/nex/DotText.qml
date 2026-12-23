import QtQuick
import qs.theme

// Dot-matrix text (Doto): clocks, big numbers and titles. Below ~18 px the dots turn to
// mush, so small labels use Ink.mono instead.
Text {
    property real weight: 800        // Doto's wght axis, 100–900
    property real round: 100         // ROND axis: 0 square dots, 100 round dots
    color: Ink.text
    font.family: Ink.dot
    font.pixelSize: 24
    font.variableAxes: ({ "wght": weight, "ROND": round })
    font.letterSpacing: 1
    verticalAlignment: Text.AlignVCenter
    // grayscale AA: subpixel rendering tinted the dots blue/orange at their edges
    renderType: Text.CurveRendering
}

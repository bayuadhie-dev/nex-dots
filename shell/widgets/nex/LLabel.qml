import QtQuick
import qs.theme

// Small uppercase mono label (section headers, captions) — the dot-pixel typographic accent.
Text {
    color: Ink.textDim
    font.family: Ink.mono
    font.pixelSize: 11
    font.letterSpacing: 1.4
    font.capitalization: Font.AllUppercase
    elide: Text.ElideRight
    verticalAlignment: Text.AlignVCenter
}

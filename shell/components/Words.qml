import QtQuick
import qs.theme

// Text the way the notch writes it: full tone and body size, unless told otherwise.
Text {
    property bool quiet: false       // the smaller, dimmer second line
    color: quiet ? Colors.textOnSurfaceVariant : Colors.textOnSurface
    font { family: Theme.font.family; pixelSize: quiet ? Theme.font.small : Theme.font.normal }
}

import QtQuick
import qs.theme

// Small icon+value pair, used to pack several readouts into one bar pill
// (e.g. the LeftIsland system pill: CPU/RAM/GPU/temp side by side).
Row {
    id: root

    property string icon: ""
    property string value: ""
    property bool active: false
    // Fixed so a digit-count change (9% -> 15%) doesn't reflow the whole
    // pill's width while the user is pointing at it (was causing hover to
    // drop mid-click, closing the popup it had just opened).
    property int valueWidth: 30
    property int iconSize: Theme.font.normal
    property int valueSize: Theme.font.small
    // Muted by default (used for secondary details packed into a pill, e.g.
    // the system pill's CPU/RAM/GPU breakdown). Set false for a standalone
    // readout that should read with the same weight as a pill's main icon.
    property bool muted: true

    spacing: 4

    Text {
        text: root.icon
        font.family: Theme.font.icons
        font.pixelSize: root.iconSize
        color: root.active ? Colors.textOnPrimaryContainer : root.muted ? Colors.textOnSurfaceVariant : Colors.textOnSurface
    }

    Text {
        width: root.valueWidth
        text: root.value
        font.family: Theme.font.family
        font.pixelSize: root.valueSize
        font.weight: Font.DemiBold
        color: root.active ? Colors.textOnPrimaryContainer : Colors.textOnSurface
    }
}

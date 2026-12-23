import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.theme

// One popup card in its own small, blurred layer. Hyprland re-blurs a layer's
// whole box every frame, so a card living in a full-screen layer made every
// open/close animation re-blur the entire screen (and stutter). Here the box is
// just the card plus room for its shadow and rise. Clicks outside the card fall
// through (mask) to PopupsView' full-screen, unblurred catcher, which closes it.
//
//   align: "right"  bottom-right, above the taskbar (Control Center, calendar…)
//          "left"   bottom-left, above the taskbar (calendar: the clock sits on the left)
//          "bottom" bottom-centre, above the taskbar (clipboard)
//          "center" middle of the screen (Send to Claude)
//          "anchor" above the taskbar, centred on anchorX (a taskbar app's menu)
PanelWindow {
    id: w

    property bool open: false
    property bool wantsKeys: false
    property string align: "right"
    property real anchorX: 0
    property real cardWidth: 300
    property real cardHeight: 200
    property real rise: 14
    property real pad: 40                       // shadow + rise room
    readonly property real gapBottom: Ink.reserve + 2
    readonly property real gapRight: Ink.barMargin
    default property alias content: pop.data

    property bool held: false
    onOpenChanged: if (open) { hold.stop(); held = true; } else hold.restart()
    Timer { id: hold; interval: Ink.leave + 80; onTriggered: w.held = false }

    visible: open || held
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    anchors {
        bottom: w.align !== "center"
        right: w.align === "right"
        left: w.align === "anchor" || w.align === "left"
    }
    margins.left: w.align === "anchor" ? Math.max(0, Math.min((screen?.width ?? 1920) - implicitWidth, w.anchorX - w.cardWidth / 2 - w.pad)) : 0
    implicitWidth: cardWidth + pad + (align === "right" || align === "left" ? gapRight : pad)
    implicitHeight: cardHeight + pad + (align === "center" ? pad : gapBottom)

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell:nex-popup"
    WlrLayershell.keyboardFocus: open && wantsKeys ? WlrKeyboardFocus.Exclusive
        : open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    // The clickable area is the card. Bound to its geometry, not `item: pop`: that region
    // did not follow the card when it grew after opening (the Notification Center does,
    // as its list loads), so clicks on its header fell through to the catcher behind,
    // which closed it ("Clear all" seemed dead).
    mask: Region { x: pop.x; y: pop.y; width: pop.width; height: pop.height }

    LPop {
        id: pop
        open: w.open
        rise: w.rise
        x: w.align === "left" ? w.gapRight : w.pad
        y: w.pad
        width: w.cardWidth
        height: w.cardHeight
        transformOrigin: w.align === "right" ? Item.BottomRight : w.align === "left" ? Item.BottomLeft : w.align === "bottom" ? Item.Bottom : Item.Center
    }
}

import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.services
import qs.theme

// Toasts stack in the bottom-right corner, newest closest to the taskbar,
// on whichever screen has focus.
PanelWindow {
    id: win

    readonly property var keys: Notifications.shown.slice(0, 4).reverse()

    screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
    visible: Notifications.shown.length > 0 && !Lock.wanted
    anchors { bottom: true; right: true }
    margins.bottom: Ink.reserve - 4
    margins.right: Ink.barMargin - 8
    implicitWidth: 384 + 24
    implicitHeight: Math.max(1, column.implicitHeight + 24)
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell:nex-toast"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Column {
        id: column
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 4
        anchors.right: parent.right
        anchors.rightMargin: 8
        spacing: 0

        Repeater {
            model: ScriptModel { values: win.keys }
            ToastCard {}
        }
    }
}

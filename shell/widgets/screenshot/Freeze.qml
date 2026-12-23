import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services

// A still of every monitor, laid over it while the area of a screenshot is chosen
Variants {
    model: Screenshot.freezing ? Quickshell.screens : []

    PanelWindow {
        id: win
        required property ShellScreen modelData
        screen: modelData
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell:freeze"

        ScreencopyView {
            anchors.fill: parent
            captureSource: win.modelData
            onHasContentChanged: if (hasContent) Screenshot.markFrozen()
        }
    }
}

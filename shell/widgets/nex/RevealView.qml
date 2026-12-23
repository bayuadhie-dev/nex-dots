import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services

// After unlocking, the lock screen ends on black; this veil then lifts so the
// desktop fades up out of the dark.
Variants {
    model: Quickshell.screens

    PanelWindow {
        id: win
        required property ShellScreen modelData
        property real veil: 0

        screen: modelData
        visible: veil > 0.001
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        mask: Region {}
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell:nex-reveal"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        Connections {
            target: Lock
            function onWantedChanged() {
                if (Lock.wanted) { fade.stop(); win.veil = 1; }
                else fade.restart();
            }
        }

        SequentialAnimation {
            id: fade
            PauseAnimation { duration: 60 }
            NumberAnimation { target: win; property: "veil"; from: 1; to: 0; duration: 750; easing.type: Easing.InOutCubic }
        }

        Rectangle {
            anchors.fill: parent
            color: "black"
            opacity: win.veil
        }
    }
}

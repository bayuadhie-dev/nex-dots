import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.services
import qs.theme
import qs.widgets.bar.notch

// The notch, on its own, top centre.
// Plus "Screen Muncher": drop files on it and the pill gets eaten away,
// bite by bite, then it grows back.
Variants {
    model: Quickshell.screens

    PanelWindow {
        id: win

        required property ShellScreen modelData
        readonly property bool here: GlobalStates.isOn(modelData?.name ?? "")
        readonly property bool typing: (GlobalStates.assistantOpen && here) || GlobalStates.notchFocus

        screen: modelData
        visible: Settings.notch.enabled
        // only as wide as the open notch needs: the whole box is blended again on every redraw
        anchors { top: true }
        implicitWidth: Math.min(modelData?.width ?? 1920, Theme.notch.expandedWidth + 240)
        // Tall enough for the biggest notch panel + the muncher's crumbs.
        // Not full screen: this layer is blurred, and Hyprland re-blurs its whole
        // box every frame (a full-screen box cost ~25 % of the GPU).
        // While the notch is only the pill, just a strip: every raindrop on the pill makes Hyprland
        // blend the whole box of this layer again.
        readonly property bool busy: notch.opening || notch.dragging || munching || typing || notch.height > Theme.bar.height + 2
        property bool tall: true
        onBusyChanged: if (busy) { slim.stop(); tall = true; } else slim.restart()
        Timer { id: slim; interval: 700; running: true; onTriggered: win.tall = win.busy }
        implicitHeight: Math.min(modelData?.height ?? 800, tall ? 700 : 130)
        exclusiveZone: Theme.bar.zone
        color: "transparent"

        // Its own namespace, outside every blur rule: the pill is ~86 % opaque so blur
        // behind it barely shows, yet re-blurring this layer cost ~35 % of the GPU.
        WlrLayershell.namespace: "quickshell:nex-notch"
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: typing ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

        mask: Region { item: notch }

        Shortcut {
            sequence: "Escape"
            enabled: win.typing
            onActivated: GlobalStates.closePopups()
        }

        // ── Screen Muncher ─────────────────────────────────────────────
        // eaten: 0 = whole pill, 1 = all gone. The bite line runs right → left.
        property real eaten: 0
        property bool munching: false
        readonly property real biteX: notch.width * (1 - eaten)

        function munch() {
            if (munching || notch.expanded) return;
            munching = true;
            Look.munching = true;
            munchAnim.restart();
        }

        Connections {
            target: notch
            function onJustAddedChanged() { if (notch.justAdded > 0 && win.here) win.munch(); }
        }
        IpcHandler {
            target: "munch"
            function start(): void { win.munch(); }
        }

        SequentialAnimation {
            id: munchAnim
            // eat the pill from right to left
            NumberAnimation { target: win; property: "eaten"; from: 0; to: 1; duration: 2600; easing.type: Easing.Linear }
            PauseAnimation { duration: 1300 }
            // the pill grows back
            NumberAnimation { target: win; property: "eaten"; to: 0; duration: 650; easing.type: Easing.OutBack; easing.overshoot: 1.4 }
            ScriptAction { script: { win.munching = false; Look.munching = false; } }
        }

        Item {
            id: notchWrap
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: Theme.bar.floatMargin
            width: notch.width
            height: notch.height

            NotchIsland {
                id: notch
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
            }

            // Everything right of the bite line is gone, with a scalloped (bitten) edge
            layer.enabled: win.munching
            layer.effect: MultiEffect {
                maskEnabled: true
                maskInverted: true
                maskSource: biteMask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 0.08
            }
        }

        Item {
            id: biteMask
            visible: false
            layer.enabled: true
            x: notchWrap.x; y: notchWrap.y
            width: notchWrap.width
            height: notchWrap.height
            Rectangle {
                x: win.biteX
                width: Math.max(0, parent.width - win.biteX) + 2
                height: parent.height
                color: "black"
            }
            // three round bites along the edge, wobbling as he chews
            Repeater {
                model: 3
                Rectangle {
                    required property int index
                    readonly property real r: biteMask.height * 0.34
                    width: r * 2; height: r * 2; radius: r
                    x: win.biteX - r * (0.9 + 0.25 * Math.sin(win.eaten * 40 + index))
                    y: biteMask.height * (index + 0.5) / 3 - r
                    color: "black"
                    visible: win.eaten > 0.01 && win.eaten < 0.995
                }
            }
        }

        // Crumbs flying off the bite line
        Repeater {
            model: win.munching && win.eaten < 0.99 ? 10 : 0
            Rectangle {
                id: crumb
                required property int index
                width: 4 + (index % 3) * 2; height: width; radius: index % 2 ? width / 2 : 1
                color: Ink.dark ? Qt.rgba(0.3, 0.33, 0.38, 1) : Qt.rgba(0.9, 0.92, 0.95, 1)
                border.width: 1
                border.color: Ink.stroke
                property real t: 0
                property real vx: (Math.random() - 0.3) * 90
                property real vy: -40 - Math.random() * 60
                x: notchWrap.x + win.biteX + vx * t
                y: notchWrap.y + notchWrap.height * (0.2 + (index % 5) * 0.15) + vy * t + 220 * t * t
                opacity: 1 - t
                NumberAnimation on t {
                    from: 0; to: 1; loops: Animation.Infinite
                    duration: 650 + crumb.index * 37
                }
            }
        }

    }
}

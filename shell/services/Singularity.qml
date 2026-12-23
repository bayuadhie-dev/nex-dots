pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// Singularity (SUPER+H, widgets/nex/SingularityView.qml): a black hole on the desktop.
// Swallowed windows are only minimised, never closed.
Singleton {
    id: root

    readonly property bool ready: true
    property bool open: false
    property string screen: ""     // the monitor it is on; every monitor has its own panel
    property bool blank: false      // for testing: no window contents, no titles
    property var view: null

    function toggle() {
        if (!open) {
            screen = Quickshell.screens.find(q => q.name === Hyprland.focusedMonitor?.name)?.name ?? Quickshell.screens[0].name;
            GlobalStates.closeAll();
            Rewind.open = false;
            Xray.open = false;
            Faders.open = false;
            Beam.open = false;
            Versus.open = false;
            Strata.open = false;
            Melt.open = false;
            Atrium.open = false;
            Metropolis.open = false;
            Cosmos.open = false;
            Nexus.open = false;
            Cutout.picking = false;
        }
        open = !open;
    }

    Connections { target: Lock; function onWantedChanged() { if (Lock.wanted) root.open = false; } }
    Connections { target: GlobalStates; function onOverviewOpenChanged() { if (GlobalStates.overviewOpen) root.open = false; } function onLauncherOpenChanged() { if (GlobalStates.launcherOpen) root.open = false; } }

    IpcHandler {
        target: "singularity"
        function toggle(): void { root.blank = false; root.toggle(); }
        function blank(): void { root.blank = true; root.toggle(); }
        function at(x: real, y: real): void { if (root.view) { root.view.aimX = x; root.view.aimY = y; } }
        function hold(on: bool): void { if (root.view) root.view.held = on; }
        function release(): void { if (root.view) root.view.spit(); }
        function status(): string { return root.view ? root.view.report() : ""; }
    }
}


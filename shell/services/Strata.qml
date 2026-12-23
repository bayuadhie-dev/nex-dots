pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// Strata (SUPER+A, widgets/nex/StrataView.qml): every desktop as a floor of a building.
// Only the open state lives here; the camera and the picking are in the widget (`view`).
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
            Singularity.open = false;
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
        target: "strata"
        function toggle(): void { root.blank = false; root.toggle(); }
        function blank(): void { root.blank = true; root.toggle(); }
        function look(yaw: real, pitch: real, zoom: real): void { if (root.view) root.view.look(yaw, pitch, zoom); }
        function peel(n: int): void { if (root.view) root.view.peel = n; }
        function status(): string { return root.view ? root.view.report() : ""; }
        function carry(address: string, floor: int): string { return root.view ? root.view.carry(address, floor) : ""; }
    }
}

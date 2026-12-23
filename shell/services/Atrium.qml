pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// Atrium (SUPER+Y, widgets/nex/AtriumView.qml): all windows as lit screens in a hall, path
// traced live. The shaders are in shaders/atrium (build.sh).
Singleton {
    id: root

    readonly property bool ready: true
    property bool open: false
    property string screen: ""     // the monitor it is on; every monitor has its own panel
    property bool blank: false      // for testing: no window contents, no titles
    property var view: null

    function toggle() {
        if (!open && !FirstVisit.pass("atrium", "Building the hall", toggle)) return;
        if (!open) {
            screen = Quickshell.screens.find(q => q.name === Hyprland.focusedMonitor?.name)?.name ?? Quickshell.screens[0].name;
            GlobalStates.closeAll();
            Rewind.open = false;
            Xray.open = false;
            Faders.open = false;
            Beam.open = false;
            Versus.open = false;
            Strata.open = false;
            Singularity.open = false;
            Melt.open = false;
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
        target: "atrium"
        function toggle(): void { root.blank = false; root.toggle(); }
        function blank(): void { root.blank = true; root.toggle(); }
        function look(yaw: real, pitch: real, dist: real): void { if (root.view) root.view.look(yaw, pitch, dist); }
        function visit(address: string): void { const v = root.view?.shelf.find(w => w.address === address); if (v) root.view.go(v); }
        function aim(x: real, y: real): string { return root.view ? root.view.aim(x, y) : ""; }
        function status(): string { return root.view ? root.view.report() : ""; }
    }
}





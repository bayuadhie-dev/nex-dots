pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// Melt (SUPER+K, widgets/nex/MeltView.qml): the desktop as a liquid. Only the picture
// flows; no window is ever moved.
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
            Singularity.open = false;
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
        target: "melt"
        function toggle(): void { root.blank = false; root.toggle(); }
        function blank(): void { root.blank = true; root.toggle(); }
        function stir(): void { if (root.view) root.view.demo(); }
        function burst(): void { if (root.view) root.view.blow(); }
        function drip(on: bool): void { if (root.view) root.view.dripping = on; }
        function mend(): void { if (root.view) root.view.mend(); }
        function status(): string { return root.view ? root.view.report() : ""; }
    }
}


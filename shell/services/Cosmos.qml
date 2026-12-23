pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// Cosmos (SUPER+SHIFT+D, widgets/nex/CosmosView.qml): what fills the disks, as spheres inside
// spheres. scripts/cosmos.py scans while it is open and remembers the result.
Singleton {
    id: root

    readonly property bool ready: true
    property bool open: false
    property string screen: ""     // the monitor it is on; every monitor has its own panel
    property var view: null
    property bool blank: false     // for tests: no names
    signal heard(var o)            // a line of the script

    function toggle() {
        if (!open && !FirstVisit.pass("cosmos", "Lighting the stars", toggle)) return;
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
            Atrium.open = false;
            Metropolis.open = false;
            Nexus.open = false;
            Cutout.picking = false;
        }
        open = !open;
    }
    function ask(o) { reader.write(JSON.stringify(o) + "\n"); }

    Process {
        id: reader
        running: root.open
        stdinEnabled: true
        command: ["setpriv", "--pdeathsig", "TERM", "python3", Quickshell.shellDir + "/scripts/cosmos.py"]
        stdout: SplitParser { onRead: line => { let o = null; try { o = JSON.parse(line); } catch (e) { console.warn("cosmos: " + e); return; } root.heard(o); } }
    }

    Connections { target: Lock; function onWantedChanged() { if (Lock.wanted) root.open = false; } }
    Connections { target: GlobalStates; function onOverviewOpenChanged() { if (GlobalStates.overviewOpen) root.open = false; } function onLauncherOpenChanged() { if (GlobalStates.launcherOpen) root.open = false; } }

    IpcHandler {
        target: "cosmos"
        function toggle(): void { root.blank = false; root.toggle(); }
        function blank(): void { root.blank = true; root.toggle(); }
        function dive(path: string): void { if (root.view) root.view.travel(path); }
        function up(): void { if (root.view) root.view.up(); }
        function zoom(x: real, y: real, by: real): void { if (root.view) root.view.zoom(x, y, by); }
        function point(x: real, y: real): string { return root.view ? root.view.point(x, y) : ""; }
        // for tests: only things called rwtest…
        function trash(path: string): void { if (path.split("/").pop().startsWith("rwtest")) root.ask({ trash: path }); }
        function status(): string { return root.view ? root.view.report() : ""; }
    }
}

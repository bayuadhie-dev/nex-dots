pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// Metropolis (SUPER+SHIFT+M, widgets/nex/MetropolisView.qml): every app as a tower in a city at
// night. scripts/metropolis.py reads /proc once a second while it is open.
Singleton {
    id: root

    readonly property bool ready: true
    property bool open: false
    property string screen: ""     // the monitor it is on; every monitor has its own panel
    property var view: null
    property var data: null        // the last line of the script
    property int beats: 0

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
            Melt.open = false;
            Atrium.open = false;
            Cosmos.open = false;
            Nexus.open = false;
            Cutout.picking = false;
        }
        open = !open;
    }
    function end(key) { reader.write("end " + key + "\n"); }

    Process {
        id: reader
        running: root.open
        stdinEnabled: true
        command: ["setpriv", "--pdeathsig", "TERM", "python3", Quickshell.shellDir + "/scripts/metropolis.py"]
        stdout: SplitParser { onRead: line => { try { root.data = JSON.parse(line); root.beats++; } catch (e) { console.warn("metropolis: " + e); } } }
    }

    Connections { target: Lock; function onWantedChanged() { if (Lock.wanted) root.open = false; } }
    Connections { target: GlobalStates; function onOverviewOpenChanged() { if (GlobalStates.overviewOpen) root.open = false; } function onLauncherOpenChanged() { if (GlobalStates.launcherOpen) root.open = false; } }

    IpcHandler {
        target: "metropolis"
        function toggle(): void { root.toggle(); }
        function look(yaw: real, pitch: real, dist: real): void { if (root.view) root.view.look(yaw, pitch, dist); }
        function aim(x: real, y: real): string { return root.view ? root.view.aim(x, y) : ""; }
        function point(key: string): void { if (root.view) root.view.point(key); }
        function visit(key: string): void { if (root.view) root.view.visit(key); }
        // for tests: only programs called rwtest…
        function raze(key: string): void { if (key.startsWith("rwtest")) root.end(key); }
        function status(): string { return root.view ? root.view.report() : ""; }
    }
}

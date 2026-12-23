pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// Nexus (SUPER+Space, widgets/nex/NexusView.qml): the thirteenth and last one, in the middle of
// the other twelve. Everything that runs and how it hangs together, from scripts/nexus.py.
Singleton {
    id: root

    readonly property bool ready: true
    property bool open: false
    property string screen: ""     // the monitor it is on; every monitor has its own panel
    property var view: null
    property bool blank: false     // for tests: no names
    signal heard(var o)            // a scene of the script

    // the twelve, in the order they were made; `say` is what each has to tell right now
    readonly property var twelve: [
        { key: "rewind", name: "Rewind", icon: "history", run: () => Rewind.toggle(), say: () => Rewind.today.length + " moments" },
        { key: "xray", name: "X-Ray", icon: "troubleshoot", run: () => Xray.toggle(), say: () => "processes" },
        { key: "cutout", name: "Cutout", icon: "push_pin", run: () => Cutout.pick(), say: () => Cutout.pieces.length ? Cutout.pieces.length + " pinned" : "pin a piece" },
        { key: "faders", name: "Faders", icon: "tune", run: () => Faders.toggle(), say: () => Faders.streamCount ? Faders.streamCount + " with sound" : "silent" },
        { key: "beam", name: "Beam", icon: "qr_code_2", run: () => Beam.toggle(), say: () => "to a phone" },
        { key: "versus", name: "Versus", icon: "difference", run: () => Versus.toggle(), say: () => "last two copies" },
        { key: "strata", name: "Strata", icon: "stacks", run: () => Strata.toggle(), say: () => Hyprland.workspaces.values.filter(w => w.id > 0).length + " desktops" },
        { key: "singularity", name: "Singularity", icon: "adjust", run: () => Singularity.toggle(), say: () => { const n = Object.keys(Dock.minimizedSet).length; return n ? n + " swallowed" : "empty"; } },
        { key: "melt", name: "Melt", icon: "water_drop", run: () => Melt.toggle(), say: () => "liquid" },
        { key: "atrium", name: "Atrium", icon: "museum", run: () => Atrium.toggle(), say: () => Hyprland.toplevels.values.length + " windows" },
        { key: "metropolis", name: "Metropolis", icon: "location_city", run: () => Metropolis.toggle(), say: () => Math.round(SystemStats.mem * 100) + "% memory" },
        { key: "cosmos", name: "Cosmos", icon: "bubble_chart", run: () => Cosmos.toggle(), say: () => Math.round(SystemStats.disk * 100) + "% disk" }
    ]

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
            Metropolis.open = false;
            Cosmos.open = false;
            Cutout.picking = false;
        }
        open = !open;
    }
    function ask(o) { reader.write(JSON.stringify(o) + "\n"); }

    Process {
        id: reader
        running: root.open
        stdinEnabled: true
        command: ["setpriv", "--pdeathsig", "TERM", "python3", Quickshell.shellDir + "/scripts/nexus.py"]
        stderr: SplitParser { onRead: line => console.warn(line) }
        stdout: SplitParser { onRead: line => { let o = null; try { o = JSON.parse(line); } catch (e) { console.warn("nexus: " + e); return; } root.heard(o); } }
    }

    Connections { target: Lock; function onWantedChanged() { if (Lock.wanted) root.open = false; } }
    Connections { target: GlobalStates; function onOverviewOpenChanged() { if (GlobalStates.overviewOpen) root.open = false; } function onLauncherOpenChanged() { if (GlobalStates.launcherOpen) root.open = false; } function onCheatsheetOpenChanged() { if (GlobalStates.cheatsheetOpen) root.open = false; } }

    IpcHandler {
        target: "nexus"
        function toggle(): void { root.blank = false; root.toggle(); }
        // for tests: no names, no keyboard; on a monitor of choice
        function blank(): void { root.blank = true; root.toggle(); }
        function blankOn(monitor: string): void { root.blank = true; if (root.open) return; root.toggle(); root.screen = monitor; }
        function focus(id: string): void { if (root.view) root.view.focusOn(id); }
        function back(): void { if (root.view) root.view.back(); }
        function type(text: string): void { if (root.view) root.view.query = text; }
        function select(id: string): void { if (root.view) root.view.choose(id); }
        function earlier(minutes: int): void { if (root.view) root.view.goBack(minutes); }
        // for tests: as if something played
        function tones(): void { Cava.values = Array.from({ length: 64 }, (_, i) => 0.3 + 0.6 * Math.abs(Math.sin(i * 0.4))); }
        function status(): string { return root.view ? root.view.report() : ""; }
        // what dropping one thing on another would do; `join` does it, for tests only with rwtest… windows and files
        function match(a: string, b: string): string { return root.view?.join(root.view.find(a), root.view.find(b))?.name ?? ""; }
        function join(a: string, b: string): string { const v = root.view, n = v?.find(a); if (!n || !/rwtest/.test((n.cls ?? "") + (n.path ?? ""))) return "refused"; const j = v.join(n, v.find(b)); if (j) j.run(); return j?.name ?? ""; }
        function acts(id: string): string { const n = root.view?.find(id); return n ? root.view.actsOf(n).map(a => a.key).join(" ") : ""; }
        function act(id: string, key: string): string { const v = root.view, n = v?.find(id); if (!n || !/rwtest/.test((n.cls ?? "") + (n.path ?? ""))) return "refused"; const a = v.actsOf(n).find(q => q.key === key); if (a) a.run(); return a?.name ?? ""; }
    }
}

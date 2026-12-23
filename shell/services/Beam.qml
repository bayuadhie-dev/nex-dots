pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Beam (SUPER+B, widgets/nex/BeamView.qml): swap text, pictures and files with a phone by
// scanning a code. The server (assets/scripts/beam.py) lives only while the panel is open, or
// until a transfer that is under way ends; every opening has a new secret address.
Singleton {
    id: root

    readonly property bool ready: true
    property bool open: false
    property var nets: []           // [{ label, ip, url, qr: ["1011…"] }]
    property var items: []          // [{ kind, name, size, peek }]
    property var log: []            // newest first: { icon, text, path }
    property int port: 47800
    property int busy: 0
    property bool visited: false
    property string error: ""
    property string reached: ""     // a phone got to the laptop, whatever came of it
    property string refusedWhy: ""
    property var trail: []          // what happened, for `beam status`; no secret address in it
    function mark(t) { trail = trail.concat([Qt.formatTime(new Date(), "HH:mm:ss") + " " + t]).slice(-40); }

    function size(b) {
        return b < 1000 ? b + " B" : b < 1e6 ? Math.round(b / 1e3) + " KB" : b < 1e9 ? (b / 1e6).toFixed(1) + " MB" : (b / 1e9).toFixed(1) + " GB";
    }
    function note(icon, text, path) {
        log = [{ icon, text, path: path ?? "" }].concat(log).slice(0, 6);
        // the panel may be closed by the time a long transfer ends
        if (!open) Quickshell.execDetached(["notify-send", "-a", "Beam", text]);
    }
    function toggle() {
        if (!open) {
            GlobalStates.closeAll();
            Versus.open = false;
            Strata.open = false;
            Singularity.open = false;
            Melt.open = false;
            Atrium.open = false;
            Metropolis.open = false;
            Cosmos.open = false;
            Nexus.open = false;
            Rewind.open = false;
            Xray.open = false;
            Faders.open = false;
            Cutout.picking = false;
            idle.restart();
        }
        open = !open;
    }

    Process {
        id: server
        running: root.open || root.busy > 0
        stdinEnabled: true
        command: ["python3", Quickshell.shellDir + "/assets/scripts/beam.py"]
        onRunningChanged: {
            root.nets = [];
            root.busy = 0;
            if (running) { root.items = []; root.log = []; root.visited = false; root.error = ""; root.reached = ""; root.refusedWhy = ""; root.mark("start"); } else root.mark("stop");
        }
        stdout: SplitParser {
            onRead: line => {
                let e;
                try { e = JSON.parse(line); } catch (x) { return; }
                idle.restart();
                switch (e.ev) {
                case "knock": root.reached = e.who; root.mark("reached by " + e.who); break;
                case "refused": if (e.why) root.refusedWhy = e.why; root.mark("refused " + e.who + " " + e.code + " " + e.why); break;
                case "ready": root.mark("ready on " + e.nets.map(n => n.ip).join(" ")); root.items = e.items; root.port = e.port; root.nets = e.nets; break;
                case "visit": root.visited = true; root.mark("page opened by " + e.who); break;
                case "busy": root.busy = e.n; break;
                case "got": root.note("download", e.name + "  " + root.size(e.size), e.path); break;
                case "sent": root.note("upload", e.name + " sent"); break;
                case "text": root.note("content_paste", "Text is on the clipboard"); break;
                case "failed": root.note("error", e.name + " broke off"); break;
                case "error": root.error = e.text; root.mark("error " + e.text); break;
                }
            }
        }
    }
    // never left open by accident
    Timer { id: idle; interval: 10 * 60000; running: root.open; onTriggered: if (root.busy === 0) root.open = false; else restart() }

    Connections { target: Lock; function onWantedChanged() { if (Lock.wanted) root.open = false; } }
    Connections { target: GlobalStates; function onOverviewOpenChanged() { if (GlobalStates.overviewOpen) root.open = false; } function onLauncherOpenChanged() { if (GlobalStates.launcherOpen) root.open = false; } }

    IpcHandler {
        target: "beam"
        function toggle(): void { root.toggle(); }
        function status(): string { return root.trail.join("\n"); }
    }
}


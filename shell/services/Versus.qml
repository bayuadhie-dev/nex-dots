pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Versus (SUPER+D, widgets/nex/VersusView.qml): the last two things copied, side by side,
// with what differs marked. The comparing is done by assets/scripts/versus.py.
Singleton {
    id: root

    readonly property bool ready: true
    property bool open: false
    property var result: null         // versus.py's answer; null while it works
    property int back: 1            // which older copy: 1 = the one just before the newest
    property var files: []          // [a, b] when two files are compared instead
    readonly property bool twice: files.length === 0 && back === 1 && repeated && !passed
    property bool passed: false     // looked past "identical"
    property bool copied: false

    // The clipboard history keeps a repeated copy only once, so "I copied the same thing
    // again" would silently be compared with something older. Only fingerprints are kept.
    property bool repeated: false
    property string lastPrint: ""
    property double printAt: 0
    Process {
        running: true
        command: ["setpriv", "--pdeathsig", "TERM", "wl-paste", "--watch", "sh", "-c", "sha256sum | cut -c1-24"]   // ends with the shell
        stdout: SplitParser {
            onRead: line => {
                const now = Date.now();
                // some apps announce one copy several times in a row
                if (line === root.lastPrint && now - root.printAt < 900) return;
                root.repeated = line === root.lastPrint;
                root.lastPrint = line;
                root.printAt = now;
            }
        }
    }

    function args(verb) {
        return ["python3", Quickshell.shellDir + "/assets/scripts/versus.py"].concat(files.length ? [verb === "copy" ? "copyfiles" : "files", files[0], files[1]] : [verb, String(back)]);
    }
    function load() {
        copied = false;
        job.running = false;
        job.command = args("show");
        retry.restart();
    }
    function step(d) {
        if (files.length || !result?.most) return;
        // the repeated copy is one entry, so the next older one is still number 1
        if (twice) { if (d > 0) passed = true; return; }
        if (d < 0 && back === 1) { passed = false; return; }
        const n = Math.max(1, Math.min(result.most, back + d));
        if (n !== back) { back = n; load(); }
    }
    function copyPatch() {
        if (result?.kind !== "text") return;
        Quickshell.execDetached(args("copy"));
        copied = true;
    }
    function show(list) {
        GlobalStates.closeAll();
        Rewind.open = false;
        Xray.open = false;
        Faders.open = false;
        Beam.open = false;
        Strata.open = false;
        Singularity.open = false;
        Melt.open = false;
        Atrium.open = false;
        Metropolis.open = false;
        Cosmos.open = false;
        Nexus.open = false;
        Cutout.picking = false;
        files = list;
        passed = false;
        back = 1;
        result = null;
        load();
        open = true;
    }
    function toggle() { if (open) open = false; else show([]); }

    onOpenChanged: if (!open) wipe.restart()
    // the unpacked pictures go once the panel has faded out
    Timer {
        id: wipe
        interval: 800
        onTriggered: if (!root.open) {
            root.result = null;
            Quickshell.execDetached(["sh", "-c", 'rm -f "$XDG_RUNTIME_DIR"/nex-versus/*.png']);
        }
    }
    Timer { id: retry; interval: 20; onTriggered: job.running = true }
    Process {
        id: job
        stdout: StdioCollector {
            onStreamFinished: { try { root.result = JSON.parse(text); } catch (e) {} }
        }
    }

    Connections { target: Lock; function onWantedChanged() { if (Lock.wanted) root.open = false; } }
    Connections { target: GlobalStates; function onOverviewOpenChanged() { if (GlobalStates.overviewOpen) root.open = false; } function onLauncherOpenChanged() { if (GlobalStates.launcherOpen) root.open = false; } }

    IpcHandler {
        target: "versus"
        function toggle(): void { root.toggle(); }
        function files(a: string, b: string): void { root.show([a, b]); }
        function back(n: int): void { root.back = Math.max(1, n); root.load(); }
        function status(): string {
            const d = root.result ?? {};
            return JSON.stringify({ open: root.open, kind: d.kind, back: d.back, most: d.most, changed: d.changed, added: d.added, removed: d.removed, share: d.share, areas: d.areas, repeated: root.repeated });
        }
    }
}

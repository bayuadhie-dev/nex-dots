pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// X-Ray (SUPER+I, widgets/nex/XrayView.qml): what runs behind every window. The collector
// (assets/scripts/xray.py) only lives while the view is open; nothing is stored.
Singleton {
    id: root

    readonly property bool ready: true
    property bool open: false
    property var windows: []
    property var history: ({})      // pid -> last CPU figures, newest last
    property double total: 0
    property double used: 0
    readonly property int samples: 60
    // the window whose app uses the most memory / CPU right now
    readonly property int heaviest: top("mem", 0)
    readonly property int busiest: top("cpu", 3)

    function top(k, least) {
        let best = null;
        for (const w of windows) if ((w[k] ?? 0) > least && (!best || w[k] > best[k])) best = w;
        return best ? best.pid : -1;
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
        }
        open = !open;
    }
    Connections {
        target: GlobalStates
        function onOverviewOpenChanged() { if (GlobalStates.overviewOpen) root.open = false; }
        function onLauncherOpenChanged() { if (GlobalStates.launcherOpen) root.open = false; }
    }
    Connections {
        target: Rewind
        function onOpenChanged() { if (Rewind.open) root.open = false; }
    }
    Connections {
        target: Lock
        function onWantedChanged() { if (Lock.wanted) root.open = false; }
    }

    Process {
        running: root.open
        command: ["python3", Quickshell.shellDir + "/assets/scripts/xray.py"]
        onRunningChanged: if (running) { root.history = {}; root.windows = []; }
        stdout: SplitParser {
            onRead: line => {
                let d;
                try { d = JSON.parse(line); } catch (e) { return; }
                const h = {};
                for (const w of d.w) if (!h[w.pid]) h[w.pid] = (root.history[w.pid] ?? []).concat([w.cpu ?? 0]).slice(-root.samples);
                root.history = h;
                root.total = d.total;
                root.used = d.used;
                root.windows = d.w;
            }
        }
    }

    IpcHandler {
        target: "xray"
        function toggle(): void { root.toggle(); }
    }
}

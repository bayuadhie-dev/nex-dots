pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Bridge to hypr/nex/snap.lua: reads the state it writes
// (preview / assist / idle) and calls back into it with `hyprctl eval`.
Singleton {
    id: root

    property var state: ({ phase: "idle" })
    readonly property string phase: state.phase ?? "idle"

    // Snap Layouts flyout
    property bool layoutsOpen: false
    property string layoutsAddress: ""
    property string layoutsMonitor: ""
    property point layoutsAt: Qt.point(0, 0)   // where the flyout hangs from, screen coords

    // Snap Assist, kept here so picking a window can update it
    property var assistZones: []
    property string assistMonitor: ""
    property string assistWorkspace: ""
    property string assistSnapped: ""
    readonly property bool assisting: assistZones.length > 0

    readonly property var layouts: [
        [[0, 0, 0.5, 1], [0.5, 0, 1, 1]],
        [[0, 0, 0.667, 1], [0.667, 0, 1, 1]],
        [[0, 0, 0.333, 1], [0.333, 0, 0.667, 1], [0.667, 0, 1, 1]],
        [[0, 0, 0.5, 0.5], [0.5, 0, 1, 0.5], [0, 0.5, 0.5, 1], [0.5, 0.5, 1, 1]],
        [[0, 0, 0.5, 1], [0.5, 0, 1, 0.5], [0.5, 0.5, 1, 1]],
        [[0, 0, 0.25, 1], [0.25, 0, 0.75, 1], [0.75, 0, 1, 1]]
    ]

    function luaFrac(f) { return "{" + f.join(",") + "}"; }

    // Snap a window into a fraction of its monitor; `rest` (list of fractions) are
    // offered to Snap Assist afterwards.
    function snapTo(address, frac, monitor, rest) {
        const restLua = rest && rest.length ? "{" + rest.map(luaFrac).join(",") + "}" : "nil";
        Quickshell.execDetached(["hyprctl", "eval",
            `NEX_SNAP.snapTo("${address}", ${frac.join(", ")}, "${monitor}", ${restLua})`]);
    }

    function pickForZone(address, zone) {
        snapTo(address, [zone.f0, zone.f1, zone.f2, zone.f3], assistMonitor, null);
        const left = assistZones.filter(z => z !== zone);
        assistZones = left;
    }

    function dismissAssist() { assistZones = []; }

    function openLayouts(address, monitor, x, y) {
        layoutsAddress = address;
        layoutsMonitor = monitor;
        layoutsAt = Qt.point(x, y);
        layoutsOpen = true;
    }

    FileView {
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/nex-snap.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            let s;
            try { s = JSON.parse(text()); } catch (e) { return; }
            root.state = s;
            if (s.phase === "assist") {
                root.assistMonitor = s.monitor;
                root.assistWorkspace = s.workspace;
                root.assistSnapped = s.snapped;
                root.assistZones = s.zones ?? [];
            } else if (s.phase === "preview") {
                root.assistZones = [];
                root.layoutsOpen = false;
            }
        }
    }

    // ── Snap Layouts entry points ──────────────────────────────────────
    // SUPER+Z: for the focused window, hanging from its top-right corner.
    Process {
        id: activeQuery
        command: ["hyprctl", "activewindow", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const w = JSON.parse(text);
                    if (!w.address) return;
                    const mon = Hyprland.monitors.values.find(m => m.id === w.monitor);
                    root.openLayouts(w.address, mon?.name ?? "", w.at[0] + w.size[0] - 150, w.at[1] + 6);
                } catch (e) {}
            }
        }
    }

    // Hovering the title bar's □ (patched hyprbars runs `snap hover <address>`):
    // if the cursor is still resting there after a moment, open under it.
    property string hoverAddress: ""
    property point hoverFirst: Qt.point(-1, -1)
    Process {
        id: cursorQuery
        property bool second: false
        command: ["hyprctl", "cursorpos", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                let p;
                try { p = JSON.parse(text); } catch (e) { return; }
                if (!cursorQuery.second) {
                    root.hoverFirst = Qt.point(p.x, p.y);
                    hoverDelay.restart();
                    return;
                }
                if (Math.abs(p.x - root.hoverFirst.x) + Math.abs(p.y - root.hoverFirst.y) > 24) return;
                const mon = Hyprland.monitors.values.find(m => p.x >= m.x && p.x < m.x + m.width && p.y >= m.y && p.y < m.y + m.height);
                root.openLayouts(root.hoverAddress, mon?.name ?? "", p.x - 150, p.y + 16);
            }
        }
    }
    Timer {
        id: hoverDelay
        interval: 450
        onTriggered: { cursorQuery.second = true; cursorQuery.running = true; }
    }

    IpcHandler {
        target: "snap"
        function layouts(): void { activeQuery.running = true; }
        function hover(address: string): void {
            if (root.layoutsOpen) return;
            root.hoverAddress = address;
            cursorQuery.second = false;
            cursorQuery.running = true;
        }
        function close(): void { root.layoutsOpen = false; root.dismissAssist(); }
    }
}

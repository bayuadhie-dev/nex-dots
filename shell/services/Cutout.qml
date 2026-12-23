pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// Cutout (SUPER+O, widgets/nex/CutoutView.qml): live pieces of windows pinned to the
// screen. A piece keeps moving while its window is covered or on another monitor (and, for apps
// that allow it, minimised), and can say so when the picture stops moving (a build or a Claude session that is done).
// Pieces last until closed, their window closes, or the shell restarts.
Singleton {
    id: root

    readonly property bool ready: true
    property bool picking: false
    property var clients: []
    // [{ id, a (window), c (class), r: [x, y, w, h] as fractions of the window, w, h (px), screen }]
    property var pieces: []
    readonly property string scratch: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/nex-cutout"

    function pick() {
        if (picking) { picking = false; return; }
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
        Rewind.look(list => { root.clients = list; root.picking = true; });
    }
    // Windows visible on a monitor, topmost first
    function visibleOn(mon) {
        const ws = mon?.activeWorkspace?.id;
        return clients.filter(c => c.mapped && c.class && c.monitor === mon?.id && c.workspace.id === ws)
            .sort((x, y) => (y.floating - x.floating) || (x.focusHistoryID - y.focusHistoryID));
    }
    function add(c, x, y, w, h, screen) {
        const l = Math.max(0, x), t = Math.max(0, y);
        const r = Math.min(c.size[0], x + w), b = Math.min(c.size[1], y + h);
        if (r - l < 24 || b - t < 16) return;
        pieces = pieces.concat([{
            id: Date.now().toString(36), a: c.address, c: c.class, w: r - l, h: b - t, screen,
            r: [l / c.size[0], t / c.size[1], (r - l) / c.size[0], (b - t) / c.size[1]]
        }]);
        awake(c.address, true);
    }
    function remove(id) {
        const p = pieces.find(x => x.id === id);
        if (!p) return;
        pieces = pieces.filter(x => x.id !== id);
        if (!pieces.some(x => x.a === p.a)) awake(p.a, false);
    }
    // Hyprland stops asking windows nobody can see for new frames. The tag switches on
    // render_unfocused (hypr/hyprland/rules.lua), which keeps browsers and the like going.
    // kitty stops drawing by itself once hidden; the piece then says "Paused".
    function awake(a, on) {
        Hyprland.dispatch(`hl.dsp.window.tag({ window = "address:${a}", tag = "${on ? "+" : "-"}cutout" })`);
    }
    function toplevel(a) { return Hyprland.toplevels.values.find(t => Dock.addressOf(t) === a) ?? null; }
    function visit(p) {
        const t = toplevel(p.a);
        if (!t) return;
        if (Dock.isMinimized(t)) Dock.restore(t);
        else Dock.focusWindow(t);
    }

    Connections {
        target: Hyprland
        enabled: root.pieces.length > 0
        function onRawEvent(ev) {
            if (ev.name !== "closewindow") return;
            const d = String(ev.data), a = d.startsWith("0x") ? d : "0x" + d;
            for (const p of root.pieces) if (p.a === a) root.remove(p.id);
        }
    }
    Connections {
        target: Lock
        function onWantedChanged() { if (Lock.wanted) root.picking = false; }
    }
    // left over from before a shell restart
    Component.onCompleted: Quickshell.execDetached(["hyprctl", "eval", 'for _, w in ipairs(hl.get_windows()) do hl.dispatch(hl.dsp.window.tag({ window = "address:" .. w.address, tag = "-cutout" })) end'])
    Process { running: true; command: ["mkdir", "-p", "-m", "700", root.scratch] }

    signal watchAll()
    IpcHandler {
        target: "cutout"
        function pick(): void { root.pick(); }
        function clear(): void { for (const p of root.pieces) root.remove(p.id); }
        // Pin part of a window by address: x y w h in its own pixels
        function add(address: string, x: int, y: int, w: int, h: int): void {
            Rewind.look(list => {
                const c = list.find(k => k.address === address);
                if (c) root.add(c, x, y, w, h, Hyprland.focusedMonitor?.name ?? "");
            });
        }
        function watch(): void { root.watchAll(); }
    }
}

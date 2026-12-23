pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// The apps on the taskbar and their windows, and the only place that minimises and restores.
// An app is known by its desktop entry's id, or by the window's class when it has none.
Singleton {
    id: root

    readonly property var pinned: Settings.parse(Settings.bar.dockPinned, [])
    readonly property var windows: Hyprland.toplevels.values.filter(w => w.wayland)
    readonly property var apps: {
        const out = {};
        for (const id of pinned) { const e = DesktopEntries.byId(id); if (e) out[id] = out[id] || make(id, e, id); }
        for (const w of windows) {
            const cls = w.wayland.appId || "unknown", e = DesktopEntries.heuristicLookup(cls), key = e?.id ?? cls;
            out[key] = out[key] || make(key, e, cls);
            out[key].windows.push(w);
        }
        return out;
    }
    function make(key, entry, cls) { return { key: key, entry: entry, name: entry?.name ?? cls, icon: entry?.icon ?? cls, appId: cls, windows: [], get active() { return this.windows.some(w => w.activated); } }; }
    readonly property var running: Object.keys(apps).filter(k => !pinned.includes(k) && apps[k].windows.length > 0)

    // ── pinning ──
    function isPinned(key) { return pinned.includes(key); }
    function togglePin(key) { Settings.bar.dockPinned = JSON.stringify(isPinned(key) ? pinned.filter(k => k !== key) : pinned.concat(key)); }

    // ── starting ──
    property var launching: ({})                // key -> how many windows it had when it was started
    function launch(key) {
        const e = apps[key]?.entry ?? DesktopEntries.byId(key);
        if (!e) return;
        launching = Object.assign({}, launching, { [key]: apps[key]?.windows.length ?? 0 });
        enough.restart();
        e.execute();
    }
    onAppsChanged: {
        const left = Object.keys(launching).filter(k => (apps[k]?.windows.length ?? 0) <= launching[k]);
        if (left.length !== Object.keys(launching).length) launching = Object.fromEntries(left.map(k => [k, launching[k]]));
    }
    Timer { id: enough; interval: 8000; onTriggered: root.launching = ({}) }

    // ── windows ──
    function addressOf(w) {
        const a = String(w?.address ?? "");
        return a.startsWith("0x") ? a : "0x" + a;
    }
    function hex(a) { return a.startsWith("0x") ? a : "0x" + a; }
    function focusWindow(w) {
        if (isMinimized(w)) restore(w);
        else Hyprland.dispatch(`hl.dsp.focus({ window = "address:${addressOf(w)}" })`);
    }
    function closeWindow(w) { w?.wayland?.close(); }
    function closeAll(key) { for (const w of apps[key]?.windows ?? []) closeWindow(w); }

    // A click on the taskbar: start it, bring it back, or go round its windows
    function activate(key) {
        const l = apps[key]?.windows ?? [];
        if (l.length === 0) return launch(key);
        const small = l.find(w => isMinimized(w));
        if (small) return restore(small);
        const at = l.findIndex(w => w.activated);
        if (at >= 0 && l.length === 1) return minimize(l[0]);
        focusWindow(l[(at + 1) % l.length]);
    }

    // ── minimised windows live on special:minimized ──
    // Quickshell's toplevels don't follow a window there, so Hyprland's own events are kept here,
    // with the desktop every window came from. On disk: a restart must not lose the way home.
    property var minimizedSet: ({})
    property var homeWs: ({})
    property bool seeded: false

    function isMinimized(w) { return minimizedSet[addressOf(w)] === true || (w?.workspace?.name ?? "") === "special:minimized"; }
    function minimize(w) { Hyprland.dispatch(`hl.dsp.window.move({ window = "address:${addressOf(w)}", workspace = "special:minimized", follow = false })`); }
    function restore(w) {
        const a = addressOf(w);
        setMinimized(a, false);
        Hyprland.dispatch(`hl.dsp.window.move({ window = "address:${a}", workspace = ${homeWs[a] ?? Hyprland.focusedWorkspace?.id ?? 1}, follow = false })`);
        Hyprland.dispatch(`hl.dsp.focus({ window = "address:${a}" })`);
    }
    function setMinimized(a, on) {
        const next = Object.assign({}, minimizedSet);
        if (on) next[a] = true;
        else delete next[a];
        minimizedSet = next;
    }
    function setHome(a, id) {
        if ((homeWs[a] ?? 0) === (id || 0)) return;
        const next = Object.assign({}, homeWs);
        if (id > 0) next[a] = id;
        else delete next[a];
        homeWs = next;
        if (seeded) disk.setText(JSON.stringify(next));
    }

    Connections {
        target: Hyprland
        function onRawEvent(e) {
            const p = String(e.data).split(","), a = root.hex(p[0]);
            switch (e.name) {
            case "movewindowv2": {              // address, id, name
                const name = p.slice(2).join(",");
                root.setMinimized(a, name === "special:minimized");
                if (!name.startsWith("special:")) root.setHome(a, parseInt(p[1]));
                break;
            }
            case "activewindowv2": {
                const ws = Hyprland.toplevels.values.find(t => root.addressOf(t) === a)?.workspace;
                if (ws && !String(ws.name).startsWith("special:")) root.setHome(a, ws.id);
                break;
            }
            case "minimized":                   // an app's own button: only a request, so do it here
                if (p[1] === "1") Hyprland.dispatch(`hl.dsp.window.move({ window = "address:${a}", workspace = "special:minimized", follow = false })`);
                break;
            case "closewindow":
                root.setMinimized(a, false);
                root.setHome(a, 0);
                break;
            }
        }
    }

    FileView {
        id: disk
        path: Paths.state + "/homes.json"
        printErrors: false
        onLoaded: { root.homeWs = Object.assign(Settings.parse(text(), {}), root.homeWs); now.running = true; }
        onLoadFailed: now.running = true
    }
    Process {
        id: now
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                const list = Settings.parse(text, []), small = {}, home = {};
                for (const c of list) {
                    if (c.workspace?.name === "special:minimized") small[c.address] = true;
                    const ws = c.workspace?.id > 0 ? c.workspace.id : root.homeWs[c.address];
                    if (ws) home[c.address] = ws;
                }
                root.minimizedSet = small;
                root.homeWs = home;
                root.seeded = true;
                disk.setText(JSON.stringify(home));
            }
        }
    }

    IpcHandler { target: "dock"; function activate(key: string): void { root.activate(key); } }
}

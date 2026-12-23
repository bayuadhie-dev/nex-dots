pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// What the Index searches in. Plain text finds apps, ">" lists commands, and choosing
// "Wallpaper" there turns the list into pictures.
Singleton {
    id: root

    property string query: ""
    signal clearRequested()                     // the field itself empties
    property string picker: ""                  // "" or "wallpaper"
    readonly property bool wallpaperMode: picker === "wallpaper"
    readonly property bool commandMode: !wallpaperMode && query.startsWith(">")
    readonly property string search: (commandMode ? query.slice(1) : query).trim().toLowerCase()

    // ── apps, those used most and most lately first ──
    property var used: ({})                     // id -> [times, last]
    function weight(id) { const u = used[id]; return u ? u[0] / (1 + (Date.now() - u[1]) / 6.05e8) : 0; }
    readonly property var apps: {
        used;
        return DesktopEntries.applications.values.filter(e => !e.noDisplay).map(e => ({ e: e, w: weight(e.id) }))
            .sort((a, b) => b.w - a.w || a.e.name.localeCompare(b.e.name)).map(x => x.e);
    }

    readonly property var commands: [
        { name: "Wallpaper", icon: "wallpaper", run: () => enterWallpapers(), stay: true },
        { name: "Settings", icon: "settings", run: () => GlobalStates.openSettings("") },
        { name: "Nexus", icon: "hub", run: () => Nexus.toggle() },
        { name: "Screenshot", icon: "screenshot_region", run: () => Screenshot.region() },
        { name: "Record screen", icon: "screen_record", run: () => Recorder.toggle() },
        { name: "Do not disturb", icon: "do_not_disturb_on", run: () => Dnd.toggle() },
        { name: "Keep awake", icon: "visibility", run: () => KeepAwake.toggle() },
        { name: "Shortcuts", icon: "keyboard", run: () => GlobalStates.toggleCheatsheet() },
        { name: "Lock", icon: "lock", run: () => Power.lock() },
        { name: "Sleep", icon: "bedtime", run: () => Power.suspend() },
        { name: "Log out", icon: "logout", run: () => Power.logout() },
        { name: "Restart", icon: "restart_alt", run: () => Power.reboot() },
        { name: "Shut down", icon: "power_settings_new", run: () => Power.shutdown() }
    ]
    readonly property var pictures: Wallpaper.files.map(p => ({ name: Wallpaper.name(p), path: p, icon: "image" }))
    readonly property var results: wallpaperMode ? rank(pictures, p => [p.name]) : commandMode ? rank(commands, c => [c.name]) : rank(apps, e => [e.name, e.genericName])

    // 0 = no. A start of the name beats the start of a word, which beats letters somewhere in order.
    function fit(text, q) {
        const s = (text ?? "").toLowerCase();
        if (s === "") return 0;
        if (s.startsWith(q)) return 100 - Math.min(20, s.length - q.length);
        if (s.split(/[\s\-_.]+/).some(w => w.startsWith(q))) return 70;
        if (s.includes(q)) return 50;
        let at = -1, gaps = 0;
        for (const c of q) {
            const n = s.indexOf(c, at + 1);
            if (n < 0) return 0;
            gaps += n - at - 1;
            at = n;
        }
        return Math.max(1, 30 - gaps);
    }
    function rank(list, words) {
        const q = search;
        if (q === "") return list;
        return list.map((it, i) => ({ it: it, i: i, s: Math.max(...words(it).map((w, n) => fit(w, q) * (n === 0 ? 1 : 0.6))) }))
            .filter(x => x.s > 0).sort((a, b) => b.s - a.s || a.i - b.i).map(x => x.it);
    }

    function enterWallpapers() { query = ""; clearRequested(); picker = "wallpaper"; if (!GlobalStates.launcherOpen) GlobalStates.toggleLauncher(); }
    function open() { query = ""; picker = ""; if (!GlobalStates.launcherOpen) GlobalStates.toggleLauncher(); }
    function close() { GlobalStates.launcherOpen = false; }
    function activate(it) {
        if (it.path !== undefined && wallpaperMode) { Wallpaper.set(it.path); return; }
        if (typeof it.run === "function") { if (!it.stay) close(); it.run(); return; }
        const u = Object.assign({}, used);
        u[it.id] = [(u[it.id]?.[0] ?? 0) + 1, Date.now()];
        used = u;
        disk.setText(JSON.stringify(u));
        close();
        Dock.launch(it.id);
    }

    FileView { id: disk; path: Paths.state + "/used.json"; printErrors: false; onLoaded: root.used = Settings.parse(text(), {}) }

    IpcHandler {
        target: "launcher"
        function toggle(): void { if (GlobalStates.launcherOpen) root.close(); else root.open(); }
        function open(): void { root.open(); }
        function close(): void { root.close(); }
    }
}

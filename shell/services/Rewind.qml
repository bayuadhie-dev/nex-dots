pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// Rewind: a time machine for the desktop (SUPER+T, widgets/nex/RewindView.qml).
// Records which windows were where, all day, so any earlier arrangement can be looked at,
// replayed and put back.
//
// Kept on this machine only, 7 days, in ~/.local/state/nex-dots/rewind/<date>.jsonl. Only the
// app class and geometry are written, never window titles. One JSON object per line:
//   {t, i, ws, f, w:[{a,c,ws,f,m,s,g:[x,y,w,h]}]}   the arrangement changed
//   {t, ws, f}                                       only the focus changed
//   {t}                                              still awake (a longer hole = laptop off)
// i = Hyprland instance (window addresses only mean something within one), m = minimised,
// s = monitor id.
Singleton {
    id: root

    readonly property string dir: Paths.state + "/rewind"
    readonly property string instance: (Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") ?? "").slice(-20)
    readonly property int keepDays: 7
    readonly property int beat: 5 * 60000        // "still awake" interval
    readonly property int hole: 11 * 60000       // longer silence than this = off / asleep
    readonly property bool ready: loaded

    property bool open: false
    property bool loaded: false
    property var today: []           // records of the current day
    property string todayKey: ""
    property var days: []            // dates on disk, oldest first
    property var clients: []         // last hyprctl answer
    property double beforeRestore: 0 // moment just before the last restore (for undo)

    function pad(n) { return String(n).padStart(2, "0"); }
    function keyOf(ms) {
        const d = new Date(ms);
        return d.getFullYear() + "-" + pad(d.getMonth() + 1) + "-" + pad(d.getDate());
    }

    // ── reading ───────────────────────────────────────────────────────────
    // -> [{t, e, i, ws, f, w}]; e = last moment this state is known to have held.
    // Records that only change the focus share the same `w` array.
    function parse(text) {
        const out = [];
        for (const line of String(text).split("\n")) {
            if (!line) continue;
            try { add(out, JSON.parse(line)); } catch (e) {}
        }
        return out;
    }
    function add(list, r) {
        const last = list[list.length - 1];
        if (!(r.t > 0) || (last && r.t < last.t)) return;
        if (last && r.t - last.e < hole) last.e = r.t;
        if (r.ws === undefined) return;
        if (!r.w && !last) return;
        list.push({ t: r.t, e: r.t, i: r.i ?? last.i, ws: r.ws, f: r.f ?? "", w: r.w ?? last.w });
    }
    function indexAt(list, t) {
        let lo = 0, hi = list.length - 1, at = -1;
        while (lo <= hi) {
            const mid = (lo + hi) >> 1;
            if (list[mid].t <= t) { at = mid; lo = mid + 1; } else hi = mid - 1;
        }
        return at;
    }

    FileView { id: reader; blockAllReads: true; printErrors: false }
    function read(key) {
        if (key === todayKey) return today;
        reader.path = dir + "/" + key + ".jsonl";
        reader.reload();
        reader.waitForJob();     // else text() still holds the previous file
        return parse(reader.text());
    }

    // ── recording ─────────────────────────────────────────────────────────
    function write(r) {
        const key = keyOf(r.t);
        Quickshell.execDetached(["sh", "-c", 'printf "%s\\n" "$1" >> "$2"', "rewind", JSON.stringify(r), dir + "/" + key + ".jsonl"]);
    }

    function shape(list) {
        return list.filter(c => c.mapped && c.class && (c.workspace.id > 0 || c.workspace.name === "special:minimized"))
            .map(c => ({
                a: c.address, c: c.class, ws: c.workspace.id > 0 ? c.workspace.id : (Dock.homeWs[c.address] ?? 1),
                f: c.floating ? 1 : 0, m: c.workspace.name === "special:minimized" ? 1 : 0,
                s: c.monitor,
                // a minimised window's size only reflects what else is hidden with it
                g: c.workspace.id > 0 ? [c.at[0], c.at[1], c.size[0], c.size[1]] : [0, 0, 0, 0]
            })).sort((x, y) => x.a < y.a ? -1 : 1);
    }

    function record(list) {
        const t = Date.now(), key = keyOf(t);
        if (key !== todayKey) {          // midnight: the new day starts with a full picture
            todayKey = key;
            today = [];
            lister.running = true;
        }
        const w = shape(list);
        const top = list.find(c => c.focusHistoryID === 0);
        const f = top && top.workspace.id > 0 ? top.address : "";
        const ws = Hyprland.focusedWorkspace?.id ?? 1;
        const last = today[today.length - 1];
        let r = null;
        if (!last || last.i !== instance || JSON.stringify(last.w) !== JSON.stringify(w)) r = { t, i: instance, ws, f, w };
        else if (last.f !== f || last.ws !== ws) r = { t, ws, f };
        else if (t - last.e >= beat) r = { t };
        if (!r) return;
        write(r);
        const next = today.slice();
        add(next, r);
        today = next;
    }

    property bool again: false
    property var whenSeen: null       // one-shot callback for restore()
    function look(cb) {
        if (cb) whenSeen = cb;
        if (query.running) again = true;
        else query.running = true;
    }
    Process {
        id: query
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                let list;
                try { list = JSON.parse(text); } catch (e) { return; }
                root.clients = list;
                root.record(list);
                root.placeLaunched(list);
                const cb = root.whenSeen;
                if (cb && !root.again) { root.whenSeen = null; cb(list); }
            }
        }
        onExited: if (root.again) { root.again = false; Qt.callLater(() => query.running = true); }
    }

    Timer { id: settle; interval: 1200; onTriggered: root.look() }
    // Dragging and resizing send no event, so also look now and then
    Timer { running: root.loaded; interval: 15000; repeat: true; onTriggered: root.look() }
    Connections {
        target: Hyprland
        enabled: root.loaded
        function onRawEvent(ev) {
            if (["openwindow", "closewindow", "movewindowv2", "changefloatingmode", "activewindowv2", "workspacev2"].includes(ev.name)
                && !settle.running) settle.start();
        }
    }

    Process {
        id: lister
        command: ["sh", "-c", 'mkdir -p "$1" && cd "$1" && find . -maxdepth 1 -name "20??-??-??.jsonl" -mtime +"$2" -delete; ls | sed -n "s/^\\(20..-..-..\\)\\.jsonl$/\\1/p"', "rewind", root.dir, String(root.keepDays)]
        stdout: StdioCollector {
            onStreamFinished: {
                const list = text.split("\n").filter(x => x);
                const now = root.keyOf(Date.now());
                if (!list.includes(now)) list.push(now);
                root.days = list;
                if (root.loaded) return;
                const past = root.read(now);
                root.todayKey = now;
                root.today = past;
                root.loaded = true;
                root.look();
            }
        }
    }
    Component.onCompleted: lister.running = true

    // ── putting an arrangement back ───────────────────────────────────────
    // Windows are matched by address, then (closed and reopened since, or another login) by
    // class. Nothing is ever closed: windows that did not exist then are minimised.
    // ws > 0 limits it to one desktop.
    function plan(rec, ws, list) {
        const now = shape(list), free = {}, move = [], missing = [];
        for (const c of now) free[c.a] = c;
        const pairs = [];
        for (const w of rec.w) {
            const c = rec.i === instance ? free[w.a] : undefined;
            if (c && c.c === w.c) { pairs.push([w, c]); delete free[w.a]; }
            else pairs.push([w, null]);
        }
        for (const p of pairs) {
            if (!p[1]) {
                const c = Object.values(free).find(x => x.c === p[0].c);
                if (c) { p[1] = c; delete free[c.a]; }
            }
            if (ws > 0 && p[0].ws !== ws) continue;
            if (p[1]) move.push({ to: p[0], from: p[1] });
            else if (!p[0].m) missing.push(p[0]);
        }
        const extra = Object.values(free).filter(c => !c.m && (ws > 0 ? c.ws === ws : true));
        return { move, missing, extra };
    }

    function luaFor(a, to, from) {
        const s = `window = "address:${a}"`;
        const put = x => `hl.dispatch(hl.dsp.window.${x})`;
        if (to.m) return from?.m ? [] : [put(`move({ ${s}, workspace = "special:minimized", follow = false })`)];
        const out = [];
        if (!from || from.f !== to.f) out.push(put(`float({ action = "${to.f ? "enable" : "disable"}", ${s} })`));
        if (!from || from.m || from.ws !== to.ws) out.push(put(`move({ ${s}, workspace = ${to.ws}, follow = false })`));
        if (to.f && (!from || out.length || JSON.stringify(from.g) !== JSON.stringify(to.g))) {
            out.push(put(`resize({ x = ${to.g[2]}, y = ${to.g[3]}, ${s} })`));
            out.push(put(`move({ x = ${to.g[0]}, y = ${to.g[1]}, ${s} })`));
        }
        return out;
    }
    function run(lines) {
        if (lines.length) Quickshell.execDetached(["hyprctl", "eval", lines.join("\n")]);
    }

    function restore(rec, ws, reopen) {
        if (!rec) return;
        look(list => {
            beforeRestore = Date.now();
            const p = plan(rec, ws, list);
            const lines = [];
            for (const c of p.extra) lines.push(...luaFor(c.a, { m: 1 }, c));
            for (const m of p.move) lines.push(...luaFor(m.from.a, m.to, m.from));
            if (!(ws > 0)) {
                lines.push(`hl.dispatch(hl.dsp.focus({ workspace = ${rec.ws} }))`);
                const f = p.move.find(m => m.to.a === rec.f && !m.to.m);
                if (f) lines.push(`hl.dispatch(hl.dsp.focus({ window = "address:${f.from.a}" }))`);
            }
            run(lines);
            tidy.moves = p.move;
            tidy.restart();
            if (reopen) launch(p.missing, list);
        });
    }

    // Tiled windows take their place from the order they joined the desktop. Where that
    // differs from back then, take them out and put them back in reading order.
    Timer {
        id: tidy
        property var moves: []
        interval: 450
        onTriggered: root.look(list => {
            const now = {};
            for (const c of root.shape(list)) now[c.a] = c;
            const by = {};
            for (const m of moves) {
                if (!m.to.f && !m.to.m && now[m.from.a]) { by[m.to.ws] = by[m.to.ws] ?? []; by[m.to.ws].push({ to: m.to.g, now: now[m.from.a].g, a: m.from.a }); }
            }
            const reading = k => (x, y) => x[k][1] - y[k][1] || x[k][0] - y[k][0];
            const lines = [];
            for (const id in by) {
                const want = by[id].slice().sort(reading("to")), have = by[id].slice().sort(reading("now"));
                if (want.every((w, i) => w.a === have[i].a)) continue;
                for (const place of ['"special:rewind"', id])
                    for (const w of want) lines.push(`hl.dispatch(hl.dsp.window.move({ window = "address:${w.a}", workspace = ${place}, follow = false }))`);
            }
            root.run(lines);
        })
    }

    // Reopened apps are put in place when their window shows up
    property var pending: []
    property var knownBefore: ({})
    function launch(missing, list) {
        const known = {};
        for (const c of list) known[c.address] = true;
        knownBefore = known;
        const wait = [];
        for (const w of missing) {
            const e = DesktopEntries.heuristicLookup(w.c);
            if (!e) continue;
            wait.push({ w, until: Date.now() + 25000 });
            e.execute();
        }
        pending = wait;
    }
    function placeLaunched(list) {
        if (!pending.length) return;
        const left = pending.filter(p => p.until > Date.now());
        for (const c of list) {
            if (knownBefore[c.address] || !c.mapped) continue;
            const i = left.findIndex(p => p.w.c === c.class);
            if (i < 0) continue;
            knownBefore[c.address] = true;
            run(luaFor(c.address, left[i].w, null));
            left.splice(i, 1);
        }
        pending = left;
    }

    signal playAsked()
    property var want: null            // { day, time } to open at, instead of now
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
            lister.running = true;
        }
        open = !open;
    }
    Connections {
        target: GlobalStates
        function onOverviewOpenChanged() { if (GlobalStates.overviewOpen) root.open = false; }
        function onLauncherOpenChanged() { if (GlobalStates.launcherOpen) root.open = false; }
    }

    IpcHandler {
        target: "rewind"
        function toggle(): void { root.toggle(); }
        // Open at a moment: `rewind at 2026-12-21 14:30`
        function at(day: string, time: string): void {
            root.want = { day, time };
            root.open = false;
            root.toggle();
        }
        function play(): void { if (!root.open) root.toggle(); root.playAsked(); }
        function status(): string {
            return JSON.stringify({ days: root.days, records: root.today.length, windows: root.today[root.today.length - 1]?.w.length ?? 0 });
        }
        // What restoring a moment (minutes ago) would do, without doing it
        function plan(minutes: int, ws: int): string {
            const r = root.today[root.indexAt(root.today, Date.now() - minutes * 60000)];
            if (!r) return "nothing recorded then";
            const p = root.plan(r, ws, root.clients);
            return JSON.stringify({ move: [].concat(...p.move.map(m => root.luaFor(m.from.a, m.to, m.from))), missing: p.missing.map(w => w.c), minimise: p.extra.map(w => w.c) });
        }
        // Put one desktop back to how it was at a unix time in ms
        function desktop(ms: string, ws: int, reopen: bool): void {
            if (ws > 0) root.restore(root.today[root.indexAt(root.today, Number(ms))], ws, reopen);
        }
    }
}








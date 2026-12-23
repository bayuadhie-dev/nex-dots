import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.services
import qs.theme

// Nexus (SUPER+Space): one thing in the middle, what it is connected to around it, the other twelve
// features on the rim like the hours of a clock. Click something for a menu beside it (rowsOf);
// its first row puts it in the middle. The path walked so far is on the left.
// Drag one thing onto another to do something with both: see join().
PanelWindow {
    id: win

    // one panel per monitor, never moved: see AtriumView and Monitors
    required property string modelData
    readonly property bool gone: Monitors.gone.includes(modelData)
    readonly property bool open: Nexus.open && Nexus.screen === monName && !gone
    property bool shown: false
    property string monName: ""
    property real sw: 1920
    property real sh: 1200
    function measure() { const m = Monitors.table[modelData]; if (m?.screen) { monName = m.name; sw = m.screen.width; sh = m.screen.height; } }
    onGoneChanged: if (gone) { if (Nexus.screen === monName) Nexus.open = false; shown = false; }

    screen: Monitors.table[modelData].screen
    visible: (open || shown) && !gone
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    mask: Region { item: win.shown ? root : null }
    WlrLayershell.namespace: "quickshell:nex-nexus"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: !open || Nexus.blank ? WlrKeyboardFocus.None : keysHold.running ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand
    Timer { id: keysHold; interval: 600; running: win.open }

    readonly property real cx: sw / 2
    readonly property real cy: sh * 0.465
    readonly property real rim: sh * 0.4

    // ── the scene ───────────────────────────────────────────────────────
    // a slot: { id, node, ring, x, y, tx, ty, r, tr, o, side, tag }; positions from the middle
    readonly property int most: 104
    property var slots: Array.from({ length: most }, () => ({ id: "", node: null, ring: 0, x: 0, y: 0, tx: 0, ty: 0, r: 0, tr: 0, o: 0, seed: Math.random() * 6.28 }))
    property var lines: []           // { a, b, live, soft }: slots
    property string focus: ""
    property var past: []            // where back() goes
    property int turn: 0             // number of the last request; older answers are ignored
    property string hot: ""          // id under the pointer
    property string sel: ""          // id that was clicked or chosen with the arrows
    property bool menu: false        // its menu is open
    property int row: 0
    property var names: ({ core: "Computer" })      // of the places in `past`
    property int beats: 0
    property real start: -Math.PI / 2
    property string shape: ""
    readonly property var middle: { beats; return find(focus); }
    readonly property var pointed: { beats; return find(hot); }
    readonly property var chosen: { beats; return find(sel); }
    readonly property var told: (menu ? chosen : pointed ?? chosen) ?? middle     // the panel on the left is about this one

    function slotOf(id) { return id ? slots.find(s => s.id === id && s.node) ?? null : null; }
    function hour(id) { return id.startsWith("feat:") ? Nexus.twelve.findIndex(f => "feat:" + f.key === id) : -1; }
    function find(id) {
        const s = slotOf(id);
        if (s) return s.node;
        if (id && id.startsWith("pid:")) {
            const q = swarm.find(w => "pid:" + w[0] === id);
            if (q) return { id: id, kind: "pid", name: q[3], pid: q[0], app: q[2], live: q[1], facts: [["Number", String(q[0])], ["App", q[2].replace("@system", " (system)")], ["Processor", Math.round(q[1] / Math.max(1, SystemStats.coreUsage.length) * 100) + "%"]] };
        }
        const h = hour(id ?? "");
        return h >= 0 ? { id: id, kind: "feat", name: Nexus.twelve[h].name, facts: [["Now", Nexus.twelve[h].say()]] } : null;
    }
    // ── the belt: every process a dot, those of one app side by side ─────
    property var swarm: []
    property var feed: []
    readonly property real beltAt: sh * 0.347
    readonly property real beltTurn: clock * 0.006
    function beltAngle(i) { return i / Math.max(1, swarm.length) * 2 * Math.PI - Math.PI / 2; }
    function tint() {
        const n = find(menu ? sel : hot || sel) ?? (focus === "core" ? null : middle), app = n?.app ?? "", pid = n?.kind === "pid" || n?.kind === "claude" ? n.pid : -1;
        for (let i = 0; i < 300; i++) {
            const it = belt.itemAt(i), q = swarm[i];
            if (!it) continue;
            it.visible = q !== undefined;
            if (!q) continue;
            const mine = app !== "" && q[2] === app, a = beltAngle(i), z = q[0] === pid ? 8 : mine ? 5 : 2.5 + 3.5 * Math.min(1, Math.sqrt(q[1]));
            it.width = it.height = z; it.radius = z / 2;
            it.x = Math.cos(a) * beltAt - z / 2; it.y = Math.sin(a) * beltAt - z / 2;
            it.opacity = mine || q[0] === pid ? 1 : (app ? 0.16 : 0.26) + 0.7 * Math.min(1, Math.sqrt(q[1]));
        }
    }
    onHotChanged: tint()
    onSelChanged: tint()
    onMenuChanged: tint()

    function big(n, ring) {
        if (ring === 0) return n.kind === "core" ? sh * 0.03 : 44;
        const k = { desk: 25, win: 21, app: 15 + 9 * (n.weight ?? 0), hub: 22, dir: 19, file: 17, claude: 21, port: 16, link: 18, dev: 17, pid: 9, host: 12, feat: 22, cmd: 20, launch: 20 }[n.kind] ?? 16;
        return ring === 1 ? k : k * 0.8;
    }

    function take(d) {
        if (d.n !== turn) return;
        swarm = d.swarm; feed = d.feed;
        const moved = d.focus !== focus, was = slotOf(focus), next = slotOf(d.focus);
        const ring = n => n.id === d.focus ? 0 : n.up === d.focus ? 1 : 2;
        const nodes = d.nodes.slice(0, most - 6);
        const sign = d.focus + "|" + nodes.map(n => n.id + ">" + n.up).join(" ");
        if (moved) {
            // turn the new picture so that where we came from stays on its side
            const back = nodes.find(n => n.id === focus && n.up === d.focus);
            start = -Math.PI / 2;
            if (was && next && back) { place(nodes, d.focus); start += Math.atan2(was.y - next.y, was.x - next.x) - spots[back.id].a; }
            focus = d.focus;
            hot = ""; sel = ""; menu = false;
            armed = "";
        }
        if (sign !== shape) {
            shape = sign;
            place(nodes, d.focus);
            const alive = new Set(nodes.map(n => n.id));
            for (const s of slots) if (s.node && !alive.has(s.id)) { s.id = ""; s.tr = 0; s.fade = true; }
            for (const n of nodes) {
                let s = slotOf(n.id);
                if (!s) {
                    s = slots.find(q => !q.node) ?? slots.find(q => q.fade);
                    if (!s) continue;
                    const u = slotOf(n.up);
                    s.id = n.id; s.x = u?.x ?? 0; s.y = u?.y ?? 0; s.r = 0; s.o = 0;
                }
                const p = spots[n.id];
                s.fade = false; s.node = n; s.ring = ring(n); s.tx = p.x; s.ty = p.y; s.a = p.a; s.tr = big(n, s.ring);
            }
        } else for (const n of nodes) { const s = slotOf(n.id); if (s) { s.node = n; s.tr = big(n, s.ring); } }
        const l = [];
        for (const n of nodes) if (n.up) { const a = slotOf(n.up), b = slotOf(n.id); if (a && b) l.push({ a: a, b: b, live: n.live ?? 0, soft: false }); }
        for (const [x, y, live] of d.links) { const a = slotOf(x), b = slotOf(y); if (a && b) l.push({ a: a, b: b, live: live, soft: true }); }
        lines = l.slice(0, 160);
        const m = nodes.find(n => n.id === d.focus);
        if (m && m.kind === "then") m.name = Qt.formatTime(new Date(then), Time.use24h ? "HH:mm" : "h:mm");
        if (m && m.kind !== "core" && names[m.id] !== nameOf(m)) names = Object.assign({}, names, { [m.id]: nameOf(m) });
        if (sel && !find(sel)) { sel = ""; menu = false; }
        beats++;
        paint();
        speak();
        tint();
    }
    Connections { target: Nexus; enabled: win.open; function onHeard(o) { win.take(o); } }

    property var spots: ({})
    function place(nodes, mid) {
        const out = {}, first = nodes.filter(n => n.up === mid), kids = {};
        for (const n of nodes) if (n.up && n.up !== mid) kids[n.up] = (kids[n.up] ?? []).concat([n]);
        out[mid] = { x: 0, y: 0, a: 0 };
        const deep = Object.keys(kids).length > 0, crowd = !deep && first.length > 15;
        const share = n => Math.max(deep ? 2.4 : 1, (kids[n.id]?.length ?? 0) * 0.8), all = first.reduce((s, n) => s + share(n), 0) || 1;
        let a = start - (first.length ? share(first[0]) / all * Math.PI : 0);
        first.forEach((n, i) => {
            const w = share(n) / all * 2 * Math.PI, m = a + w / 2, r = sh * (deep ? 0.18 : crowd ? (i % 2 ? 0.2 : 0.305) : 0.25);
            out[n.id] = { x: Math.cos(m) * r, y: Math.sin(m) * r, a: m };
            const k = kids[n.id] ?? [], span = Math.min(w * 0.94, k.length * 0.3);
            k.forEach((c, j) => { const b = m + ((j + 0.5) / k.length - 0.5) * span; out[c.id] = { x: Math.cos(b) * sh * 0.3, y: Math.sin(b) * sh * 0.3, a: b }; });
            a += w;
        });
        spots = out;
    }

    function hide(t) { return Nexus.blank ? "•".repeat(Math.min(10, String(t).length)) : t; }
    function nameOf(n) { return ["win", "file", "dir", "host", "find", "claude"].includes(n.kind) ? hide(n.name) : n.name; }
    function glyphOf(n) {
        if (n.glyph) return n.glyph;
        if (n.kind === "feat") return Nexus.twelve[hour(n.id)]?.icon ?? "";
        return n.kind === "win" || n.kind === "app" || n.kind === "launch" ? AppGlyph.glyph("", n.cls, "", "") : "";
    }

    // names: the important ones first, those that would lie over another are left out until pointed at
    function speak() {
        const said = [], hits = b => said.some(q => b.x < q.x + q.w && q.x < b.x + b.w && b.y < q.y + q.h && q.y < b.y + b.h);
        for (let i = 0; i < 12; i++) { const p = hourAt(i); said.push({ x: p.x - 46, y: p.y - 30, w: 92, h: 86 }); }
        for (const s of slots) if (s.node && !s.fade) said.push({ x: s.tx - s.tr * 0.8, y: s.ty - s.tr * 0.8, w: s.tr * 1.6, h: s.tr * 1.6 });
        for (const s of slots.filter(q => q.node && !q.fade).sort((a, b) => a.ring - b.ring || (b.node.kind === "win") - (a.node.kind === "win"))) {
            const c = Math.cos(s.a), w = Math.min(s.ring === 1 ? 150 : 130, nameOf(s.node).length * 6.9 + 4);
            s.side = s.ring === 0 || (s.ring === 1 && lines.some(l => l.a === s && !l.soft)) ? "d" : c > 0.42 ? "r" : c < -0.42 ? "l" : Math.sin(s.a) < 0 && s.ring === 2 ? "u" : "d";
            const b = { w: w, h: 15, x: s.side === "r" ? s.tx + s.tr + 7 : s.side === "l" ? s.tx - s.tr - 7 - w : s.tx - w / 2, y: s.side === "u" ? s.ty - s.tr - 20 : s.side === "d" ? s.ty + s.tr + 5 : s.ty - 7.5 };
            s.tag = s.ring > 0 && !hits(b);
            if (s.tag) said.push(b);
        }
    }

    // ── motion ──────────────────────────────────────────────────────────
    property real clock: 0
    property real t: 0               // 0 closed, 1 open
    property int second: 0
    property real lampX: 0
    property real lampY: 0
    property real busy: 0
    property int frames: 0
    property real framesFor: 0
    function hourAt(i) { const a = (i + 1) / 12 * 2 * Math.PI - Math.PI / 2; return { x: Math.cos(a) * rim, y: Math.sin(a) * rim }; }
    function paint() {
        for (let i = 0; i < most; i++) { const it = dots.itemAt(i); if (it) it.node = slots[i].node; }
    }
    function step(dt) {
        clock = (clock + dt) % 3600;
        second = new Date().getSeconds();
        const e = Math.min(1, dt * 6.5), px = pointer.mouseX / sw * 2 - 1, py = pointer.mouseY / sh * 2 - 1;
        lampX += (px - lampX) * Math.min(1, dt * 4); lampY += (py - lampY) * Math.min(1, dt * 4);
        busy += ((middle?.live ?? 0) - busy) * Math.min(1, dt * 2);
        for (let i = 0; i < most; i++) {
            const s = slots[i], it = dots.itemAt(i);
            if (!it) continue;
            if (!s.node) { if (it.visible) it.visible = false; continue; }
            s.x += (s.tx - s.x) * e; s.y += (s.ty - s.y) * e;
            s.r += (s.tr - s.r) * e;
            s.o += ((s.fade ? 0 : 1) - s.o) * Math.min(1, dt * (s.fade ? 12 : 7));
            if (s.fade && s.o < 0.02) { s.node = null; s.fade = false; it.node = null; it.visible = false; continue; }
            // floats a little, and the outer ring moves against the pointer: depth
            const f = s.ring ? 2.2 : 0, k = s.ring * -7;
            s.px = cx + s.x * t + Math.sin(clock * 0.7 + s.seed) * f + lampX * k;
            s.py = cy + s.y * t + Math.cos(clock * 0.6 + s.seed * 2) * f + lampY * k;
            if (carried === s && carrying) { s.px = pointer.mouseX; s.py = pointer.mouseY; }
            it.visible = true;
            it.x = s.px; it.y = s.py; it.r = s.r; it.side = s.side ?? "d"; it.ring = s.ring;
            it.hot = s.id === hot || s.id === sel; it.tag = (s.tag ?? false) || it.hot; it.from = past.length > 0 && s.id === past[past.length - 1];
            it.opacity = s.o * t * (carrying && carried !== s && !(s.id === over) && !fits(s) ? 0.25 : menu && s.id !== sel && s.ring > 0 ? 0.35 : 1);
        }
        for (let i = 0; i < 160; i++) {
            const w = wires.itemAt(i), b = beads.itemAt(i), l = lines[i];
            if (!w || !b) continue;
            const ok = l && l.a.node && l.b.node && !l.a.fade && !l.b.fade && l.a.px !== undefined && l.b.px !== undefined;
            if (!ok) { w.visible = b.visible = false; continue; }
            const dx = l.b.px - l.a.px, dy = l.b.py - l.a.py, len = Math.hypot(dx, dy) || 1, ux = dx / len, uy = dy / len;
            const from = (l.a.ring === 0 && focus === "core" ? sh * 0.088 : l.a.r) + 4, long = len - from - l.b.r - 4;
            if (long < 2) { w.visible = b.visible = false; continue; }
            const eye = menu ? sel : hot || sel, near = eye && (l.a.id === eye || l.b.id === eye);
            w.visible = true;
            w.x = l.a.px + ux * from; w.y = l.a.py + uy * from; w.width = long; w.rotation = Math.atan2(dy, dx) * 180 / Math.PI;
            w.opacity = Math.min(l.a.o, l.b.o) * t * (carrying ? 0.08 : near ? 0.9 : l.soft ? 0.1 : 0.24);
            // a bead runs along a line where something is going on
            b.visible = l.live > 0.015 && !carrying;
            if (b.visible) {
                const p = (clock * (0.25 + 0.6 * Math.min(1, l.live)) + l.b.seed) % 1, q = from + long * (l.soft ? p : 1 - p);
                b.x = l.a.px + ux * q - 2; b.y = l.a.py + uy * q - 2; b.opacity = t * Math.min(1, 6 * Math.min(p, 1 - p)) * (near ? 1 : 0.8);
            }
        }
    }
    function sing() {
        const v = Cava.values, r = globe.half * 1.07;
        for (let i = 0; i < 64; i++) {
            const it = tones.itemAt(i);
            if (!it) continue;
            const x = v[i] ?? 0;
            it.visible = x > 0.02;
            if (!it.visible) continue;
            const a = (i + 0.5) / 64 * 2 * Math.PI + Math.PI / 2;
            it.x = cx + Math.cos(a) * r; it.y = cy + Math.sin(a) * r - 1; it.rotation = a * 180 / Math.PI;
            it.width = 2 + x * sh * 0.045; it.opacity = t * (0.35 + 0.6 * x);
        }
    }
    readonly property bool loud_: Cava.values.length > 0
    onLoud_Changed: if (!loud_) sing()
    Connections { target: Cava; enabled: win.shown; function onValuesChanged() { win.sing(); } }

    FrameAnimation { running: win.shown; onTriggered: { win.frames++; win.framesFor += frameTime; win.step(Math.min(0.05, frameTime)); } }

    // ── the clock can be turned back ────────────────────────────────────
    // twelve hours of Rewind's records, on a dial of twelve hours: every minute has its own place
    readonly property real dial: sh * 0.4575
    property var hist: []
    property var marks: []           // how much happened in every five minutes, by place on the dial; -1 off
    property double then: 0          // the moment looked at, ms
    readonly property bool earlier: focus === "then"
    property bool timing: false
    property int gap: 0              // minutes back
    readonly property var held: { then; hist; return stateAt(then); }
    function stateAt(ms) {
        const i = Rewind.indexAt(hist, ms), q = hist[i];
        return q ? { q: q, on: ms <= q.e + Rewind.hole } : null;
    }
    function gather() {
        const now = Date.now(), old = Rewind.keyOf(now - 12 * 3600000), l = [];
        if (old !== Rewind.todayKey && Rewind.days.includes(old)) l.push(...Rewind.read(old));
        hist = l.concat(Rewind.today);
        const m = Array(144).fill(-1), at = ms => { const d = new Date(ms); return Math.floor(((d.getHours() % 12) * 60 + d.getMinutes()) / 5) % 144; };
        for (const q of hist) for (let x = Math.max(q.t, now - 715 * 60000); x <= Math.min(now, q.e + 60000); x += 300000) m[at(x)] = Math.max(0, m[at(x)]);
        for (const q of hist) if (q.t > now - 715 * 60000) m[at(q.t)] = Math.max(0, m[at(q.t)]) + 1;
        marks = m;
    }
    function dialAngle(ms) { const d = new Date(ms); return ((d.getHours() % 12) * 60 + d.getMinutes()) / 720 * 2 * Math.PI - Math.PI / 2; }
    function turnTo(x, y) {
        const d = new Date(), m = (Math.atan2(y - cy, x - cx) / (2 * Math.PI) + 0.25 + 1) % 1 * 720;
        let g = Math.round(((d.getHours() % 12) * 60 + d.getMinutes() - m + 720) % 720);
        if (gap < 200 && g > 520) g = 0; else if (gap > 520 && g < 200) g = 715;      // not past now, nor past twelve hours
        goBack(g);
    }
    function goBack(minutes) {
        gap = Math.max(0, Math.min(715, minutes));
        if (gap < 3) { gap = 0; if (earlier || late.running) { late.stop(); const i = past.lastIndexOf("then"); if (i >= 0) past = past.slice(0, i); menu = false; back(); } return; }
        then = Date.now() - gap * 60000;
        if (!late.running) late.start();
    }
    function thenOf() {
        const h = held;
        return { at: then / 1000, on: h?.on ?? false, same: h?.q.i === Rewind.instance, ws: h?.q.ws ?? 0, f: h?.q.f ?? "", wins: h?.on ? h.q.w : [] };
    }
    Timer {
        id: late
        interval: 45
        onTriggered: {
            if (!win.open || !win.gap) return;
            if (win.earlier) { win.request({ focus: "then" }); return; }
            win.menu = false;
            win.focusOn("then");
        }
    }

    // ── going around ────────────────────────────────────────────────────
    function request(o) { turn++; o.n = turn; if (o.focus === "then") o.then = thenOf(); else gap = 0; Nexus.ask(o); }
    function focusOn(id) {
        if (!id || id === focus) return;
        const i = past.indexOf(id);
        if (i >= 0) past = past.slice(0, i);           // somewhere we have been: the path gets shorter
        else if (id === "core") past = [];
        else if (focus && !focus.startsWith("find:")) past = past.concat([focus]).slice(-40);
        if (query && !id.startsWith("find:")) { quiet = true; query = ""; quiet = false; }
        request({ focus: id });
    }
    function back() {
        if (menu) { menu = false; armed = ""; return true; }
        if (query) { query = ""; return true; }
        if (!past.length) return false;
        focusOn(past[past.length - 1]);
        return true;
    }

    // typing: names, or a verb and a name ("mute spotify", "volume chrome 40")
    property string query: ""
    property bool quiet: false
    readonly property var verbs: ({ go: "go", close: "close", quit: "end", end: "end", mute: "mute", pin: "pin", hide: "min", send: "claude", share: "beam", volume: "volume" })
    readonly property var order: {
        const w = query.trim().split(/\s+/), v = w.length > 1 ? verbs[w[0].toLowerCase()] : undefined;
        if (!v) return { verb: "", rest: query.trim(), amount: -1 };
        const n = v === "volume" && w.length > 2 && /^\d{1,3}%?$/.test(w[w.length - 1]) ? Math.min(100, parseInt(w.pop())) : -1;
        return { verb: v, rest: w.slice(1).join(" "), amount: n };
    }
    onQueryChanged: { armed = ""; menu = false; sel = ""; if (!quiet) { if (query.trim()) typed.restart(); else { typed.stop(); if (past.length) focusOn(past[past.length - 1]); else request({ focus: "core" }); } } }
    Timer { id: typed; interval: 70; onTriggered: { if (win.focus && !win.focus.startsWith("find:") && win.past[win.past.length - 1] !== win.focus) win.past = win.past.concat([win.focus]).slice(-40); win.request({ focus: "find:" + win.order.rest }); } }
    function best() {
        const l = slots.filter(s => s.node && !s.fade && s.node.up === focus).map(s => s.node);
        const list = shape.split("|").slice(1).join("|");
        l.sort((a, b) => list.indexOf(a.id + ">") - list.indexOf(b.id + ">"));
        return (order.verb ? l.find(n => actsOf(n).some(a => a.key === order.verb) || (order.verb === "volume" && n.sound)) : l[0]) ?? null;
    }
    function enter() {
        if (query) {
            if (!focus.startsWith("find:") || typed.running) return;
            const n = chosen ?? best();
            if (!n) { say("Nothing here can do that"); return; }
            if (order.verb === "volume") { if (n.sound && order.amount >= 0) { loud(n, order.amount / 100); say(n.name + "  " + order.amount + "%"); } return; }
            const a = order.verb ? actsOf(n).find(q => q.key === order.verb) : null;
            if (order.verb && !a) { say("Nothing here can do that"); return; }
            if (a) perform(a, n); else primary(n);
            return;
        }
        if (menu) { const a = rows[row]; if (a && chosen) perform(a, chosen); return; }
        if (chosen && isButton(chosen)) primary(chosen); else choose(sel || focus);
    }
    function isButton(n) { return ["feat", "cmd", "launch"].includes(n.kind); }

    // ── the menu ────────────────────────────────────────────────────────
    readonly property var rows: menu && chosen ? rowsOf(chosen) : []
    property real menuX: 0
    property real menuY: 0
    function rowsOf(n) {
        const l = actsOf(n);
        if (n.id !== focus && n.kind !== "gone") l.unshift({ key: "in", name: n.kind === "dir" ? "Look inside" : "Show connections", icon: n.kind === "dir" ? "folder_open" : "hub", run: () => focusOn(n.id), danger: false });
        return l;
    }
    function choose(id) {
        const n = find(id);
        if (!n) return;
        let s = slotOf(id);
        const many = rowsOf(n).length, at = swarm.findIndex(w => "pid:" + w[0] === id);
        if (!s && at >= 0) { const a = beltAngle(at) + beltTurn; s = { tx: Math.cos(a) * beltAt, ty: Math.sin(a) * beltAt, tr: 6 }; }
        armed = ""; row = 0; sel = id; menu = many > 0;
        if (!s || !many) return;
        const w = 248, h = many * 40 + 12, r = id === "core" ? sh * 0.09 : s.tr, x = cx + s.tx, y = cy + s.ty;
        menuX = x + r + 16 + w < sw - 20 && s.tx > -sh * 0.12 ? x + r + 16 : x - r - 16 - w;
        menuY = Math.max(20, Math.min(sh - h - 90, y - 26));
    }
    function primary(n) { const a = actsOf(n)[0]; if (a && !a.danger) perform(a, n); else focusOn(n.id); }
    // what cannot be undone is asked for twice
    property string armed: ""
    Timer { id: disarm; interval: 3000; onTriggered: win.armed = "" }
    function perform(a, n) {
        if (a.danger && armed !== n.id + a.key) { armed = n.id + a.key; disarm.restart(); if (!menu) say("Again to " + a.name.toLowerCase() + ": " + nameOf(n)); return; }
        armed = "";
        menu = false;
        a.run();
    }

    property var downs: []
    function rate(b) { return b >= 1048576 ? (b / 1048576).toFixed(1) + " MB" : Math.round(b / 1024) + " KB"; }
    Timer { running: win.shown; interval: SystemStats.interval; repeat: true; onTriggered: win.downs = win.downs.slice(-29).concat([SystemStats.netDown]) }

    // ── what can be done ────────────────────────────────────────────────
    function top_(n) { return Hyprland.toplevels.values.find(q => Dock.addressOf(q) === n.address) ?? null; }
    function leave(fn, wait) { Nexus.open = false; after.fn = fn; after.interval = wait ?? 60; after.restart(); }
    Timer { id: after; property var fn: null; onTriggered: { const f = fn; fn = null; if (f) f(); } }
    function sh_(...a) { Quickshell.execDetached(a); }
    function go(n) { const q = top_(n); if (!q) { say("That window is gone"); return; } Nexus.open = false; hand.goal = q; hand.restart(); }
    function loud(n, v) { Nexus.ask({ volume: [n.app, v] }); }
    function pin(n) {
        Nexus.open = false;
        Cutout.add({ address: n.address, class: n.cls, size: n.size }, 0, 0, n.size[0], n.size[1], monName);
    }
    function toMin(n) { Hyprland.dispatch(`hl.dsp.window.move({ window = "address:${n.address}", workspace = "special:minimized", follow = false })`); say("Minimised"); }
    function dive(p) { Cosmos.blank = false; Cosmos.toggle(); after.fn = () => Cosmos.view?.travel(p); after.interval = 1300; after.restart(); }
    function tower(k) { Metropolis.toggle(); after.fn = () => Metropolis.view?.point(k); after.interval = 1500; after.restart(); }
    function share(p) { sh_("sh", "-c", 'printf "file://%s\\r\\n" "$(python3 -c "import sys,urllib.parse;print(urllib.parse.quote(sys.argv[1]))" "$1")" | wl-copy -t text/uri-list', "nexus", p); leave(() => Beam.toggle(), 350); }
    function claude(p) { leave(() => sh_("qs", "-c", "nex", "ipc", "call", "claude", "file", p)); }
    function copy(s) { sh_("wl-copy", "--", s); say("Copied"); }
    function actsOf(n) {
        const l = [], add = (key, name, icon, run, danger) => l.push({ key: key, name: name, icon: icon, run: run, danger: danger ?? false });
        const mute = () => { if (n.sound) add("mute", n.sound.mute ? "Unmute" : "Mute", n.sound.mute ? "volume_up" : "volume_off", () => Nexus.ask({ mute: n.app })); };
        const call = (...c) => leave(() => sh_("qs", "-c", "nex", "ipc", "call", ...c), 250);
        switch (n.kind) {
        case "core":
            add("overview", "Overview", "grid_view", () => call("overview", "toggle"));
            add("settings", "Settings", "settings", () => call("settings", "toggle"));
            add("keys", "Shortcuts", "keyboard", () => call("cheatsheet", "toggle"));
            add("power", "Lock, sleep, shut down", "power_settings_new", () => call("session", "toggle"));
            break;
        case "win":
            add("go", "Go there", "arrow_outward", () => go(n));
            mute();
            if (!n.hid) add("pin", "Pin on the screen", "push_pin", () => pin(n));
            if (!n.hid) add("min", "Minimise", "minimize", () => toMin(n));
            if (!n.hid) for (const w of Hyprland.workspaces.values.filter(q => q.id > 0 && q.id !== n.ws).slice(0, 4))
                add("to" + w.id, "Move to " + (w.name && w.name !== String(w.id) ? w.name : "desktop " + w.id), "move_item", () => { Hyprland.dispatch(`hl.dsp.window.move({ window = "address:${n.address}", workspace = ${w.id}, follow = false })`); say("Moved"); });
            add("close", "Close", "close", () => { const q = top_(n); if (q) Dock.closeWindow(q); say("Asked to close"); }, true);
            break;
        case "app": {
            const w = slots.map(s => s.node).find(q => q?.kind === "win" && q.app === n.app);
            const tl = w ? null : Hyprland.toplevels.values.find(q => q.lastIpcObject?.pid && find("pid:" + q.lastIpcObject.pid)?.app === n.app);
            if (w || tl) add("go", "Go there", "arrow_outward", () => { if (w) go(w); else { Nexus.open = false; hand.goal = tl; hand.restart(); } });
            add("city", "Show in Metropolis", "location_city", () => tower(n.app));
            mute();
            if (n.canEnd) add("end", "End", "close", () => { Nexus.ask({ end: n.app }); say("Asked to end"); }, true);
            break;
        }
        case "pid": add("app", "Its app", "apps", () => focusOn("app:" + n.app)); add("copy", "Copy number", "content_copy", () => copy(String(n.pid))); break;
        case "dir":
            add("open", "Open", "folder_open", () => leave(() => sh_("xdg-open", n.path)));
            add("cosmos", "What fills it", "bubble_chart", () => dive(n.path));
            add("copy", "Copy path", "content_copy", () => copy(n.path));
            break;
        case "file":
            add("open", "Open", "arrow_outward", () => leave(() => sh_("xdg-open", n.path)));
            add("claude", "Send to Claude", "asterisk", () => claude(n.path));
            add("beam", "Send to a phone", "qr_code_2", () => share(n.path));
            add("copy", "Copy path", "content_copy", () => copy(n.path));
            break;
        case "then":
            if (held?.on) add("restore", "Put the windows back so", "restore", () => { Rewind.restore(held.q, 0, false); leave(() => {}); }, true);
            add("rewind", "Open in Rewind", "history", () => { const d = new Date(then); sh_("qs", "-c", "nex", "ipc", "call", "rewind", "at", Rewind.keyOf(then), Rewind.pad(d.getHours()) + ":" + Rewind.pad(d.getMinutes())); });
            add("now", "Back to now", "update", () => goBack(0));
            break;
        case "desk":
            if (n.past) { add("restore", "Put this desktop back so", "restore", () => { Rewind.restore(held.q, n.num, false); say("Put back"); }, true); break; }
            add("go", "Go there", "arrow_outward", () => leave(() => Hyprland.dispatch(`hl.dsp.focus({ workspace = ${n.num} })`)));
            add("strata", "All desktops", "stacks", () => Strata.toggle());
            break;
        case "claude":
            add("go", "Go there", "arrow_outward", () => go(n));
            add("folder", "Its folder", "folder_open", () => focusOn("dir:" + n.path));
            break;
        case "port":
            add("open", "Open in the browser", "arrow_outward", () => leave(() => sh_("xdg-open", "http://localhost:" + n.port)));
            add("copy", "Copy address", "content_copy", () => copy("http://localhost:" + n.port));
            break;
        case "link": add("copy", "Copy address", "content_copy", () => copy(n.address)); break;
        case "host": add("copy", "Copy address", "content_copy", () => copy(n.name)); break;
        case "hub":
            if (n.id === "hub:out") add("faders", "Faders", "tune", () => Faders.toggle());
            if (n.id === "hub:back") add("city", "Metropolis", "location_city", () => Metropolis.toggle());
            if (n.id === "hub:min") add("hole", "Singularity", "adjust", () => Singularity.toggle());
            break;
        case "feat": add("open", "Open", "arrow_outward", () => Nexus.twelve[hour(n.id)].run()); break;
        case "cmd": add("open", "Do it", "arrow_outward", () => leave(() => sh_("qs", "-c", "nex", "ipc", "call", ...n.ipc), 250)); break;
        case "launch": add("open", "Open", "arrow_outward", () => leave(() => sh_("gtk-launch", n.desktop))); break;
        }
        return l;
    }

    // one thing dropped on another
    function join(a, b) {
        if (!a || !b || a.id === b.id) return null;
        const to = b.id, w = a.kind === "win", f = a.kind === "file", as = (name, run) => ({ name: name, run: run });
        if (w && b.kind === "desk") return as("Move to " + b.name, () => { Hyprland.dispatch(`hl.dsp.window.move({ window = "address:${a.address}", workspace = ${b.num}, follow = false })`); say("Moved to " + b.name); });
        if (w && !a.hid && (to === "hub:min" || to === "feat:singularity")) return as("Swallow it", () => toMin(a));
        if (w && !a.hid && to === "feat:cutout") return as("Pin it on the screen", () => pin(a));
        if (a.sound && (to === "hub:out" || to === "feat:faders")) return as(a.sound.mute ? "Unmute" : "Mute", () => Nexus.ask({ mute: a.app }));
        if ((w || a.kind === "app") && a.app && to === "feat:metropolis") return as("Find its tower", () => tower(a.app));
        if ((f || a.kind === "dir") && to === "feat:cosmos") return as("See it in Cosmos", () => dive(a.path));
        if (f && to === "feat:beam") return as("Send it to a phone", () => share(a.path));
        if (f && b.kind === "file") return as("Compare the two", () => Versus.show([a.path, b.path]));
        if (f && (b.kind === "claude" || b.kind === "win" && /kitty|ghostty|alacritty|foot/i.test(b.cls))) return as("Send it to Claude", () => claude(a.path));
        return null;
    }
    property var carried: null
    property bool carrying: false
    property string over: ""
    readonly property var deal: carrying && over ? join(carried?.node, find(over)) : null
    function fits(s) { return carrying && join(carried?.node, s.node) !== null; }

    // Hyprland ignores a focus request while this panel holds the keyboard: ask until it is there
    Timer {
        id: hand
        property var goal: null
        property int tries: 0
        interval: 80
        repeat: true
        onRunningChanged: if (running) tries = 0
        onTriggered: {
            const q = goal;
            if (!q || win.open || tries++ > 12 || !Hyprland.toplevels.values.includes(q) || (tries > 1 && Hyprland.activeToplevel === q)) { goal = null; stop(); return; }
            if (Dock.isMinimized(q)) Dock.restore(q); else Dock.focusWindow(q);
        }
    }

    function nearest(x, y, but) {
        let id = "", d = 1e9;
        for (const s of slots) {
            if (!s.node || s.fade || s === but || s.px === undefined) continue;
            const q = Math.hypot(s.px - x, s.py - y) - (s.ring === 0 && focus === "core" ? sh * 0.08 : s.r);
            if (q < 9 && q < d) { d = q; id = s.id; }
        }
        for (let i = 0; i < 12; i++) { const p = hourAt(i), q = Math.hypot(cx + p.x - x, cy + p.y - y) - 28; if (q < 9 && q < d) { d = q; id = "feat:" + Nexus.twelve[i].key; } }
        if (!id && !but && swarm.length && Math.abs(Math.hypot(x - cx, y - cy) - beltAt) < 9) {
            const n = swarm.length, a = Math.atan2(y - cy, x - cx) + Math.PI / 2 - beltTurn;
            id = "pid:" + swarm[((Math.round(a / (2 * Math.PI) * n) % n) + n) % n][0];
        }
        return id;
    }
    function onDial(x, y) { return !nearest(x, y, null) && Math.abs(Math.hypot(x - cx, y - cy) - dial) < 16; }
    function walk(dx, dy) {
        const all = slots.filter(s => s.node && !s.fade).map(s => ({ id: s.id, x: s.tx, y: s.ty })).concat(Nexus.twelve.map((f, i) => Object.assign({ id: "feat:" + f.key }, hourAt(i))));
        const me = all.find(q => q.id === (sel || focus)) ?? { x: 0, y: 0 };
        let best = null, d = 1e9;
        for (const q of all) {
            const x = q.x - me.x, y = q.y - me.y, f = x * dx + y * dy, s = Math.abs(x * dy - y * dx);
            if (f > 6 && f + s * 2.2 < d) { d = f + s * 2.2; best = q; }
        }
        if (best) { menu = false; hot = ""; sel = best.id === focus ? "" : best.id; }
    }

    property string said: ""
    Timer { id: hush; interval: 3000; onTriggered: win.said = "" }
    function say(q) { said = q; hush.restart(); }

    property bool counting: false
    onShownChanged: if (shown !== counting) { counting = shown; SystemStats.users += shown ? 1 : -1; }
    onOpenChanged: {
        if (open) {
            outro.stop();
            measure();
            Nexus.view = win;
            for (const s of slots) { s.id = ""; s.node = null; s.fade = false; s.r = 0; s.o = 0; }
            paint();
            lines = []; focus = ""; shape = ""; past = []; hot = ""; sel = ""; menu = false; turn = 0; said = ""; armed = ""; carried = null; carrying = false;
            quiet = true; query = ""; quiet = false;
            gap = 0; then = 0; timing = false; gather();
            clock = 0; frames = 0; framesFor = 0; beats = 0; t = 0;
            root.opacity = 0;
            shown = true;
            keys.forceActiveFocus();
            intro.restart();
        } else if (shown) { intro.stop(); outro.restart(); }
    }
    ParallelAnimation {
        id: intro
        NumberAnimation { target: root; property: "opacity"; to: 1; duration: Ink.medium }
        NumberAnimation { target: win; property: "t"; to: 1; duration: 900; easing.type: Easing.BezierSpline; easing.bezierCurve: Ink.glide }
    }
    SequentialAnimation {
        id: outro
        ParallelAnimation {
            NumberAnimation { target: root; property: "opacity"; to: 0; duration: Ink.medium }
            NumberAnimation { target: win; property: "t"; to: 0.6; duration: Ink.medium; easing.type: Easing.BezierSpline; easing.bezierCurve: Ink.exit }
        }
        ScriptAction { script: win.shown = false }
    }

    function report() {
        const n = slots.filter(s => s.node && !s.fade);
        return JSON.stringify({ mon: monName, shown: shown, blank: Nexus.blank, opacity: root.opacity, fps: Math.round(frames / Math.max(0.001, framesFor)), beats: beats, focus: focus, hot: hot, query: query, order: order, said: said, armed: armed, gap: gap, held: held ? { on: held.on, windows: held.q.w.length } : null, marks: marks.filter(m => m >= 0).length, look: { pane: look.pane !== null && view.hasContent, page: look.page.length, picture: look.picture, panes: look.desk?.panes?.length ?? 0 }, past: past, sel: sel, menu: rows.map(a => a.key), menuAt: [menuX, menuY],
            best: query ? best()?.id ?? "" : "", nodes: n.map(s => ({ id: s.id, ring: s.ring, at: [Math.round(s.px ?? 0), Math.round(s.py ?? 0)], tag: s.tag })), lines: lines.length });
    }
    Component.onCompleted: { measure(); if (!Nexus.view) Nexus.view = win; }
    Component.onDestruction: { if (Nexus.view === win) Nexus.view = null; if (open) Nexus.open = false; if (counting) SystemStats.users--; }

    Item {
        id: keys
        focus: true
        Keys.onPressed: ev => {
            const k = ev.key;
            ev.accepted = true;
            if (k === Qt.Key_PageUp) win.goBack(win.gap + (ev.modifiers & Qt.ShiftModifier ? 60 : 5));
            else if (k === Qt.Key_PageDown) win.goBack(win.gap - (ev.modifiers & Qt.ShiftModifier ? 60 : 5));
            else if (k === Qt.Key_End || k === Qt.Key_Home) win.goBack(0);
            else if (k === Qt.Key_Escape) { if (!win.back()) Nexus.open = false; }
            else if (k === Qt.Key_Return || k === Qt.Key_Enter) win.enter();
            else if (k === Qt.Key_Tab) win.choose(win.sel || win.focus);
            else if (win.menu && (k === Qt.Key_Up || k === Qt.Key_Down)) { win.armed = ""; win.row = (win.row + (k === Qt.Key_Down ? 1 : win.rows.length - 1)) % win.rows.length; }
            else if (k === Qt.Key_Left) win.walk(-1, 0);
            else if (k === Qt.Key_Right) win.walk(1, 0);
            else if (k === Qt.Key_Up) win.walk(0, -1);
            else if (k === Qt.Key_Down) win.walk(0, 1);
            else if (k === Qt.Key_Backspace) { if (win.query) win.query = ev.modifiers & Qt.ControlModifier ? "" : win.query.slice(0, -1); else win.back(); }
            else if (k === Qt.Key_Space && !win.query) return;
            else if (ev.text && ev.text >= " " && !(ev.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) win.query += ev.text;
            else ev.accepted = false;
        }
    }

    Rectangle {
        id: root
        anchors.fill: parent
        visible: win.shown
        color: "#050505"

        // the clock: sixty seconds, twelve hours
        Repeater {
            model: 60
            Rectangle {
                required property int index
                readonly property real a: index / 60 * 2 * Math.PI - Math.PI / 2
                readonly property int late: (win.second - index + 60) % 60
                visible: index % 5 !== 0
                width: 3; height: 3; radius: 1.5
                x: win.cx + Math.cos(a) * win.rim - 1.5
                y: win.cy + Math.sin(a) * win.rim - 1.5
                color: "white"
                opacity: (late < 8 ? 0.9 - late * 0.09 : 0.16) * win.t
            }
        }

        // the dial: twelve hours, five minutes a tick, longer where more happened
        Repeater {
            model: 144
            Rectangle {
                required property int index
                readonly property int n: win.marks[index] ?? -1
                readonly property real a: (index + 0.5) / 144 * 2 * Math.PI - Math.PI / 2
                width: n < 0 ? 2 : 3 + Math.min(9, n * 1.2); height: 1.5
                x: win.cx + Math.cos(a) * win.dial - width / 2; y: win.cy + Math.sin(a) * win.dial - 0.75
                rotation: a * 180 / Math.PI
                color: "white"
                opacity: win.t * (n < 0 ? 0.12 : 0.3 + Math.min(0.5, n * 0.08))
            }
        }
        Rectangle {
            readonly property real a: win.dialAngle(win.gap ? win.then : (win.second, Date.now()))
            width: 16; height: 16; radius: 8
            x: win.cx + Math.cos(a) * win.dial - 8; y: win.cy + Math.sin(a) * win.dial - 8
            z: 4
            color: win.gap ? "white" : "#050505"; border.width: 2; border.color: "white"
            opacity: win.t
            scale: win.timing ? 1.4 : 1
            Behavior on scale { NumberAnimation { duration: Ink.fast; easing.type: Easing.OutBack } }
            LText {
                readonly property bool west: Math.cos(parent.a) < 0
                x: west ? -width - 9 : 25
                visible: win.gap || west || parent.x + x + implicitWidth < gauges.x - 12     // not over the gauges
                anchors.verticalCenter: parent.verticalCenter
                text: win.gap ? Qt.formatTime(new Date(win.then), Time.use24h ? "HH:mm" : "h:mm") : west ? "Drag to go back in time  ↓" : "↑  Drag to go back in time"
                font.pixelSize: 12; font.weight: win.gap ? Font.DemiBold : Font.Normal
                color: win.gap ? "white" : "#8a8a8a"
                style: Text.Outline; styleColor: "#050505"
            }
        }

        // what is playing, around the ball
        Repeater { id: tones; model: 64; Rectangle { visible: false; height: 2; radius: 1; color: "white"; transformOrigin: Item.Left; antialiasing: true } }

        ShaderEffect {
            id: globe
            property real half: win.sh * (win.focus === "core" || win.focus === "" ? 0.088 : 0.058)
            Behavior on half { NumberAnimation { duration: Ink.slow; easing.type: Easing.BezierSpline; easing.bezierCurve: Ink.glide } }
            x: win.cx - width / 2; y: win.cy - height / 2
            width: half * 2.2; height: width
            opacity: win.t
            property real time: win.clock
            property real load: win.busy
            property real ring: win.focus === "core" || win.focus === "" ? 0 : 1
            Behavior on ring { NumberAnimation { duration: Ink.slow } }
            property real px: 1.2 / half
            property vector2d lamp: Qt.vector2d(win.lampX, win.lampY)
            fragmentShader: Quickshell.shellDir + "/shaders/nexus.frag.qsb"
        }

        Item {
            x: win.cx; y: win.cy
            rotation: win.beltTurn * 180 / Math.PI
            opacity: win.t * (win.carrying ? 0.2 : win.menu ? 0.6 : 1)
            scale: 0.85 + 0.15 * win.t
            Repeater { id: belt; model: 300; Rectangle { visible: false; color: "white" } }
        }

        Repeater { id: wires; model: 160; Rectangle { visible: false; height: 1; color: "white"; transformOrigin: Item.Left; antialiasing: true } }
        Repeater { id: beads; model: 160; Rectangle { visible: false; width: 4; height: 4; radius: 2; color: "white" } }

        Repeater {
            id: dots
            model: win.most
            Item {
                id: dot
                property var node: null
                property real r: 0
                property int ring: 0
                property bool hot: false
                property bool tag: false
                property string side: "d"
                property bool from: false
                readonly property string kind: node?.kind ?? ""
                readonly property bool lit: node?.on ?? false
                readonly property bool alarm: node?.alarm ?? false
                readonly property string glyph: node ? win.glyphOf(node) : ""
                visible: false
                z: hot ? 3 : ring === 0 ? 2 : 1

                Rectangle {
                    // windows are square, everything else is round; processes are filled, what is active is white
                    anchors.centerIn: parent
                    visible: dot.kind !== "core"
                    width: dot.r * 2; height: width
                    radius: dot.kind === "win" || dot.kind === "file" ? width * 0.24 : width / 2
                    scale: dot.hot ? 1.14 : 1
                    Behavior on scale { NumberAnimation { duration: Ink.fast; easing.type: Easing.OutBack } }
                    color: dot.alarm ? Ink.danger : dot.lit || dot.kind === "hub" && dot.ring > 0 ? "#f2f2f2" : dot.kind === "pid" ? Qt.rgba(1, 1, 1, 0.3 + 0.7 * (dot.node?.live ?? 0)) : dot.hot ? "#2c2c2c" : "#111111"
                    border.width: dot.ring === 0 ? 2 : 1
                    border.color: dot.hot || dot.ring === 0 ? "white" : dot.node?.hot ? "#e0e0e0" : "#5a5a5a"
                    LIcon {
                        anchors.centerIn: parent
                        visible: name !== "" && dot.r > 8
                        name: dot.glyph
                        size: Math.round(dot.ring === 0 ? 40 : dot.r * 1.05)
                        dots: false
                        filled: true
                        color: dot.alarm || dot.lit || dot.kind === "hub" && dot.ring > 0 ? "#0a0a0a" : "white"
                    }
                    DotText { anchors.centerIn: parent; visible: dot.kind === "desk"; text: dot.node?.num ?? ""; font.pixelSize: dot.ring === 0 ? 48 : 24; font.letterSpacing: 0; color: dot.lit ? "#0a0a0a" : "white" }
                }
                LText {
                    visible: dot.tag && dot.ring > 0 && dot.r > 5
                    text: dot.node ? (dot.from ? "‹ " : "") + win.nameOf(dot.node) : ""
                    width: Math.min(implicitWidth, dot.hot ? 260 : dot.ring === 1 ? 150 : 130)
                    font.pixelSize: 12
                    font.weight: dot.ring === 1 ? Font.Medium : Font.Normal
                    color: dot.hot ? "white" : dot.ring === 1 ? "#dcdcdc" : "#9a9a9a"
                    style: Text.Outline; styleColor: "#050505"
                    x: dot.side === "r" ? dot.r + 7 : dot.side === "l" ? -dot.r - 7 - width : -width / 2
                    y: dot.side === "u" ? -dot.r - 5 - height : dot.side === "d" ? dot.r + 5 : -height / 2
                }
            }
        }

        // the twelve
        Repeater {
            model: Nexus.twelve
            Item {
                id: mark
                required property var modelData
                required property int index
                readonly property string key: "feat:" + modelData.key
                readonly property bool hot: win.hot === key || win.over === key || win.sel === key
                readonly property bool can: win.carrying && win.join(win.carried?.node, win.find(key)) !== null
                readonly property var p: { win.sh; return win.hourAt(index); }
                x: win.cx + p.x * (0.8 + 0.2 * win.t)
                y: win.cy + p.y * (0.8 + 0.2 * win.t)
                opacity: Math.max(0, Math.min(1, win.t * 3 - index * 0.13)) * (win.carrying && !can ? 0.22 : win.menu ? 0.35 : 1)
                Rectangle {
                    anchors.centerIn: parent
                    width: 52; height: 52; radius: 13
                    color: mark.hot ? "white" : mark.can ? "#333333" : "#0e0e0e"
                    border.width: 1; border.color: mark.hot || mark.can ? "white" : "#4a4a4a"
                    scale: mark.hot ? 1.1 : 1
                    Behavior on scale { NumberAnimation { duration: Ink.fast; easing.type: Easing.OutBack } }
                    Behavior on color { ColorAnimation { duration: Ink.fast } }
                    LIcon { anchors.centerIn: parent; name: mark.modelData.icon; size: 26; dots: false; filled: true; color: mark.hot ? "#0a0a0a" : "white" }
                }
                Column {
                    y: 30
                    LText { x: -width / 2; text: mark.modelData.name; font.pixelSize: 12; font.weight: Font.Medium; style: Text.Outline; styleColor: "#050505" }
                    LText { x: -width / 2; text: win.shown ? mark.modelData.say() : ""; font.pixelSize: 11; color: "#8a8a8a"; style: Text.Outline; styleColor: "#050505" }
                }
            }
        }

        MouseArea {
            id: pointer
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: win.carrying || win.timing ? Qt.ClosedHandCursor : win.onDial(mouseX, mouseY) ? Qt.OpenHandCursor : win.hot ? Qt.PointingHandCursor : Qt.ArrowCursor
            property real x0: 0
            property real y0: 0
            property double last: 0
            onPressed: ev => {
                x0 = ev.x; y0 = ev.y;
                if (ev.button === Qt.LeftButton && win.onDial(ev.x, ev.y)) { win.timing = true; win.menu = false; win.turnTo(ev.x, ev.y); return; }
                win.hot = win.nearest(ev.x, ev.y, null);
                win.carried = ev.button === Qt.LeftButton ? win.slotOf(win.hot) : null;
            }
            onPositionChanged: ev => {
                if (win.timing) { win.turnTo(ev.x, ev.y); return; }
                if (win.carried && !win.carrying && Math.hypot(ev.x - x0, ev.y - y0) > 10 && win.carried.ring > 0) { win.carrying = true; win.menu = false; win.sel = ""; }
                if (win.carrying) { win.over = win.nearest(ev.x, ev.y, win.carried); return; }
                const n = win.nearest(ev.x, ev.y, null);
                if (n !== win.hot) win.hot = n;
            }
            onReleased: ev => {
                if (win.timing) { win.timing = false; return; }
                if (win.carrying) {
                    const d = win.deal, s = win.carried;
                    s.x = s.px - win.cx; s.y = s.py - win.cy;      // glides back from here
                    win.carrying = false; win.carried = null; win.over = ""; win.hot = "";
                    if (d) d.run();
                    return;
                }
                win.carried = null;
                if (!win.open) return;
                const again = Date.now() - last < 380 && Math.hypot(ev.x - x0, ev.y - y0) < 8, n = win.find(win.hot);
                last = Date.now();
                if (!n) { if (win.menu || win.sel) { win.menu = false; win.sel = ""; } else if (ev.button === Qt.RightButton) win.back(); return; }
                if (win.isButton(n)) { win.primary(n); return; }
                if (again && n.id === win.sel && n.id !== win.focus) { win.focusOn(n.id); return; }
                if (win.menu && win.sel === n.id) { win.menu = false; return; }
                win.choose(n.id);
            }
            onCanceled: { win.timing = false; win.carrying = false; win.carried = null; win.over = ""; }
            onWheel: ev => {
                if (win.earlier || win.onDial(ev.x, ev.y)) { win.goBack(win.gap + (ev.angleDelta.y > 0 ? -5 : 5)); return; }
                const n = win.pointed ?? win.middle;
                if (!n?.sound) return;
                const v = Math.max(0, Math.min(1, n.sound.volume + (ev.angleDelta.y > 0 ? 0.05 : -0.05)));
                win.loud(n, v); win.say(n.name.slice(0, 40) + "  " + Math.round(v * 100) + "%");
            }
        }

        // left: what it is
        Column {
            id: facts
            x: 44; y: 40; width: Math.max(240, win.cx - win.rim - 110)
            opacity: win.t
            DotText { text: "NEXUS"; font.pixelSize: 40 }
            Item { width: 1; height: 16 }
            // the path: every place is a way back
            Flow {
                width: parent.width; spacing: 6
                Repeater {
                    model: { const l = win.past.filter(p => p !== "core").slice(-4); return ["core"].concat(l, win.focus !== "core" && win.focus ? [win.focus] : []); }
                    Rectangle {
                        id: crumb
                        required property string modelData
                        required property int index
                        readonly property bool here: modelData === win.focus
                        width: crumbText.width + 22; height: 30; radius: 7
                        color: here ? "white" : crumbArea.containsMouse ? "#2a2a2a" : "#141414"
                        border.width: 1; border.color: here ? "white" : "#3a3a3a"
                        LText {
                            id: crumbText
                            x: 11; anchors.verticalCenter: parent.verticalCenter
                            width: Math.min(implicitWidth, 130)
                            text: (crumb.here ? "" : "‹ ") + (crumb.modelData.startsWith("find:") ? "Search" : win.names[crumb.modelData] ?? "")
                            font.pixelSize: 13; color: crumb.here ? "#0a0a0a" : "white"
                        }
                        MouseArea { id: crumbArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onEntered: win.hot = ""; onClicked: win.focusOn(crumb.modelData) }
                    }
                }
            }
            Item { width: 1; height: 24 }
            LLabel { text: ({ core: "This computer", desk: "Desktop", win: "Window", app: "App", pid: "Process", dir: "Folder", file: "File", host: "Address", hub: "Shared by apps", find: "Search", then: "Earlier today", gone: "Closed window", claude: "Claude session", port: "Server", link: "Network", dev: "Device", feat: "Feature", cmd: "Command", launch: "App" })[({ "hub:recent": "file", "hub:claude": "claude", "hub:serve": "port", "hub:near": "dev", "hub:net": "link", "hub:same": "file", "hub:back": "app", "hub:min": "win" })[win.told?.id] ?? win.told?.kind] ?? "" }
            Item { width: 1; height: 6 }
            LText { width: parent.width; text: win.told ? win.nameOf(win.told) : ""; font.pixelSize: 24; font.weight: Font.Medium; wrapMode: Text.Wrap; maximumLineCount: 3 }
            Item { width: 1; height: 14 }
            Repeater {
                model: win.told?.facts?.length ?? 0
                Item {
                    required property int index
                    readonly property var fact: win.told?.facts?.[index] ?? ["", ""]
                    width: parent.width; height: 28
                    LText { id: what; anchors.verticalCenter: parent.verticalCenter; text: parent.fact[0]; font.pixelSize: 13; color: Ink.textDim }
                    LText { anchors { left: what.right; leftMargin: 14; right: parent.right; verticalCenter: parent.verticalCenter } horizontalAlignment: Text.AlignRight; elide: Text.ElideMiddle; text: ["In", "Used by"].includes(parent.fact[0]) ? win.hide(parent.fact[1]) : parent.fact[1]; font.pixelSize: 13; color: "white" }
                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: "#1e1e1e" }
                }
            }
        }

        // left, between: a look at it
        Item {
            id: look
            readonly property bool may: !Nexus.blank || /rwtest/.test((n?.cls ?? "") + (n?.path ?? ""))      // tests show only their own things
            readonly property var n: win.told
            readonly property string ext: (n?.path ?? "").split(".").pop().toLowerCase()
            readonly property var pane: n?.kind === "win" || n?.kind === "claude" ? win.top_(n) : null
            readonly property bool picture: n?.kind === "file" && ["png", "jpg", "jpeg", "webp", "gif", "svg", "bmp"].includes(ext)
            readonly property bool words: n?.kind === "file" && ["code", "docs", "draft"].includes(n.glyph) && !["docx", "doc", "odt", "rtf"].includes(ext)
            readonly property var desk: n?.kind === "desk" ? n : n?.kind === "then" ? win.slots.find(s => s.node?.kind === "desk" && s.node.on)?.node ?? null : null
            readonly property string want: win.shown && may && words ? n.path : ""
            property string page: ""
            x: 44; width: Math.max(240, win.cx - win.rim - 110)
            y: facts.y + facts.height + 24
            height: Math.min(300, news_.y - y - 24)
            visible: height > 90
            opacity: win.t
            onWantChanged: { page = ""; if (want) open_.restart(); }
            Timer { id: open_; interval: 120; onTriggered: { head_.running = false; head_.path = look.want; head_.running = look.want !== ""; } }
            Process { id: head_; property string path: ""; command: ["head", "-c", "1800", "--", path]; stdout: StdioCollector { onStreamFinished: look.page = /[\x00-\x08]/.test(text) ? "" : text.replace(/\t/g, "  ") } }

            Rectangle {
                visible: look.pane !== null && look.may
                readonly property real k: Math.min(look.width / Math.max(1, look.n?.size?.[0] ?? view.sourceSize.width), look.height / Math.max(1, look.n?.size?.[1] ?? view.sourceSize.height))
                width: (look.n?.size?.[0] ?? view.sourceSize.width) * k; height: (look.n?.size?.[1] ?? view.sourceSize.height) * k
                color: "#101010"
                ScreencopyView { id: view; anchors.fill: parent; captureSource: win.shown && !win.gone && look.may ? look.pane?.wayland ?? null : null; live: true }
                Rectangle { anchors.fill: parent; color: "transparent"; border.width: 1; border.color: "#4a4a4a" }
            }
            Image {
                visible: look.picture && look.may
                width: parent.width; height: parent.height
                source: win.shown && look.may && look.picture ? "file://" + look.n.path.split("/").map(encodeURIComponent).join("/") : ""
                sourceSize: Qt.size(800, 600)
                asynchronous: true
                fillMode: Image.PreserveAspectFit
                horizontalAlignment: Image.AlignLeft; verticalAlignment: Image.AlignTop
            }
            Rectangle {
                visible: look.page !== ""
                width: parent.width; height: Math.min(parent.height, page_.implicitHeight + 24); radius: 8; clip: true
                color: "#0f0f0f"; border.width: 1; border.color: "#2c2c2c"
                Text { id: page_; x: 12; y: 12; width: parent.width - 24; text: look.page; textFormat: Text.PlainText; font.family: Ink.mono; font.pixelSize: 11; lineHeight: 1.25; color: "#bdbdbd"; wrapMode: Text.NoWrap; clip: true }
            }
            // a desktop: its windows where they are, or where they were
            Rectangle {
                id: plan
                readonly property var m: Hyprland.monitors.values.find(q => q.id === look.desk?.screen) ?? null
                readonly property real mw: (m?.width ?? 1920) / (m?.scale ?? 1)
                readonly property real mh: (m?.height ?? 1080) / (m?.scale ?? 1)
                readonly property real k: Math.min(look.width / mw, look.height / mh)
                visible: look.desk !== null
                width: mw * k; height: mh * k; radius: 6; clip: true
                color: "#0c0c0c"; border.width: 1; border.color: "#3a3a3a"
                Repeater {
                    model: look.desk?.panes?.length ?? 0
                    Rectangle {
                        id: pane_
                        required property int index
                        readonly property var q: look.desk?.panes?.[index] ?? null
                        readonly property var top_: q && !win.earlier ? Hyprland.toplevels.values.find(w => Dock.addressOf(w) === q.a) ?? null : null
                        z: q?.f ? 1 : 0
                        x: ((q?.g[0] ?? 0) - (plan.m?.x ?? 0)) * plan.k; y: ((q?.g[1] ?? 0) - (plan.m?.y ?? 0)) * plan.k
                        width: (q?.g[2] ?? 0) * plan.k; height: (q?.g[3] ?? 0) * plan.k; radius: 4
                        color: "#1c1c1c"; border.width: 1; border.color: "#7a7a7a"
                        LIcon { anchors.centerIn: parent; name: pane_.q ? AppGlyph.glyph("", pane_.q.c, "", "") : ""; size: Math.min(30, parent.height * 0.4); dots: false; filled: true }
                        ScreencopyView { anchors { fill: parent; margins: 1 } captureSource: win.shown && !win.gone && !Nexus.blank ? pane_.top_?.wayland ?? null : null; live: true }
                    }
                }
            }
        }

        // left, below: what happened lately
        Column {
            id: news_
            x: 44; width: Math.max(240, win.cx - win.rim - 110)
            anchors { bottom: parent.bottom; bottomMargin: 40 }
            opacity: win.t
            LLabel { text: "Lately"; height: 24 }
            Repeater {
                model: win.sh > 1100 ? 9 : 7
                Rectangle {
                    id: news
                    required property int index
                    readonly property var e: win.feed[index] ?? null
                    readonly property bool can: (e?.[3] ?? "") !== ""
                    visible: e !== null
                    width: parent.width; height: 30; radius: 6
                    color: can && newsArea.containsMouse ? "#1d1d1d" : "transparent"
                    opacity: 1 - index * 0.07
                    LIcon { x: 2; anchors.verticalCenter: parent.verticalCenter; name: news.e?.[1] ?? ""; size: 17; filled: true; color: (news.e?.[0] ?? 99) < 15 ? "white" : "#8a8a8a" }
                    LText { x: 30; width: parent.width - 96; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideMiddle; text: win.hide(news.e?.[2] ?? ""); font.pixelSize: 13; color: (news.e?.[0] ?? 99) < 15 ? "white" : "#c4c4c4" }
                    LText { anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter } font.pixelSize: 12; color: Ink.textDim; text: { const s = news.e?.[0] ?? 0; return s < 15 ? "now" : s < 60 ? s + " s" : s < 3600 ? Math.floor(s / 60) + " min" : Math.floor(s / 3600) + " h"; } }
                    MouseArea { id: newsArea; anchors.fill: parent; hoverEnabled: true; cursorShape: news.can ? Qt.PointingHandCursor : Qt.ArrowCursor; onEntered: win.hot = ""; onClicked: if (news.can) win.focusOn(news.e[3]) }
                }
            }
        }

        // right: how the machine is doing
        Column {
            id: gauges
            anchors { right: parent.right; rightMargin: 44; top: parent.top; topMargin: 40 }
            width: Math.max(240, win.cx - win.rim - 110)
            opacity: win.t * (win.menu ? 0.5 : 1)
            readonly property var sky: Weather.current
            readonly property var look: sky ? Weather.describe(sky.code, sky.day) : null
            component Head: Item {
                property alias text: head.text
                property alias value: tail.text
                width: gauges.width; height: 44
                LLabel { id: head; anchors { left: parent.left; bottom: parent.bottom; bottomMargin: 8 } }
                LText { id: tail; anchors { right: parent.right; bottom: parent.bottom; bottomMargin: 5 } font.pixelSize: 13 }
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: "#262626" }
            }
            // a line of dots, as full as the value
            component Gauge: Item {
                id: g
                property string name
                property string value
                property real part: 0
                property bool alarm: false
                property string to: ""
                width: gauges.width; height: 34
                LText { anchors.verticalCenter: parent.verticalCenter; text: g.name; font.pixelSize: 13; color: area.containsMouse && g.to ? "white" : "#b4b4b4" }
                Row {
                    anchors { right: parent.right; rightMargin: 78; verticalCenter: parent.verticalCenter }
                    spacing: 3
                    Repeater { model: 16; Rectangle { required property int index; width: 5; height: 5; radius: 2.5; color: index < Math.round(g.part * 16) ? (g.alarm ? Ink.danger : "white") : "#2c2c2c" } }
                }
                LText { anchors { right: parent.right; verticalCenter: parent.verticalCenter } text: g.value; font.pixelSize: 13; color: g.alarm ? Ink.danger : "white" }
                MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: g.to ? Qt.PointingHandCursor : Qt.ArrowCursor; onEntered: win.hot = ""; onClicked: if (g.to.startsWith("feat:")) win.primary(win.find(g.to)); else if (g.to) win.focusOn(g.to) }
            }
            // the last half minute
            component Trail: Row {
                id: tr
                property var values: []
                property real peak: 1
                property bool down: false
                width: gauges.width; height: 40
                spacing: 3
                Repeater {
                    model: 30
                    Item {
                        required property int index
                        width: (tr.width - 87) / 30; height: tr.height
                        Rectangle { anchors.bottom: parent.bottom; width: parent.width; radius: 1; height: Math.max(2, parent.height * Math.min(1, (tr.values[tr.values.length - 30 + parent.index] ?? 0) / tr.peak)); color: "white"; opacity: 0.25 + 0.75 * parent.index / 29 }
                    }
                }
            }
            Item {
                width: parent.width; height: 62
                DotText { text: Qt.formatTime(win.gap ? new Date(win.then) : Time.now, Time.use24h ? "HH:mm" : "h:mm"); font.pixelSize: 58; y: -8; color: win.gap ? "#8a8a8a" : "white" }
                LIcon { anchors { right: parent.right; verticalCenter: parent.verticalCenter } name: gauges.look?.icon ?? ""; size: 40 }
            }
            Item {
                width: parent.width; height: 22
                LText { text: Qt.formatDate(Time.now, "dddd, d MMMM"); font.pixelSize: 13; color: "#c4c4c4" }
                LText { anchors.right: parent.right; font.pixelSize: 13; color: "#c4c4c4"; text: gauges.sky && gauges.look ? gauges.look.text + "  " + gauges.sky.temp + "°" : "" }
            }
            Head { text: "Processor"; value: Math.round(SystemStats.cpu * 100) + "%   " + Math.round(SystemStats.cpuTemp) + "°" }
            Item { width: 1; height: 8 }
            Trail { values: SystemStats.cpuHistory }
            Item { width: 1; height: 8 }
            Row {
                // one square a core
                spacing: 3
                Repeater { model: SystemStats.coreUsage.length; Rectangle { required property int index; width: (gauges.width - 3 * (SystemStats.coreUsage.length - 1)) / SystemStats.coreUsage.length; height: 8; radius: 2; color: Qt.rgba(1, 1, 1, 0.1 + 0.9 * (SystemStats.coreUsage[index] ?? 0)) } }
            }
            Item { width: 1; height: 6 }
            Gauge { name: "Memory"; part: SystemStats.mem; value: Math.round(part * 100) + "%"; alarm: part > 0.9; to: "feat:metropolis" }
            Gauge { name: "Swap"; visible: SystemStats.swapTotal > 0; part: SystemStats.swapTotal > 0 ? SystemStats.swapUsed / SystemStats.swapTotal : 0; value: Math.round(part * 100) + "%"; alarm: part > 0.9; to: "hub:back" }
            Gauge { name: "Graphics"; part: SystemStats.gpuLoad; value: Math.round(part * 100) + "%" }
            Gauge { name: "Disk"; part: SystemStats.disk; value: Math.round(part * 100) + "%"; alarm: part > 0.92; to: "feat:cosmos" }
            Gauge { name: Battery.charging ? "Charging" : "Battery"; visible: Battery.available; part: Battery.level; value: Battery.percent + "%"; alarm: Battery.low }
            Gauge { name: "Volume"; part: Audio.muted ? 0 : Audio.volume; value: Audio.muted ? "muted" : Audio.percent + "%"; to: "hub:out" }
            Head { text: "Internet"; value: "↓ " + win.rate(SystemStats.netDown) + "   ↑ " + win.rate(SystemStats.netUp) }
            Item { width: 1; height: 8 }
            Trail { values: win.downs; peak: Math.max(50000, ...win.downs) }
            Column {
                visible: ClaudeWatch.usageKnown
                Head { text: "Claude" }
                Gauge { name: "Five hours"; part: ClaudeWatch.fiveHour / 100; value: ClaudeWatch.fiveHour + "%"; alarm: part > 0.9; to: "hub:claude" }
                Gauge { name: "Week"; part: ClaudeWatch.sevenDay / 100; value: ClaudeWatch.sevenDay + "%"; alarm: part > 0.9; to: "hub:claude" }
            }
            Column {
                visible: Media.active
                Head { text: Media.playing ? "Playing" : "Paused"; value: Media.length > 0 ? Media.formatTime(Media.position) + " of " + Media.formatTime(Media.length) : "" }
                Item {
                    width: gauges.width; height: 36
                    LText { anchors.verticalCenter: parent.verticalCenter; width: parent.width - 34; text: win.hide(Media.title + (Media.artist ? "  " + Media.artist : "")); font.pixelSize: 13 }
                    LIcon { anchors { right: parent.right; verticalCenter: parent.verticalCenter } name: Media.playing ? "pause" : "play_arrow"; size: 22; filled: true }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Media.togglePlaying() }
                }
            }
            Head {
                text: "Missed"; value: Notifications.missedCount ? String(Notifications.missedCount) : "nothing"
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.leave(() => win.sh_("qs", "-c", "nex", "ipc", "call", "missed", "toggle"), 250) }
            }
            Item { width: 1; height: 4 }
            Repeater {
                model: Notifications.missedApps.slice(0, Math.max(0, Math.min(6, Math.floor((win.sh - 730 - (Media.active ? 90 : 0) - (ClaudeWatch.usageKnown ? 0 : -110)) / 30))))
                Item {
                    required property var modelData
                    width: gauges.width; height: 28
                    LText { anchors.verticalCenter: parent.verticalCenter; width: parent.width - 40; text: parent.modelData.name; font.pixelSize: 13; color: "#b4b4b4" }
                    LText { anchors { right: parent.right; verticalCenter: parent.verticalCenter } text: parent.modelData.count; font.pixelSize: 13 }
                }
            }
        }

        // what can be done with the chosen one, right beside it
        Rectangle {
            id: sheet
            z: 10                  // over the things around it
            visible: opacity > 0.01
            opacity: win.menu ? win.t : 0
            scale: win.menu ? 1 : 0.96
            Behavior on opacity { NumberAnimation { duration: Ink.fast } }
            Behavior on scale { NumberAnimation { duration: Ink.fast; easing.type: Easing.OutCubic } }
            x: Math.round(win.menuX); y: Math.round(win.menuY)
            width: 248; height: lines_.height + 12; radius: 12
            color: "#161616"; border.width: 1; border.color: "#5a5a5a"
            MouseArea { anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton }
            Column {
                id: lines_
                x: 6; y: 6; width: parent.width - 12
                Repeater {
                    model: win.rows.length
                    Rectangle {
                        id: line
                        required property int index
                        readonly property var a: win.rows[index] ?? null
                        readonly property bool on: index === win.row
                        readonly property bool set: win.armed !== "" && win.armed === win.sel + a?.key
                        width: parent.width; height: 40; radius: 7
                        color: set ? Ink.danger : on ? "#f2f2f2" : "transparent"
                        LIcon { x: 10; anchors.verticalCenter: parent.verticalCenter; name: line.a?.icon ?? ""; size: 20; filled: true; color: line.set ? "white" : line.a?.danger ? (line.on ? "#c8322b" : Ink.danger) : line.on ? "#0a0a0a" : "white" }
                        LText { x: 42; width: parent.width - 50; anchors.verticalCenter: parent.verticalCenter; text: line.set ? "Click again to " + line.a.name.toLowerCase() : line.a?.name ?? ""; color: line.on && !line.set ? "#0a0a0a" : "white" }
                        MouseArea { anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onEntered: { win.hot = ""; if (win.row !== line.index) win.armed = ""; win.row = line.index; } onClicked: { win.row = line.index; if (line.a && win.chosen) win.perform(line.a, win.chosen); } }
                    }
                }
            }
        }

        // below: what is typed, or what a drop would do
        Column {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 22 }
            spacing: 6
            opacity: win.t
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 2
                DotText {
                    text: win.said ? win.said : win.carrying ? (win.deal?.name ?? "Drop it on something bright") : win.query ? win.query : "Type to find anything"
                    font.pixelSize: 26
                    color: win.said || win.query || win.deal ? "white" : "#6e6e6e"
                }
                Rectangle { visible: !win.said && !win.carrying; width: 9; height: 22; anchors.verticalCenter: parent.verticalCenter; color: "white"; opacity: win.clock % 1.1 < 0.6 ? 1 : 0 }
            }
            LLabel {
                anchors.horizontalCenter: parent.horizontalCenter
text: win.menu ? "Click or ↑ ↓ and Enter to choose   Esc close the menu"
                    : win.query ? "Enter " + (win.order.verb ? "to " + win.query.trim().split(/\s+/)[0] : "to open") + "   Arrows to choose   Esc to clear"
                    : "Click for a menu   Drag onto another to combine   Esc " + (win.past.length ? "back" : "close")
            }
        }
    }
}

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services
import qs.theme

// Cosmos (SUPER+SHIFT+D): what fills the disks. A folder is a glass sphere with its biggest things
// inside, a file is a planet as big as its size on disk. Zooming never ends: the camera is always
// kept in the measure of the folder it is in (`base`), and that folder changes on the way.
// Drawn by shaders/cosmos.frag from at most 96 circles, without textures.
PanelWindow {
    id: win

    // one panel per monitor, never moved: see AtriumView and Monitors
    required property string modelData
    readonly property bool gone: Monitors.gone.includes(modelData)
    readonly property bool open: Cosmos.open && Cosmos.screen === monName && !gone
    property bool shown: false
    property string monName: ""
    property real sw: 1920
    property real sh: 1200
    function measure() { const m = Monitors.table[modelData]; if (m?.screen) { monName = m.name; sw = m.screen.width; sh = m.screen.height; } }
    onGoneChanged: if (gone) { if (Cosmos.screen === monName) Cosmos.open = false; shown = false; }

    screen: Monitors.table[modelData].screen
    visible: (open || shown) && !gone
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    mask: Region { item: win.shown ? root : null }
    WlrLayershell.namespace: "quickshell:nex-cosmos"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: !open ? WlrKeyboardFocus.None : keysHold.running ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand
    Timer { id: keysHold; interval: 600; running: win.open }

    // ── what is known ───────────────────────────────────────────────────
    // node: { path, name, size, dir, kind, junk, up, kids, asked, seed, x, y, r, tx, ty, tr }
    // x, y, r: place in the unit circle of `up`; t…: where it is moving to
    readonly property var codes: ({ folder: 0, file: 1, video: 2, image: 3, pack: 4, sound: 5, text: 6, rest: 7, free: 8, disk: 9 })
    property var known: ({})
    property var base: null
    property bool ready: false
    property var scan: ({ done: true })
    property real dust: 0              // the disc of the first scan
    function fresh(path, name, up) {
        let h = 7;
        for (let i = 0; i < path.length; i++) h = (h * 31 + path.charCodeAt(i)) % 99991;
        return { path: path, name: name, size: 0, dir: true, kind: "folder", junk: false, up: up, kids: null, asked: false, seed: h / 99991 * 0.98, x: 0, y: 0, r: 0, tx: 0, ty: 0, tr: 0 };
    }
    function want(n) { if (n.dir && !n.asked) { n.asked = true; known[n.path] = n; Cosmos.ask({ open: n.path }); } }
    function take(o) {
        const n = known[o.node];
        if (!n) return;
        n.size = o.size; n.count = o.count;
        const old = new Map((n.kids ?? []).map(k => [k.path, k]));
        const first = !n.kids;
        n.kids = o.kids.map(k => {
            const m = old.get(k.path) ?? fresh(k.path, k.name, n);
            if (!old.has(k.path)) { m.x = k.x; m.y = k.y; m.r = first ? k.r * 0.6 : 0.0001; }
            m.name = k.name; m.size = k.size; m.dir = k.dir; m.kind = k.kind; m.junk = k.junk ?? false;
            m.tx = k.x; m.ty = k.y; m.tr = k.r;
            old.delete(k.path);
            return m;
        });
        const way = base ? lineage(base) : [];       // never drop the folder one is in
        for (const k of old.values()) { if (way.includes(k)) { n.kids.push(k); continue; } k.tr = 0; if (k.r > 0.004) n.kids.push(k); }      // shrinks away
        n.moving = true;
    }
    Connections {
        target: Cosmos
        enabled: win.shown
        function onHeard(o) {
            if (o.node !== undefined) win.take(o);
            else if (o.ready) win.begin(o);
            else if (o.scan) { win.scan = o.scan; }
            else if (o.fresh) { if (win.base) for (const p in win.known) Cosmos.ask({ open: p }); else win.start(); }
            else if (o.trashed !== undefined) win.say(o.ok ? win.label(o.trashed.split("/").pop()) + " is in the Trash. The space comes back when the Trash is emptied" : o.why);
        }
    }
    property int diskCount: 1
    function begin(o) { diskCount = o.disks.length; if (o.have) start(); else { scan = { done: false, part: 0, files: 0, bytes: 0 }; dust = 1; } }
    function start() {
        const top = diskCount > 1 ? fresh("", "This computer", null) : fresh("/", "System disk", null);
        known = {};
        base = top;
        cx = cy = 0; s = sh * 0.05; goto_(0, 0, sh * 0.43, 1.7);
        want(top);
        ready = true;
    }

    // ── camera: screen = middle + (p - (cx, cy)) * s, in the unit circle of `base` ──
    property real cx: 0
    property real cy: 0
    property real s: 400
    property var fly: null             // { x, y, s, ox, oy, s0, t, d }
    property real clock: 0
    property point drift: Qt.point(0, 0)
    property var mats: Array.from({ length: 24 }, () => Qt.matrix4x4())
    property int count: 0
    property var drawn: []             // { n, X, Y, R, depth }
    property int frames: 0
    property real framesFor: 0

    // the point (x, y) glides to the middle while the scale changes evenly
    function goto_(x, y, s1, d) { fly = { x: x, y: y, s1: s1, ox: (x - cx) * s, oy: (y - cy) * s, s0: s, t: 0, d: d }; }
    function rebase(n) {               // into a child of base
        const f = fly;
        cx = (cx - n.x) / n.r; cy = (cy - n.y) / n.r; s *= n.r;
        if (f) { f.x = (f.x - n.x) / n.r; f.y = (f.y - n.y) / n.r; f.s0 *= n.r; f.s1 *= n.r; }
        base = n;
        want(n);
    }
    function unbase() {                // out to the folder around it
        const n = base, u = n.up, f = fly;
        if (!u) return;
        cx = cx * n.r + n.x; cy = cy * n.r + n.y; s /= n.r;
        if (f) { f.x = f.x * n.r + n.x; f.y = f.y * n.r + n.y; f.s0 /= n.r; f.s1 /= n.r; }
        base = u;
    }
    function lineage(n) { const l = []; for (let q = n; q; q = q.up) l.unshift(q); return l; }
    function dive(n) {
        // to any drawn node: up to what both share, then down
        const mine = lineage(base), his = lineage(n);
        let k = 0;
        while (k < mine.length && k < his.length && mine[k] === his[k]) k++;
        fly = null;
        for (let i = mine.length; i > k; i--) unbase();
        for (; k < his.length; k++) rebase(his[k]);
        goto_(0, 0, sh * 0.43, 1.15);
    }
    function up() { if (base?.up) dive(base.up); else goto_(0, 0, sh * 0.43, 0.8); }
    function zoom(px, py, by) {
        fly = null;
        wheelTo = { s: Math.max(sh * 0.12, (wheelTo?.s ?? s) * by), px: px, py: py };
    }
    property var wheelTo: null
    property string goal: ""           // a path to travel to, one folder at a time
    function travel(path) { goal = path; }

    function step(dt) {
        clock = (clock + dt) % 3600;
        dust = Math.max(0, Math.min(1, dust + (scan.done || ready ? -dt * 1.2 : dt)));
        if (razing) { raze = Math.min(1, raze + dt / 1.5); if (raze >= 1) { razing = false; Cosmos.ask({ trash: hot.path }); } }
        else if (raze > 0) raze = Math.max(0, raze - dt * 2.5);
        if (!base) return;
        const bx = cx * s, by = cy * s;
        if (fly) {
            const f = fly;
            f.t = Math.min(1, f.t + dt / f.d);
            const e = f.t < 0.5 ? 4 * f.t * f.t * f.t : 1 - Math.pow(-2 * f.t + 2, 3) / 2;
            s = f.s0 * Math.pow(f.s1 / f.s0, e);
            cx = f.x - f.ox * (1 - e) / s; cy = f.y - f.oy * (1 - e) / s;
            if (f.t >= 1) fly = null;
        } else if (wheelTo) {
            const s1 = s * Math.pow(wheelTo.s / s, Math.min(1, dt * 9)), x = cx + (wheelTo.px - sw / 2) / s, y = cy + (wheelTo.py - sh / 2) / s;
            cx = x - (wheelTo.px - sw / 2) / s1; cy = y - (wheelTo.py - sh / 2) / s1; s = s1;
            if (Math.abs(s / wheelTo.s - 1) < 0.004) wheelTo = null;
        }
        drift = Qt.point((drift.x + Math.max(-60, Math.min(60, cx * s - bx)) * 0.5 + dt * 3) % 100000, (drift.y + Math.max(-60, Math.min(60, cy * s - by)) * 0.5) % 100000);
        if (!fly) {
            // which folder is this now?
            const inner = (base.kids ?? []).find(k => k.dir && k.r * s > sh * 0.36 && Math.hypot(cx - k.x, cy - k.y) < k.r);
            const s0 = s;
            if (inner) rebase(inner); else if (s < sh * 0.30 && base.up) unbase();
            if (wheelTo) wheelTo.s *= s / s0;
        }
        if (goal !== "" && !fly) {
            if (base.path === goal) goal = "";
            else if (base.path !== "" && base.path !== "/" && !goal.startsWith(base.path + "/")) { if (base.up) dive(base.up); else goal = ""; }
            else if (base.kids) {
                const k = base.kids.filter(q => q.dir && (goal === q.path || goal.startsWith(q.path === "/" ? "/" : q.path + "/"))).sort((a, b) => b.path.length - a.path.length)[0];
                if (k) dive(k); else goal = "";
            }
        }
        // everything that can be seen, from two folders further out
        let n = base, x = sw / 2 - cx * s, y = sh / 2 - cy * s, r = s, depth = 0;
        while (n.up && depth < 3) { r /= n.r; x -= n.x * r; y -= n.y * r; n = n.up; depth++; }
        const out = [];
        const add = (n, x, y, r, d) => {
            if (r < 1.6 || x + r < 0 || y + r < 0 || x - r > sw || y - r > sh) return;
            out.push({ n: n, X: x, Y: y, R: r, depth: d });
            if (!n.dir || r < 26) return;
            if (r > 60) want(n);
            if (!n.kids) return;
            if (n.moving) {
                const e = Math.min(1, dt * 5);
                let still = true;
                for (const k of n.kids) { k.x += (k.tx - k.x) * e; k.y += (k.ty - k.y) * e; k.r += (k.tr - k.r) * e; if (Math.abs(k.tr - k.r) > 0.0004) still = false; }
                if (still) { n.moving = false; n.kids = n.kids.filter(k => k.tr > 0); }
            }
            for (const k of n.kids) add(k, x + k.x * r, y + k.y * r, k.r * r, d + 1);
        };
        add(n, x, y, r, 0);
        let l = out;
        if (l.length > 96) l = l.sort((a, b) => b.R - a.R).slice(0, 96);
        l.sort((a, b) => a.depth - b.depth);
        drawn = l;
        count = l.length;
        const m = [];
        for (let i = 0; i < 24; i++) {
            const v = [0, 1, 2, 3].map(j => { const o = l[i * 4 + j]; return o ? [o.X, o.Y, o.R, (codes[o.n.kind] ?? 1) + (o.n.junk ? 16 : 0) + o.n.seed] : [0, 0, 0, 0]; });
            // a column per circle
            m.push(Qt.matrix4x4(v[0][0], v[1][0], v[2][0], v[3][0], v[0][1], v[1][1], v[2][1], v[3][1], v[0][2], v[1][2], v[2][2], v[3][2], v[0][3], v[1][3], v[2][3], v[3][3]));
        }
        mats = m;
        if (inside && !razing) hot = pick(mx, my);
        hotNr = hot ? l.findIndex(o => o.n === hot) : -1;
        tag();
    }
    FrameAnimation { running: win.shown; onTriggered: { win.frames++; win.framesFor += frameTime; win.step(Math.min(0.05, frameTime)); } }

    // names, as many as fit
    property var tags: []
    function tag() {
        const l = [];
        for (const o of drawn) {
            if (o.n === base || o.R < 34 || o.R > sh * 0.42 || (o.n.up !== base && o.n !== hot && o.R < 90)) continue;
            const holds = o.n.dir && o.n.kids && o.R > 74;
            l.push({ x: o.X, y: holds ? o.Y - o.R : o.Y, w: Math.max(60, holds ? o.R * 1.7 : o.R * 1.8), above: holds, name: label(o.n.name), size: bytes(o.n.size), junk: o.n.junk, hot: o.n === hot, R: o.R });
        }
        tags = l.sort((a, b) => (b.hot - a.hot) || (b.R - a.R)).slice(0, 30);
    }
    function label(t) { return Cosmos.blank ? t.replace(/[A-Za-z]/g, "x").replace(/[0-9]/g, "0") : t; }
    function bytes(b) { return b >= 1073741824 * 0.95 ? (b / 1073741824).toFixed(1) + " GB" : b >= 1048576 ? Math.round(b / 1048576) + " MB" : Math.round(b / 1024) + " KB"; }

    // ── pointing ────────────────────────────────────────────────────────
    property real mx: sw * 0.3
    property real my: sh * 0.25
    property real lx: sw * 0.3         // the light follows a little behind
    property real ly: sh * 0.25
    Behavior on lx { SmoothedAnimation { velocity: -1; duration: 220 } }
    Behavior on ly { SmoothedAnimation { velocity: -1; duration: 220 } }
    property bool inside: false
    property var hot: null
    property int hotNr: -1
    property bool razing: false
    property real raze: 0
    property string said: ""
    Timer { id: hush; interval: 5000; onTriggered: win.said = "" }
    function say(t) { said = t; hush.restart(); }
    // the innermost one there, but not something too small to aim at; the folder one is in does not count
    function pick(x, y) {
        for (let i = drawn.length - 1; i >= 0; i--) {
            const o = drawn[i];
            if (o.R > 9 && o.R < sh * 0.9 && o.n !== base && !(o.depth > 0 && o.n.up !== base && o.R < 40) && Math.hypot(x - o.X, y - o.Y) < o.R && !lineage(base).includes(o.n)) return o.n;
        }
        return null;
    }
    function show(n) {
        const dir = n.dir ? n.path : n.path.slice(0, n.path.lastIndexOf("/")) || "/";
        Cosmos.open = false;
        Quickshell.execDetached(["xdg-open", dir]);
    }

    onOpenChanged: {
        if (open) {
            outro.stop();
            measure();
            Cosmos.view = win;
            base = null; known = {}; ready = false; drawn = []; tags = []; count = 0; hot = null; hotNr = -1; razing = false; raze = 0; said = ""; goal = "";
            fly = null; wheelTo = null; clock = 0; frames = 0; framesFor = 0; dust = 0; scan = { done: true };
            root.opacity = 0;
            shown = true;
            keys.forceActiveFocus();
            intro.restart();
        } else if (shown) { intro.stop(); outro.restart(); }
    }
    NumberAnimation { id: intro; target: root; property: "opacity"; to: 1; duration: Ink.slow }
    SequentialAnimation {
        id: outro
        NumberAnimation { target: root; property: "opacity"; to: 0; duration: Ink.medium }
        ScriptAction { script: { win.shown = false; win.razing = false; win.known = {}; win.base = null; win.drawn = []; win.hot = null; } }
    }

    function point(x, y) { mx = lx = x; my = ly = y; hot = pick(x, y); inside = true; return hot ? hot.kind + " " + (Cosmos.blank ? "" : hot.path) : "nothing"; }
    // no names in it, only the path that was asked for
    function report() {
        return JSON.stringify({ mon: monName, blank: Cosmos.blank, shown: shown, opacity: root.opacity, fps: Math.round(frames / Math.max(0.001, framesFor)), ready: ready, scan: scan, depth: base ? lineage(base).length : 0, base: Cosmos.blank ? (base?.path ?? "").split("/").length : base?.path ?? "",
            scale: s / sh, count: count, flying: fly !== null, known: Object.keys(known).length, said: said, big: drawn.filter(o => o.n.up === base).slice(0, 6).map(o => [o.n.kind, o.n.junk, Math.round(o.X), Math.round(o.Y), Math.round(o.R), bytes(o.n.size)]) });
    }
    Component.onCompleted: { measure(); if (!Cosmos.view) Cosmos.view = win; }
    Component.onDestruction: { if (Cosmos.view === win) Cosmos.view = null; if (open) Cosmos.open = false; }

    Item {
        id: keys
        focus: true
        Keys.onPressed: ev => {
            if (ev.key === Qt.Key_Escape) Cosmos.open = false;
            else if (ev.key === Qt.Key_Backspace || ev.key === Qt.Key_Up) win.up();
            else if (ev.key === Qt.Key_Home) win.goal = "/";
            else if (ev.key === Qt.Key_R) Cosmos.ask({ scan: true });
            else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) { const n = win.hot ?? win.base; if (n && n.path.startsWith("/") && !n.path.includes("//")) win.show(n); }
            else return;
            ev.accepted = true;
        }
    }

    Item {
        id: root
        anchors.fill: parent
        visible: win.shown

        ShaderEffect {
            anchors.fill: parent
            property real time: win.clock
            property real count: win.count
            property real hot: win.hotNr
            property real raze: win.raze
            property real scan: win.dust
            property real part: win.scan.part ?? 1
            property size size: Qt.size(win.sw, win.sh)
            property point lamp: Qt.point(win.lx, win.ly)
            property point drift: win.drift
            property matrix4x4 m0: win.mats[0]
            property matrix4x4 m1: win.mats[1]
            property matrix4x4 m2: win.mats[2]
            property matrix4x4 m3: win.mats[3]
            property matrix4x4 m4: win.mats[4]
            property matrix4x4 m5: win.mats[5]
            property matrix4x4 m6: win.mats[6]
            property matrix4x4 m7: win.mats[7]
            property matrix4x4 m8: win.mats[8]
            property matrix4x4 m9: win.mats[9]
            property matrix4x4 m10: win.mats[10]
            property matrix4x4 m11: win.mats[11]
            property matrix4x4 m12: win.mats[12]
            property matrix4x4 m13: win.mats[13]
            property matrix4x4 m14: win.mats[14]
            property matrix4x4 m15: win.mats[15]
            property matrix4x4 m16: win.mats[16]
            property matrix4x4 m17: win.mats[17]
            property matrix4x4 m18: win.mats[18]
            property matrix4x4 m19: win.mats[19]
            property matrix4x4 m20: win.mats[20]
            property matrix4x4 m21: win.mats[21]
            property matrix4x4 m22: win.mats[22]
            property matrix4x4 m23: win.mats[23]
            fragmentShader: Quickshell.shellDir + "/shaders/cosmos.frag.qsb"
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            cursorShape: dragging ? Qt.ClosedHandCursor : win.hot ? Qt.PointingHandCursor : Qt.ArrowCursor
            property real x0: 0
            property real y0: 0
            property bool dragging: false
            function at(ev) { win.mx = win.lx = ev.x; win.my = win.ly = ev.y; win.inside = true; }
            onPressed: ev => {
                at(ev); x0 = ev.x; y0 = ev.y; dragging = false;
                win.hot = win.pick(ev.x, ev.y);
                const n = win.hot;
                if (ev.button !== Qt.RightButton) return;
                if (!n) { win.up(); return; }
                if (n.path.includes("//") || n.kind === "disk") win.say("This is not something to throw away");
                else win.razing = true;
            }
            onPositionChanged: ev => {
                at(ev);
                if (win.razing) { if (win.pick(ev.x, ev.y) !== win.hot) win.razing = false; return; }
                if (!(pressedButtons & Qt.LeftButton)) return;
                if (!dragging && Math.hypot(ev.x - x0, ev.y - y0) < 8) return;
                dragging = true;
                win.fly = null; win.wheelTo = null;
                win.cx -= (ev.x - x0) / win.s; win.cy -= (ev.y - y0) / win.s;
                x0 = ev.x; y0 = ev.y;
            }
            onReleased: ev => {
                win.razing = false;
                if (dragging) { dragging = false; return; }
                const n = win.hot;
                if (ev.button === Qt.MiddleButton) { if (n && !n.path.includes("//")) win.show(n); }
                else if (ev.button === Qt.LeftButton) {
                    if (!n) win.goto_(0, 0, win.sh * 0.43, 0.8);
                    else if (n.dir) win.dive(n);
                    else if (n.path.endsWith("//rest")) win.say("Many small things, " + win.bytes(n.size) + " together");
                    else if (n.path.endsWith("//free")) win.say(win.bytes(n.size) + " free");
                    else if (n.path.endsWith("//hidden")) win.say(win.bytes(n.size) + " that only the system may look into");
                }
            }
            onDoubleClicked: ev => { const n = win.hot; if (ev.button === Qt.LeftButton && n && !n.dir && !n.path.includes("//")) win.show(n); }
            onCanceled: { win.razing = false; dragging = false; }
            onExited: { win.inside = false; if (!win.razing) win.hot = null; }
            onWheel: ev => win.zoom(ev.x, ev.y, ev.angleDelta.y > 0 ? 1.35 : 1 / 1.35)
        }

        Repeater {
            model: 30
            Column {
                id: plate
                required property int index
                readonly property var tag: win.tags[index] ?? null
                visible: tag !== null
                width: tag?.w ?? 0
                x: Math.round((tag?.x ?? 0) - width / 2)
                y: Math.round((tag?.y ?? 0) - (tag?.above ? height + 4 : height / 2))
                Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideMiddle; text: plate.tag?.name ?? ""; font.family: Ink.font; font.weight: Font.DemiBold; font.pixelSize: (plate.tag?.R ?? 0) > 80 ? 15 : 12; color: plate.tag?.junk ? "#ff9a90" : "#ffffff"; style: Text.Outline; styleColor: "#d0000000" }
                Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: plate.tag?.size ?? ""; font.family: Ink.mono; font.pixelSize: 10; color: "#d0d0d0"; style: Text.Outline; styleColor: "#d0000000" }
            }
        }

        // the words stay readable over whatever is behind them
        Rectangle { width: parent.width; height: 230; gradient: Gradient { GradientStop { position: 0; color: "#d8000000" } GradientStop { position: 0.6; color: "#90000000" } GradientStop { position: 1; color: "transparent" } } }
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 130; gradient: Gradient { GradientStop { position: 0; color: "transparent" } GradientStop { position: 0.5; color: "#a0000000" } GradientStop { position: 1; color: "#e0000000" } } }

        Column {
            x: 48; y: 84; spacing: 6
            Text { text: "COSMOS"; font.family: Ink.dot; font.weight: Font.Black; font.pixelSize: 40; color: "#ffffff" }
            Row {
                spacing: 8
                visible: win.base !== null
                Repeater {
                    model: win.base ? win.lineage(win.base).slice(-5) : []
                    Row {
                        required property var modelData
                        required property int index
                        spacing: 8
                        LLabel { visible: parent.index > 0; text: ">"; color: "#6a6a6a" }
                        LLabel {
                            text: win.label(parent.modelData.name)
                            color: hover.hovered ? "#ffffff" : "#b0b0b0"
                            HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: win.dive(parent.parent.modelData) }
                        }
                    }
                }
            }
            Item { width: 1; height: 4 }
            Text { visible: win.base !== null; text: win.beat >= 0 && win.base ? win.bytes(win.base.size) : ""; font.family: Ink.dot; font.weight: Font.Black; font.pixelSize: 26; color: win.base?.junk ? "#ff8a80" : "#ffffff" }
            LLabel { visible: win.base !== null && !win.scan.done; color: "#8a8a8a"; text: "Looking again  " + Math.round((win.scan.part ?? 0) * 100) + "%" }
        }

        Column {
            anchors.centerIn: parent
            visible: win.shown && !win.ready && !win.scan.done
            spacing: 6
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: Math.round((win.scan.part ?? 0) * 100) + "%"; font.family: Ink.dot; font.weight: Font.Black; font.pixelSize: 84; color: "#ffffff"; style: Text.Outline; styleColor: "#c0000000" }
            LLabel { anchors.horizontalCenter: parent.horizontalCenter; color: "#c8c8c8"; text: Number(win.scan.files ?? 0).toLocaleString(Qt.locale("en_US"), "f", 0) + " files   " + win.bytes(win.scan.bytes ?? 0) }
        }

        Column {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 26 }
            spacing: 8
            LText {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(implicitWidth, win.sw - 200); elide: Text.ElideMiddle
                color: "#ffffff"; font.pixelSize: Ink.large
                style: Text.Outline; styleColor: "#d0000000"
                text: {
                    if (win.said) return win.said;
                    const n = win.hot;
                    if (!n) return "";
                    return win.label(n.name) + "   " + win.bytes(n.size) + (n.junk ? "   ·   Trash or cache" : "");
                }
            }
            LLabel {
                anchors.horizontalCenter: parent.horizontalCenter
                color: "#9a9a9a"
                text: win.razing ? "Keep holding to move it to the Trash" : "Click dive in   Wheel zoom   Right click back   Hold right on something Trash   Enter open folder   R scan again   Esc close"
            }
        }
    }
    property int beat: 0
    Timer { interval: 250; repeat: true; running: win.shown; onTriggered: win.beat = (win.beat + 1) % 1000 }
}

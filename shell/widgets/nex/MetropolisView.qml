import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.services
import qs.theme

// Metropolis (SUPER+SHIFT+M): every app as a tower. Height is memory, lit windows are processor
// use, a bright outline means it has a window, and the red light stands on the one Linux would
// end first if memory ran out. Click goes to its window, holding the right button ends it.
// The city is one shader (shaders/city.frag); it has no texture, only the numbers of 64 lots.
PanelWindow {
    id: win

    // one panel per monitor, never moved: see AtriumView and Monitors
    required property string modelData
    readonly property bool gone: Monitors.gone.includes(modelData)
    readonly property bool open: Metropolis.open && Metropolis.screen === monName && !gone
    property bool shown: false
    property string monName: ""
    property real sw: 1920
    property real sh: 1200
    function measure() { const m = Monitors.table[modelData]; if (m?.screen) { monName = m.name; sw = m.screen.width; sh = m.screen.height; } }
    onGoneChanged: if (gone) { if (Metropolis.screen === monName) Metropolis.open = false; shown = false; }

    screen: Monitors.table[modelData].screen
    visible: (open || shown) && !gone
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    mask: Region { item: win.shown ? root : null }
    WlrLayershell.namespace: "quickshell:nex-metropolis"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: !open ? WlrKeyboardFocus.None : keysHold.running ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand
    Timer { id: keysHold; interval: 600; running: win.open }

    // ── the lots ────────────────────────────────────────────────────────
    // 64 of { app, h, to, lit, litTo }; an app keeps its lot for as long as it lives
    property var lots: Array.from({ length: 64 }, () => ({ app: null, h: 0, to: 0, lit: 0, litTo: 0, wait: 0 }))
    // from the middle outwards, a little mixed so it does not look like a hill of sorted blocks
    readonly property var order: Array.from({ length: 64 }, (_, i) => i).sort((a, b) => rank(a) - rank(b))
    function rank(i) { const x = i % 8 - 3.5, z = Math.floor(i / 8) - 3.5; return Math.hypot(x, z) + 1.9 * Math.abs(Math.sin(i * 12.9898) * 43758.5453 % 1); }
    function heightOf(bytes) { return 0.10 + 3.6 * Math.pow(bytes / 1.6e9, 0.62); }
    function windowOf(app) {
        const l = Hyprland.toplevels.values.filter(t => t.lastIpcObject?.pid > 0);
        const own = l.filter(t => app.pids.includes(t.lastIpcObject.pid));
        const pool = own.length ? own : l.filter(t => app.above.includes(t.lastIpcObject.pid));
        return pool.sort((a, b) => a.lastIpcObject.focusHistoryID - b.lastIpcObject.focusHistoryID)[0] ?? null;
    }
    function settle() {
        const d = Metropolis.data;
        if (!d || !shown) return;
        // the biggest 64, but always the ones with a window and the one that would go first
        const pids = new Set(Hyprland.toplevels.values.map(t => t.lastIpcObject?.pid));
        const must = a => a.first || a.pids.some(p => pids.has(p)) || a.above.some(p => pids.has(p));
        const apps = d.apps.filter(must).concat(d.apps.filter(a => !must(a))).slice(0, 64).sort((a, b) => b.mem - a.mem);
        const byKey = new Map(apps.map(a => [a.key, a]));
        for (const l of lots) {
            if (!l.app) continue;
            const a = byKey.get(l.app.key);
            if (a) { l.app = a; l.to = heightOf(a.mem); l.litTo = Math.min(1, Math.sqrt(a.cpu)); byKey.delete(a.key); }
            else { l.app = null; l.to = 0; l.litTo = 0; }
        }
        let n = 0;
        for (const a of apps) {
            if (!byKey.has(a.key)) continue;
            const i = order.find(k => !lots[k].app && lots[k].h < 0.01) ?? order.find(k => !lots[k].app);
            if (i === undefined) break;
            lots[i] = { app: a, h: 0, to: heightOf(a.mem), lit: 0, litTo: Math.min(1, Math.sqrt(a.cpu)), wait: 0.03 * n++ };
        }
        for (const l of lots) if (l.app) l.window = windowOf(l.app) !== null;
        lotsChanged();
        total = d.apps.length;
    }
    property int total: 0
    Connections { target: Metropolis; enabled: win.shown; function onBeatsChanged() { win.settle(); } }

    // ── camera, the same maths as Atrium ────────────────────────────────
    readonly property real fov: 0.46
    property real turn: 0.6
    property real tilt: 0.42
    property real dist: 11
    property real turnTo: 0.6
    property real tiltTo: 0.42
    property real distTo: 11
    property var cam: null
    property real clock: 0
    property real idle: 0            // seconds since the last touch: the city turns slowly by itself
    property real tall: 1
    property vector4d beacon: Qt.vector4d(0, 0, 0, 0)
    property var hs: [0, 1, 2, 3].map(() => Qt.matrix4x4())
    property var lamps: [0, 1, 2, 3].map(() => Qt.matrix4x4())
    property real traffic: 0
    property int frames: 0
    property real framesFor: 0
    function look(y, p, d) { turnTo = y; tiltTo = Math.max(0.06, Math.min(1.45, p)); distTo = Math.max(4, Math.min(17, d)); idle = 0; }
    function flags(l) { return (l.app?.first ? 1 : 0) + (l.window ? 2 : 0) + (l.app && !l.app.canEnd ? 4 : 0); }
    function step(dt) {
        clock = (clock + dt) % 3600;
        idle += dt;
        if (idle > 4 && !hot) turnTo += dt * 0.05;
        const e = Math.min(1, dt * 6);
        turn += (turnTo - turn) * e; tilt += (tiltTo - tilt) * e; dist += (distTo - dist) * e;
        const up = Math.min(1, dt * 3.2), h = [], a = [];
        let t = 0.2, b = null;
        for (let i = 0; i < 64; i++) {
            const l = lots[i];
            if (l.wait > 0) l.wait -= dt;
            else if (l.app) l.h += (l.to - l.h) * up;
            else l.h = Math.max(0, l.h - dt * (0.6 + l.h * 2));       // comes down
            l.lit += (l.litTo - l.lit) * Math.min(1, dt * 2.5);
            if (l.h > t) t = l.h;
            if (l.app?.first) b = Qt.vector4d(i % 8 - 3.5, l.h, Math.floor(i / 8) - 3.5, 1);
            h.push(l.h); a.push(Math.min(0.99, l.lit) + 2 * flags(l));
        }
        tall = t;
        beacon = b ?? Qt.vector4d(0, 0, 0, 0);
        // rows here are what the shader reads as the second index
        hs = [0, 16, 32, 48].map(k => Qt.matrix4x4(...h.slice(k, k + 16)));
        lamps = [0, 16, 32, 48].map(k => Qt.matrix4x4(...a.slice(k, k + 16)));
        const net = Math.min(1, Math.log10(1 + (SystemStats.netDown + SystemStats.netUp) / 2000) / 3.6);
        traffic += (net - traffic) * Math.min(1, dt);
        const ca = Math.cos(turn), sa = Math.sin(turn), cb = Math.cos(tilt), sb = Math.sin(tilt);
        cam = { eye: Qt.vector3d(dist * sa * cb, 0.75 + dist * sb, dist * ca * cb), ez: Qt.vector3d(-sa * cb, -sb, -ca * cb), ex: Qt.vector3d(ca, 0, -sa), ey: Qt.vector3d(-sa * sb, cb, -ca * sb) };
        if (razing) {
            raze = Math.min(1, raze + dt / 1.5);
            if (raze >= 1) { razing = false; end(hot); }
        } else if (raze > 0) raze = Math.max(0, raze - dt * 3);
        place();
    }
    FrameAnimation { running: win.shown; onTriggered: { win.frames++; win.framesFor += frameTime; win.step(Math.min(0.05, frameTime)); } }

    function project(x, y, z) {
        const q = Qt.vector3d(x, y, z).minus(cam.eye), d = q.dotProduct(cam.ez);
        return d > 0.1 ? { x: sw / 2 + q.dotProduct(cam.ex) / d / fov * sh / 2, y: sh / 2 - q.dotProduct(cam.ey) / d / fov * sh / 2, d: d } : null;
    }
    // names over the tallest towers, the first to go and the one under the pointer
    property var tags: []
    function place() {
        const l = lots.map((v, i) => ({ v: v, i: i })).filter(o => o.v.app && o.v.h > 0.3).sort((a, b) => b.v.to - a.v.to).slice(0, 7);
        for (const o of lots.map((v, i) => ({ v: v, i: i }))) if (o.v.app && (o.v.app.first || o.i === hotLot) && !l.some(q => q.i === o.i)) l.push(o);
        tags = l.map(o => { const p = project(o.i % 8 - 3.5, o.v.h, Math.floor(o.i / 8) - 3.5); return p ? { x: p.x, y: p.y, name: nice(o.v.app), size: bytes(o.v.app.mem), first: o.v.app.first, hot: o.i === hotLot } : null; }).filter(o => o);
        // two names in one place: keep the more important one
        const said = [];
        for (const t of tags.slice().sort((a, b) => (b.hot - a.hot) || (b.first - a.first)))
            if (t.hot || !said.some(q => Math.abs(q.y - t.y) < 34 && Math.abs(q.x - t.x) < (q.name.length + t.name.length) * 5.2 + 12)) said.push(t);
        tags = said;
    }
    function nice(a) { return a.name.replace(/^nex-/, ""); }
    function bytes(b) { return b >= 1e9 ? (b / 1073741824).toFixed(1) + " GB" : Math.round(b / 1048576) + " MB"; }

    // ── pointing ────────────────────────────────────────────────────────
    property int hotLot: -1
    readonly property var hot: hotLot >= 0 ? lots[hotLot]?.app ?? null : null
    property bool razing: false
    property real raze: 0
    property string said: ""
    Timer { id: hush; interval: 3500; onTriggered: win.said = "" }
    function say(t) { said = t; hush.restart(); }
    function pick(px, py) {
        if (!cam) return -1;
        const d = cam.ez.plus(cam.ex.times((px / sw * 2 - 1) * sw / sh * fov)).plus(cam.ey.times(-(py / sh * 2 - 1) * fov)), o = cam.eye;
        let best = -1, near = 1e9;
        for (let i = 0; i < 64; i++) {
            const l = lots[i];
            if (!l.app) continue;
            const x = i % 8 - 3.5, z = Math.floor(i / 8) - 3.5, w = 0.34;
            let n = 0, f = 1e9;
            for (const [p, v, lo, hi] of [[o.x, d.x, x - w, x + w], [o.y, d.y, 0, Math.max(0.12, l.h)], [o.z, d.z, z - w, z + w]]) {
                const a = (lo - p) / (v || 1e-9), b = (hi - p) / (v || 1e-9);
                n = Math.max(n, Math.min(a, b)); f = Math.min(f, Math.max(a, b));
            }
            if (n < f && n < near) { near = n; best = i; }
        }
        return best;
    }
    function go(app) {
        const t = windowOf(app);
        if (!t) { say(nice(app) + " has no window"); return; }
        Metropolis.open = false;
        hand.goal = t;
        hand.restart();
    }
    // a window is asked to close, so that the app can still offer to save; anything else gets SIGTERM
    function end(app) {
        if (!app?.canEnd) return;
        const own = Hyprland.toplevels.values.filter(t => app.pids.includes(t.lastIpcObject?.pid));
        if (own.length) own.forEach(t => Dock.closeWindow(t)); else Metropolis.end(app.key);
        say((own.length ? "Asked to close: " : "Ended: ") + nice(app));
    }
    // Hyprland ignores a focus request while this panel holds the keyboard: ask until it is there
    Timer {
        id: hand
        property var goal: null
        property int tries: 0
        interval: 80
        repeat: true
        onRunningChanged: if (running) tries = 0
        onTriggered: {
            const t = goal;
            if (!t || win.open || tries++ > 12 || !Hyprland.toplevels.values.includes(t) || (tries > 1 && Hyprland.activeToplevel === t)) { goal = null; stop(); return; }
            if (Dock.isMinimized(t)) Dock.restore(t); else Dock.focusWindow(t);
        }
    }

    property bool counting: false
    onShownChanged: if (shown !== counting) { counting = shown; SystemStats.users += shown ? 1 : -1; }
    onOpenChanged: {
        if (open) {
            outro.stop();
            measure();
            Metropolis.view = win;
            Hyprland.refreshToplevels();
            for (const l of lots) { l.app = null; l.h = l.to = l.lit = l.litTo = 0; }
            hotLot = -1; razing = false; raze = 0; said = ""; clock = 0; idle = 0; frames = 0; framesFor = 0; tags = [];
            turn = -0.5; tilt = 1.2; dist = 16;
            look(0.6, 0.36, 9.2);
            root.opacity = 0;
            shown = true;
            step(0.001);
            keys.forceActiveFocus();
            intro.restart();
        } else if (shown) { intro.stop(); outro.restart(); }
    }
    NumberAnimation { id: intro; target: root; property: "opacity"; to: 1; duration: Ink.slow }
    SequentialAnimation {
        id: outro
        NumberAnimation { target: root; property: "opacity"; to: 0; duration: Ink.medium }
        ScriptAction { script: { win.shown = false; win.razing = false; } }
    }

    function aim(x, y) { const i = pick(x, y); return i < 0 ? "nothing" : lots[i].app.key; }
    function point(key) { hotLot = lots.findIndex(l => l.app?.key === key); }
    function visit(key) { const l = lots.find(q => q.app?.key === key); if (l) go(l.app); }
    function report() {
        return JSON.stringify({ mon: monName, shown: shown, opacity: root.opacity, fps: Math.round(frames / Math.max(0.001, framesFor)), beats: Metropolis.beats, total: total, traffic: traffic,
            lots: lots.map((l, i) => { const p = l.app && cam ? project(i % 8 - 3.5, l.h * 0.5, Math.floor(i / 8) - 3.5) : null; return l.app || l.h > 0 ? { lot: i, key: l.app?.key ?? "", h: l.h, lit: l.lit, first: l.app?.first ?? false, window: l.window ?? false, at: p ? [Math.round(p.x), Math.round(p.y)] : null } : null; }).filter(l => l) });
    }
    Component.onCompleted: { measure(); if (!Metropolis.view) Metropolis.view = win; }
    Component.onDestruction: { if (Metropolis.view === win) Metropolis.view = null; if (open) Metropolis.open = false; if (counting) SystemStats.users--; }

    Item {
        id: keys
        focus: true
        Keys.onPressed: ev => {
            if (ev.key === Qt.Key_Escape) Metropolis.open = false;
            else if (ev.key === Qt.Key_Left) win.look(win.turnTo - 0.35, win.tiltTo, win.distTo);
            else if (ev.key === Qt.Key_Right) win.look(win.turnTo + 0.35, win.tiltTo, win.distTo);
            else if (ev.key === Qt.Key_Up) win.look(win.turnTo, win.tiltTo + 0.15, win.distTo);
            else if (ev.key === Qt.Key_Down) win.look(win.turnTo, win.tiltTo - 0.15, win.distTo);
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
            property real fov: win.fov
            property real hot: win.hotLot
            property real raze: win.raze
            property real traffic: win.traffic
            property real rain: Weather.raining ? 1 : 0
            property real peak: win.tall
            property size size: Qt.size(win.sw, win.sh)
            property vector3d eye: win.cam?.eye ?? Qt.vector3d(0, 5, 10)
            property vector3d ex: win.cam?.ex ?? Qt.vector3d(1, 0, 0)
            property vector3d ey: win.cam?.ey ?? Qt.vector3d(0, 1, 0)
            property vector3d ez: win.cam?.ez ?? Qt.vector3d(0, 0, -1)
            property vector4d beacon: win.beacon
            property matrix4x4 h0: win.hs[0]
            property matrix4x4 h1: win.hs[1]
            property matrix4x4 h2: win.hs[2]
            property matrix4x4 h3: win.hs[3]
            property matrix4x4 a0: win.lamps[0]
            property matrix4x4 a1: win.lamps[1]
            property matrix4x4 a2: win.lamps[2]
            property matrix4x4 a3: win.lamps[3]
            fragmentShader: Quickshell.shellDir + "/shaders/city.frag.qsb"
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: pressedButtons & Qt.LeftButton && moved ? Qt.ClosedHandCursor : win.hot ? Qt.PointingHandCursor : Qt.OpenHandCursor
            property real x0: 0
            property real y0: 0
            property real a0: 0
            property real b0: 0
            property bool moved: false
            onPressed: ev => {
                x0 = ev.x; y0 = ev.y; a0 = win.turnTo; b0 = win.tiltTo; moved = false; win.idle = 0;
                win.hotLot = win.pick(ev.x, ev.y);
                if (ev.button !== Qt.RightButton || !win.hot) return;
                if (win.hot.canEnd) win.razing = true; else win.say(win.nice(win.hot) + " is part of the system and stays");
            }
            onPositionChanged: ev => {
                win.idle = 0;
                if (win.razing) { if (win.pick(ev.x, ev.y) !== win.hotLot) win.razing = false; return; }
                if (!(pressedButtons & Qt.LeftButton)) { win.hotLot = win.pick(ev.x, ev.y); return; }
                if (!moved && Math.hypot(ev.x - x0, ev.y - y0) < 8) return;
                moved = true;
                win.look(a0 - (ev.x - x0) * 0.004, b0 + (ev.y - y0) * 0.003, win.distTo);
            }
            onReleased: ev => { win.razing = false; if (ev.button === Qt.LeftButton && !moved && win.open && win.hot) win.go(win.hot); }
            onCanceled: win.razing = false
            onExited: if (!win.razing) win.hotLot = -1
            onWheel: ev => win.look(win.turnTo, win.tiltTo, win.distTo * (ev.angleDelta.y > 0 ? 0.88 : 1.13))
        }

        Repeater {
            model: 10
            Column {
                required property int index
                readonly property var tag: win.tags[index] ?? null
                visible: tag !== null
                x: Math.round((tag?.x ?? 0) - width / 2)
                y: Math.round((tag?.y ?? 0) - height - (tag?.first ? 26 : 12))
                opacity: tag?.hot ? 1 : 0.78
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: (parent.tag?.name ?? "").toUpperCase(); font.family: Ink.dot; font.weight: Font.Black; font.pixelSize: 17; color: parent.tag?.first ? "#ff6a5e" : "#ffffff"; style: Text.Outline; styleColor: "#a0000000" }
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: parent.tag?.size ?? ""; font.family: Ink.mono; font.pixelSize: 10; color: "#c8c8c8"; style: Text.Outline; styleColor: "#a0000000" }
            }
        }

        Column {
            x: 48; y: 84; spacing: 6
            Text { text: "METROPOLIS"; font.family: Ink.dot; font.weight: Font.Black; font.pixelSize: 40; color: "#ffffff" }
            LLabel { color: "#b0b0b0"; text: win.total + " apps" }
            Item { width: 1; height: 8 }
            Row {
                // memory in dots, swap after it in outline
                readonly property var m: Metropolis.data?.mem ?? null
                readonly property real used: m ? 1 - m.free / m.total : 0
                spacing: 4
                Repeater { model: 32; Rectangle { required property int index; width: 7; height: 7; radius: 3.5; readonly property bool on: index / 32 < parent.used; color: on ? (parent.used > 0.9 ? "#ff5f57" : "#ffffff") : "#2c2c2c" } }
            }
            LLabel { readonly property var m: Metropolis.data?.mem ?? null; color: "#b0b0b0"; text: m ? "Memory " + win.bytes(m.total - m.free) + " of " + win.bytes(m.total) + (m.swap > 0 ? "   Swap " + win.bytes(m.swap - m.swapFree) + " of " + win.bytes(m.swap) : "") : "" }
        }

        Column {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 26 }
            spacing: 8
            LText {
                anchors.horizontalCenter: parent.horizontalCenter
                color: win.hot?.first && !win.said ? "#ff8a80" : "#ffffff"; font.pixelSize: Ink.large
                text: {
                    if (win.said) return win.said;
                    const a = win.hot;
                    if (!a) return "";
                    return win.nice(a) + "   " + win.bytes(a.mem) + "   " + Math.round(a.cpu / (Metropolis.data?.cores ?? 1) * 100) + "% processor   " + a.count + (a.count === 1 ? " process" : " processes") + (a.first ? "   ·   Linux ends this first if memory runs out" : "");
                }
            }
            LLabel {
                anchors.horizontalCenter: parent.horizontalCenter
                color: "#9a9a9a"
                text: win.razing ? "Keep holding to end it" : "Height memory   Light processor   Click go there   Hold right button to end   Drag to turn   Esc close"
            }
        }
    }
}

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.services
import qs.theme

// Atrium (SUPER+Y): every window of every desktop as a lit screen in a dark hall. The light is
// path traced (shaders/atrium/trace.frag, one path per pixel and frame at a third of the
// resolution), averaged over time with reprojection, smoothed in four passes, and used by
// show.frag at full resolution. The camera starts exactly in front of the active window, so
// the picture grows out of the desktop, and flies into the window that is clicked.
PanelWindow {
    id: win

    // one panel per monitor (shell.qml). Never move one to another monitor: Quickshell then makes a
    // new window and hands the items over one by one, and the effect sources crash Qt meanwhile
    required property string modelData       // a key of Monitors
    readonly property bool gone: Monitors.gone.includes(modelData)
    readonly property bool open: Atrium.open && Atrium.screen === monName && !gone
    property bool shown: false
    // copied when made and when opened, never bound: see Monitors
    property string monName: ""
    property real sw: 1920
    property real sh: 1200
    function measure() { const m = Monitors.table[modelData]; if (m?.screen) { monName = m.name; sw = m.screen.width; sh = m.screen.height; } }
    // effects hold on to the window their sources are in, and crash Qt when that window is taken
    // away; so they are only connected while the panel is in use
    readonly property bool wired: (shown || starting) && !gone
    onGoneChanged: if (gone) { if (Atrium.screen === monName) Atrium.open = false; shown = false; }

    screen: Monitors.table[modelData].screen
    visible: (open || wired) && !gone      // unmapped otherwise: every full-screen layer costs Hyprland GPU time on every change
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    mask: Region { item: win.shown ? root : null }
    WlrLayershell.namespace: "quickshell:nex-atrium"
    WlrLayershell.layer: WlrLayer.Overlay
    // takes the keyboard when it opens, then lets go of the exclusive hold: windows on the other
    // monitor can be focused meanwhile, a click on this panel brings the keys back
    WlrLayershell.keyboardFocus: !open ? WlrKeyboardFocus.None : keysHold.running ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand
    Timer { id: keysHold; interval: 600; running: win.open }

    readonly property real fov: 0.52
    readonly property size full: Qt.size(sw, sh)
    readonly property size coarse: Qt.size(Math.round(sw / 3), Math.round(sh / 3))
    readonly property size atlasSize: Qt.size(2560, 1600)
    readonly property string dir: Quickshell.shellDir + "/shaders/atrium/"

    // ── the screens ─────────────────────────────────────────────────────
    property var shelf: []         // { address, title, class, w, h, k, col, row, cw, ch, c: [x, y, z], yaw, hw, hh, at, mon }
    property var places: []        // the same as matrices for the shaders
    property bool starting: false
    function addr(t) { const a = String(t?.address ?? ""); return a.startsWith("0x") ? a : "0x" + a; }
    function build() {
        const l = Hyprland.toplevels.values.filter(t => t.lastIpcObject?.at && t.lastIpcObject.mapped !== false && t.lastIpcObject.size[0] > 40)
            .sort((a, b) => a.lastIpcObject.focusHistoryID - b.lastIpcObject.focusHistoryID).slice(0, 8);
        // by desktop, then left to right; minimised ones last
        const ord = t => { const o = t.lastIpcObject; return (o.workspace.id > 0 ? o.workspace.id : 900) * 10000 + o.at[0]; };
        l.sort((a, b) => ord(a) - ord(b));
        // one place on the sheet more than windows: the poster
        const g = Math.ceil(Math.sqrt(l.length + 1)), cw = atlasSize.width / g, ch = atlasSize.height / g;
        const R = 6.6, gap = 0.075;
        let list = l.map((t, i) => {
            const o = t.lastIpcObject, asp = o.size[0] / o.size[1], hw = Math.min(1.32 * asp, 2.3);
            return { top: t, address: addr(t), title: t.title ?? "", cls: o.class, w: o.size[0], h: o.size[1], k: Math.min(1, cw / o.size[0], ch / o.size[1]),
                     x: (i % g) * cw, y: Math.floor(i / g) * ch, hw: hw, hh: hw / asp, at: o.at, mon: o.monitor, ws: o.workspace.id };
        });
        const need = () => list.reduce((s, v) => s + 2 * Math.atan(v.hw / R) + gap, 0);
        for (let i = 0; i < 12 && need() > 3.7; i++) list.forEach(v => { v.hw *= 0.92; v.hh *= 0.92; });
        let a = -need() / 2;
        for (const v of list) {
            const half = Math.atan(v.hw / R) + gap / 2;
            a += half;
            v.c = [R * Math.sin(a), v.hh + 0.22, 1 - R * Math.cos(a)];
            v.yaw = -a;
            a += half;
        }
        const pi = list.length, ps = Math.min(cw, ch, 700);
        list.push({ top: null, poster: true, address: "poster", title: "", cls: "poster", w: ps, h: ps, k: 1, x: (pi % g) * cw, y: Math.floor(pi / g) * ch,
                    hw: 1.65, hh: 1.65, c: [0, 4.75, -9.6], yaw: 0, at: [0, 0], mon: -1, ws: 0 });
        shelf = list;
        const none = Qt.matrix4x4();
        const m = [];
        for (let i = 0; i < 9; i++) {
            const v = list[i];
            m.push(!v ? none : Qt.matrix4x4(v.c[0], v.hw, v.x / atlasSize.width, 0,
                                             v.c[1], v.hh, v.y / atlasSize.height, 0,
                                             v.c[2], 0, v.w * v.k / atlasSize.width, 0,
                                             v.yaw, 0, v.h * v.k / atlasSize.height, 0));
        }
        places = m;
    }

    // ── camera: { eye, a (turn), b (tilt) }, looking towards -(sin a cos b, sin b, cos a cos b) ──
    property real turn: 0
    property real tilt: 0.05
    property real dist: 9.6
    property real turnTo: 0
    property real tiltTo: 0.05
    property real distTo: 9.6
    property real s: 0             // 0 in front of `front`, 1 in the hall
    property var front: null
    property var cam: null         // this frame
    property var cam0: null        // the one before
    property real clock: 0
    property real frame: 0
    property int warm: 0
    property int frames: 0
    property real framesFor: 0

    function look(y, p, d) { turnTo = y; tiltTo = Math.max(-0.12, Math.min(0.5, p)); distTo = Math.max(3, Math.min(10.4, d)); }
    function hallPose() {
        const a = turn, b = tilt, d = dist;
        const e = [d * Math.sin(a) * Math.cos(b), 1.55 + d * Math.sin(b), -0.6 + d * Math.cos(a) * Math.cos(b)];
        const lim = (v, m) => Math.max(-m, Math.min(m, v));
        return { eye: [lim(e[0], 12.2), Math.max(0.25, Math.min(6.7, e[1])), lim(e[2], 12.2)], a: a, b: b };
    }
    // where a window has exactly the size and place it has on the real screen
    function windowPose(v) {
        const mpp = 2 * v.hw / v.w, d = v.hw * sh / (fov * v.w);
        const mon = Hyprland.monitors.values.find(m => m.name === monName);
        const here = Hyprland.monitors.values.find(m => m.id === v.mon)?.name === monName;
        const px = here ? v.at[0] - (mon?.x ?? 0) + v.w / 2 - sw / 2 : 0, py = here ? v.at[1] - (mon?.y ?? 0) + v.h / 2 - sh / 2 : 0;
        const nx = Math.sin(v.yaw), nz = Math.cos(v.yaw);
        return { eye: [v.c[0] + nx * d - nz * px * mpp, v.c[1] + py * mpp, v.c[2] + nz * d + nx * px * mpp], a: v.yaw, b: 0 };
    }
    function pose() {
        const h = hallPose();
        if (!front || s >= 1) return h;
        const f = windowPose(front), k = s, mix = (x, y) => x + (y - x) * k;
        let da = h.a - f.a;
        da = Math.atan2(Math.sin(da), Math.cos(da));
        return { eye: [0, 1, 2].map(i => mix(f.eye[i], h.eye[i])), a: f.a + da * k, b: mix(f.b, h.b) };
    }
    function frameOf(p) {
        const ca = Math.cos(p.a), sa = Math.sin(p.a), cb = Math.cos(p.b), sb = Math.sin(p.b);
        return { eye: Qt.vector3d(p.eye[0], p.eye[1], p.eye[2]), ez: Qt.vector3d(-sa * cb, -sb, -ca * cb), ex: Qt.vector3d(ca, 0, -sa), ey: Qt.vector3d(-sa * sb, cb, -ca * sb) };
    }
    FrameAnimation {
        running: win.shown
        onTriggered: {
            const dt = Math.min(0.05, frameTime), e = Math.min(1, dt * 7);
            win.frames++; win.framesFor += frameTime; win.warm++;
            win.clock += dt;
            win.feel(dt);
            win.turn += (win.turnTo + (Atrium.blank ? 0 : 0.10 * Math.sin(win.clock * 0.22)) - win.turn) * e;
            win.tilt += (win.tiltTo - win.tilt) * e;
            win.dist += (win.distTo - win.dist) * e;
            win.frame = (win.frame + 1) % 100000;
            win.cam0 = win.cam;
            win.cam = win.frameOf(win.pose());
        }
    }

    // ── what the hall shows of the computer ──────────────────────────────
    property var bars: new Array(32).fill(0)
    property matrix4x4 bars0
    property matrix4x4 bars1
    property real bass: 0
    property real orbit: 0
    property vector4d level: Qt.vector4d(0, 0, 0, 0)
    readonly property var gauges: [["Battery", Battery.level], ["Processor", SystemStats.cpu], ["Memory", SystemStats.mem], ["Volume", Audio.muted ? 0 : Math.min(1, Audio.volume)]]
    property bool counting: false
    onShownChanged: if (shown !== counting) { counting = shown; SystemStats.users += shown ? 1 : -1; }
    function feel(dt) {
        const v = Cava.values, per = v.length / 16, m = [], up = Math.min(1, dt * 22), down = Math.min(1, dt * 7);
        for (let k = 0; k < 32; k++) {
            const i = k < 16 ? k : 31 - k;          // the same on both halves of the ring
            let to = 0.10 + 0.07 * Math.sin(clock * 0.9 + k * 0.785);
            if (Atrium.blank) to = Math.abs(Math.sin(clock * 2 + i * 0.9)) * (1 - i / 24);
            else if (per >= 1) { to = 0; for (let j = Math.floor(i * per); j < Math.floor((i + 1) * per); j++) to = Math.max(to, v[j]); to = Math.min(1, to); }
            m.push(bars[k] + (to - bars[k]) * (to > bars[k] ? up : down));
        }
        bars = m;
        // the shader reads [column = k % 4][row = k / 4]
        bars0 = Qt.matrix4x4(...m.slice(0, 16));
        bars1 = Qt.matrix4x4(...m.slice(16));
        const b = Atrium.blank ? 0.4 : per >= 1 ? (m[0] + m[1] + m[2]) / 3 : 0;
        bass += (b - bass) * Math.min(1, dt * 12);
        orbit = (orbit + dt * (0.35 + 3.2 * SystemStats.cpu)) % 125663.7;
        const e = Math.min(1, dt * 4), g = gauges;
        level = Qt.vector4d(level.x + (g[0][1] - level.x) * e, level.y + (g[1][1] - level.y) * e, level.z + (g[2][1] - level.z) * e, level.w + (g[3][1] - level.w) * e);
    }
    // which pillar is at (px, py); -1: none
    function pillar(px, py) {
        if (!cam) return -1;
        const u = (px / sw * 2 - 1) * sw / sh * fov, v = -(py / sh * 2 - 1) * fov;
        const d = cam.ez.plus(cam.ex.times(u)).plus(cam.ey.times(v));
        if (d.z >= 0) return -1;
        const x = cam.eye.x + d.x * (-10.7 - cam.eye.z) / d.z;
        return [-9.9, -5.2, 5.2, 9.9].findIndex(p => Math.abs(p - x) < 0.5);
    }
    readonly property string caption: {
        if (Atrium.blank) return "";
        if (hot?.poster) return Media.active ? Media.title + (Media.artist ? "  ·  " + Media.artist : "") : Qt.formatDate(new Date(), "dddd, d MMMM yyyy");
        if (hot) return hot.title;
        return hotPillar >= 0 ? gauges[hotPillar][0] + "  " + Math.round(gauges[hotPillar][1] * 100) + "%" : "";
    }
    property int hotPillar: -1
    property int coverState: 0         // Image.status of the poster

    // which screen is at (px, py)
    function pick(px, py) {
        if (!cam) return null;
        const u = (px / sw * 2 - 1) * sw / sh * fov, v = -(py / sh * 2 - 1) * fov;
        const d = cam.ez.plus(cam.ex.times(u)).plus(cam.ey.times(v));
        let best = null, near = 1e9;
        for (const w of shelf) {
            const n = Qt.vector3d(Math.sin(w.yaw), 0, Math.cos(w.yaw)), c = Qt.vector3d(w.c[0], w.c[1], w.c[2]);
            const k = d.dotProduct(n);
            if (k >= 0) continue;
            const t = c.minus(cam.eye).dotProduct(n) / k;
            if (t <= 0 || t >= near) continue;
            const q = cam.eye.plus(d.times(t)).minus(c);
            if (Math.abs(q.x * n.z - q.z * n.x) > w.hw || Math.abs(q.y) > w.hh) continue;
            near = t; best = w;
        }
        return best;
    }
    function go(v) {
        if (v.poster) { Media.togglePlaying(); return; }
        const same = Hyprland.monitors.values.find(m => m.id === v.mon)?.name === monName;
        front = v;
        landing = same || v.ws < 0;
        Atrium.open = false;
        hand.goal = v.top;
        hand.restart();
    }
    property bool landing: true
    // Hyprland ignores a focus request while this panel still holds the keyboard, and when it
    // lets go depends on the next frame: ask until the window has it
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

    // ── opening and closing ─────────────────────────────────────────────
    Timer {
        id: settle
        interval: 90
        onTriggered: {
            if (!win.starting) return;
            win.starting = false;
            win.build();
            const now = Hyprland.focusedWorkspace?.id ?? 1;
            const mine = win.shelf.filter(v => v.ws === now).sort((a, b) => a.top.lastIpcObject.focusHistoryID - b.top.lastIpcObject.focusHistoryID);
            win.front = mine[0] ?? null;
            win.cam = win.cam0 = win.frameOf(win.pose());
            win.shown = true;
            intro.restart();
        }
    }
    onOpenChanged: {
        if (open) {
            outro.stop();
            measure();
            Atrium.view = win;
            look(0, 0.05, 9.6); turn = 0; tilt = 0.05; dist = 9.6;
            s = 0; warm = 0; frames = 0; framesFor = 0; clock = 0; hot = null; hotPillar = -1; landing = true;
            root.opacity = 0;
            starting = true;
            keys.forceActiveFocus();
            Hyprland.refreshToplevels();
            settle.restart();
        } else if (shown) { intro.stop(); outro.restart(); }
        else starting = false;
    }
    SequentialAnimation {
        id: intro
        NumberAnimation { target: root; property: "opacity"; to: 1; duration: 320 }
        NumberAnimation { target: win; property: "s"; to: 1; duration: 1900; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.6, 0, 0.1, 1, 1, 1] }
    }
    SequentialAnimation {
        id: outro
        NumberAnimation { target: win; property: "s"; to: win.front && win.landing ? 0 : win.s; duration: win.front && win.landing ? 850 : 1; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.6, 0, 0.1, 1, 1, 1] }
        NumberAnimation { target: root; property: "opacity"; to: 0; duration: Ink.medium }
        ScriptAction { script: { win.shown = false; } }
    }

    // for `qs ipc call atrium …`; no titles in it
    function aim(x, y) { const v = pick(x, y); return v ? v.cls + " " + v.address : "nothing"; }
    function report() {
        const spot = v => { const q = Qt.vector3d(v.c[0], v.c[1], v.c[2]).minus(cam.eye), z = q.dotProduct(cam.ez); return z > 0 ? [Math.round(sw / 2 + q.dotProduct(cam.ex) / z / fov * sh / 2), Math.round(sh / 2 - q.dotProduct(cam.ey) / z / fov * sh / 2)] : null; };
        return JSON.stringify({ mon: monName, keys: keys.Window.active && keys.activeFocus, cover: [Media.active, Media.playing, Media.artUrl !== "", coverState], load: [SystemStats.users, bass, level.x, level.y, level.z, level.w, Cava.values.length], blank: Atrium.blank, shown: shown, opacity: root.opacity, s: s, fps: Math.round(frames / Math.max(0.001, framesFor)), wins: cam ? shelf.map(v => [v.cls, v.ws, spot(v), (Math.round(2 * v.hw * 100) / 100) + " m"]) : [] });
    }
    Component.onCompleted: { measure(); if (!Atrium.view) Atrium.view = win; }
    Component.onDestruction: { if (Atrium.view === win) Atrium.view = null; if (open) Atrium.open = false; if (counting) SystemStats.users--; }
    property var hot: null

    Item {
        id: keys
        focus: true
        Keys.onPressed: ev => {
            if (ev.key === Qt.Key_Escape) Atrium.open = false;
            else if (ev.key === Qt.Key_Left) win.look(win.turnTo - 0.35, win.tiltTo, win.distTo);
            else if (ev.key === Qt.Key_Right) win.look(win.turnTo + 0.35, win.tiltTo, win.distTo);
            else if (ev.key === Qt.Key_Up) win.look(win.turnTo, win.tiltTo, win.distTo - 1);
            else if (ev.key === Qt.Key_Down) win.look(win.turnTo, win.tiltTo, win.distTo + 1);
            else return;
            ev.accepted = true;
        }
    }

    component Tex: ShaderEffectSource { hideSource: true; live: win.shown; smooth: false; visible: false; format: ShaderEffectSource.RGBA32F; textureSize: win.coarse }
    component Lit: ShaderEffect {
        blending: false
        property var atlas: win.wired ? atlasTex : null
        property var digits: win.wired ? digitTex : null
        property real frame: win.frame
        property real count: win.shelf.length
        property real fov: win.fov
        property real power: 11
        property real fresh: win.warm < 3 ? 1 : 0
        property size size: win.full
        property size res: win.coarse
        property vector3d eye: win.cam?.eye ?? Qt.vector3d(0, 1, 0)
        property vector3d ex: win.cam?.ex ?? Qt.vector3d(1, 0, 0)
        property vector3d ey: win.cam?.ey ?? Qt.vector3d(0, 1, 0)
        property vector3d ez: win.cam?.ez ?? Qt.vector3d(0, 0, -1)
        property vector3d eye0: win.cam0?.eye ?? Qt.vector3d(0, 1, 0)
        property vector3d ex0: win.cam0?.ex ?? Qt.vector3d(1, 0, 0)
        property vector3d ey0: win.cam0?.ey ?? Qt.vector3d(0, 1, 0)
        property vector3d ez0: win.cam0?.ez ?? Qt.vector3d(0, 0, -1)
        property matrix4x4 w0: win.places[0] ?? Qt.matrix4x4()
        property matrix4x4 w1: win.places[1] ?? Qt.matrix4x4()
        property matrix4x4 w2: win.places[2] ?? Qt.matrix4x4()
        property matrix4x4 w3: win.places[3] ?? Qt.matrix4x4()
        property matrix4x4 w4: win.places[4] ?? Qt.matrix4x4()
        property matrix4x4 w5: win.places[5] ?? Qt.matrix4x4()
        property matrix4x4 w6: win.places[6] ?? Qt.matrix4x4()
        property matrix4x4 w7: win.places[7] ?? Qt.matrix4x4()
        property matrix4x4 w8: win.places[8] ?? Qt.matrix4x4()
        property matrix4x4 s0: win.bars0
        property matrix4x4 s1: win.bars1
        property vector4d level: win.level
        property real time: win.clock
        property real orbit: win.orbit
        property real bass: win.bass
        property real rain: Weather.raining ? 1 : 0
    }
    component Blur: ShaderEffect {
        width: win.coarse.width; height: win.coarse.height
        blending: false
        property var light
        property size res: win.coarse
        property real stride: 1
        property real frame: win.frame
        fragmentShader: win.dir + "smooth.frag.qsb"
    }

    Item {
        id: root
        anchors.fill: parent
        visible: win.shown

        // all windows on one sheet, side by side
        Item {
            id: sheet
            width: win.atlasSize.width; height: win.atlasSize.height
            Rectangle { anchors.fill: parent; color: "#000000" }
            Repeater {
                model: win.shelf
                Item {
                    id: pane
                    required property var modelData
                    required property int index
                    x: modelData.x; y: modelData.y
                    width: modelData.w; height: modelData.h
                    scale: modelData.k; transformOrigin: Item.TopLeft
                    Rectangle { anchors.fill: parent; color: "#161616" }
                    ScreencopyView {
                        anchors.fill: parent
                        captureSource: win.shown && !Atrium.blank && pane.modelData.top ? pane.modelData.top.wayland : null
                        live: true
                    }
                    // the poster: the cover of what is playing, or the date in dots
                    Rectangle {
                        visible: pane.modelData.poster === true
                        anchors.fill: parent
                        color: "#0b0b0b"
                        Column {
                            anchors.centerIn: parent
                            visible: cover.status !== Image.Ready
                            Text { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatDate(tick.date, "ddd").toUpperCase(); font.family: Ink.dot; font.weight: Font.Black; font.pixelSize: pane.height * 0.2; color: "#8a8a8a" }
                            Text { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatDate(tick.date, "d"); font.family: Ink.dot; font.weight: Font.Black; font.pixelSize: pane.height * 0.52; color: "#ffffff" }
                        }
                        Image {
                            id: cover
                            anchors.fill: parent
                            source: pane.modelData.poster && !Atrium.blank && Media.active ? Media.artUrl : ""
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            onStatusChanged: if (pane.modelData.poster) win.coverState = status
                            opacity: Media.playing ? 1 : 0.45
                            Behavior on opacity { NumberAnimation { duration: Ink.slow } }
                        }
                    }
                    // the test mode: made-up contents, some dark, some bright
                    Rectangle {
                        id: fake
                        readonly property int nr: pane.index
                        visible: Atrium.blank && !pane.modelData.poster
                        anchors.fill: parent
                        color: ["#151515", "#e9e9e9", "#101a30", "#2a1016", "#0f2418"][nr % 5]
                        Column {
                            x: 40; y: 40; spacing: 22
                            Repeater { model: Atrium.blank ? Math.max(0, Math.floor((pane.height - 60) / 44)) : 0; Rectangle { required property int index; width: Math.max(20, (pane.width - 80) * (0.25 + 0.7 * Math.abs(Math.sin(index * 2.3 + fake.nr)))); height: 22; color: fake.nr % 5 === 1 ? "#404040" : index % 4 === 0 ? "#ffffff" : ["#a8a8a8", "#000000", "#5aa0ff", "#ff7a6a", "#66e09a"][fake.nr % 5] } }
                        }
                    }
                }
            }
        }
        ShaderEffectSource { id: atlasTex; sourceItem: win.wired ? sheet : null; hideSource: true; live: win.shown; smooth: true; mipmap: true; visible: false; textureSize: win.atlasSize }

        // the time in 5 x 7 dots; every lit pixel becomes a ball
        Canvas {
            id: digits
            width: 29; height: 7
            antialiasing: false; smooth: false
            readonly property string time: Qt.formatTime(tick.date, "HH:mm")
            SystemClock { id: tick; precision: SystemClock.Minutes; enabled: win.shown || win.starting }
            readonly property var font: ({ "0": [14, 17, 19, 21, 25, 17, 14], "1": [4, 12, 4, 4, 4, 4, 14], "2": [14, 17, 1, 2, 4, 8, 31], "3": [31, 2, 4, 2, 1, 17, 14], "4": [2, 6, 10, 18, 31, 2, 2],
                "5": [31, 16, 30, 1, 1, 17, 14], "6": [6, 8, 16, 30, 17, 17, 14], "7": [31, 1, 2, 4, 8, 8, 8], "8": [14, 17, 17, 14, 17, 17, 14], "9": [14, 17, 17, 15, 1, 2, 12] })
            onTimeChanged: requestPaint()
            onVisibleChanged: requestPaint()
            onPaint: {
                const ctx = getContext("2d");
                ctx.fillStyle = "#000000"; ctx.fillRect(0, 0, 29, 7);
                ctx.fillStyle = "#ffffff";
                const put = (ch, x) => font[ch].forEach((row, y) => { for (let i = 0; i < 5; i++) if (row >> (4 - i) & 1) ctx.fillRect(x + i, y, 1, 1); });
                put(time[0], 1); put(time[1], 7); put(time[3], 17); put(time[4], 23);
                ctx.fillRect(14, 2, 1, 1); ctx.fillRect(14, 4, 1, 1);
            }
        }
        ShaderEffectSource { id: digitTex; sourceItem: win.wired ? digits : null; hideSource: true; live: win.shown; smooth: false; visible: false; textureSize: Qt.size(29, 7) }

        Lit { id: trace; width: win.coarse.width; height: win.coarse.height; property var light: win.wired ? traceTex : null; fragmentShader: win.dir + "trace.frag.qsb" }
        Tex { id: traceTex; sourceItem: win.wired ? trace : null; recursive: true }
        Blur { id: b1; light: win.wired ? traceTex : null; stride: 1 }
        Tex { id: t1; sourceItem: win.wired ? b1 : null }
        Blur { id: b2; light: win.wired ? t1 : null; stride: 2 }
        Tex { id: t2; sourceItem: win.wired ? b2 : null }
        Blur { id: b3; light: win.wired ? t2 : null; stride: 4 }
        Tex { id: t3; sourceItem: win.wired ? b3 : null }
        Blur { id: b4; light: win.wired ? t3 : null; stride: 8 }
        Tex { id: t4; sourceItem: win.wired ? b4 : null }

        Lit { anchors.fill: parent; blending: true; property var light: win.wired ? t4 : null; fragmentShader: win.dir + "show.frag.qsb" }

        MouseArea {
            anchors.fill: parent
            enabled: !Atrium.blank
            hoverEnabled: true
            cursorShape: pressed ? Qt.ClosedHandCursor : win.hot ? Qt.PointingHandCursor : Qt.OpenHandCursor
            property real x0: 0
            property real y0: 0
            property real a0: 0
            property real b0: 0
            property bool moved: false
            onPressed: ev => { x0 = ev.x; y0 = ev.y; a0 = win.turnTo; b0 = win.tiltTo; moved = false; }
            onPositionChanged: ev => {
                if (!pressed) { win.hot = win.s === 1 ? win.pick(ev.x, ev.y) : null; win.hotPillar = win.s === 1 && !win.hot ? win.pillar(ev.x, ev.y) : -1; return; }
                if (!moved && Math.hypot(ev.x - x0, ev.y - y0) < 8) return;
                moved = true;
                win.look(a0 - (ev.x - x0) * 0.0035, b0 + (ev.y - y0) * 0.002, win.distTo);
            }
            onReleased: ev => { if (moved || !win.open || win.s < 1) return; const v = win.pick(ev.x, ev.y); if (v) win.go(v); }
            onWheel: ev => win.look(win.turnTo, win.tiltTo, win.distTo - Math.sign(ev.angleDelta.y) * 0.7)
        }
        LText {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 54 }
            width: Math.min(implicitWidth, 900)
            color: "#ffffff"; font.pixelSize: Ink.large
            text: win.caption
            opacity: win.s === 1 ? 1 : 0
        }
        LLabel {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 26 }
            color: "#9a9a9a"
            text: "Drag to look around   Wheel closer   Click a window to go there   Esc close"
            opacity: win.s === 1 ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Ink.slow } }
        }
    }
}

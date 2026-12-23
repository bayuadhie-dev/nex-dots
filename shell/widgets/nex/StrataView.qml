import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.services
import qs.theme

// Strata (SUPER+A): the desktops as floors of a building, their windows floating above them.
//
// The camera is worked out here. World: x right, y down (as on the screen), z up from the
// floor, origin in the middle of the building. A point is turned by `yaw` around z, tipped
// by `pitch` around x, divided by its distance and scaled. Every surface is a plane of equal
// z, so drawing low z first is always right, and a screen point can be taken back to a plane
// exactly (unproject), which is how the mouse finds windows. With t = 0 the whole thing is
// the identity: the picture starts and ends on the real windows.
PanelWindow {
    id: win

    // one panel per monitor (shell.qml). Never move one to another monitor: Quickshell then makes a
    // new window and hands the items over one by one, and the effect sources crash Qt meanwhile
    required property string modelData       // a key of Monitors
    readonly property bool gone: Monitors.gone.includes(modelData)
    readonly property bool open: Strata.open && Strata.screen === monName && !gone
    property bool shown: false
    // copied when made and when opened, never bound: see Monitors
    property string monName: ""
    property real sw: 1920
    property real sh: 1200
    function measure() { const m = Monitors.table[modelData]; if (m?.screen) { monName = m.name; sw = m.screen.width; sh = m.screen.height; } }
    // effects hold on to the window their sources are in, and crash Qt when that window is taken
    // away; so they are only connected while the panel is in use
    readonly property bool wired: (shown || starting) && !gone
    onGoneChanged: if (gone) { if (Strata.screen === monName) Strata.open = false; shown = false; }

    screen: Monitors.table[modelData].screen
    visible: (open || wired) && !gone      // unmapped otherwise: every full-screen layer costs Hyprland GPU time on every change
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    mask: Region { item: win.shown ? root : null }
    WlrLayershell.namespace: "quickshell:nex-strata"
    WlrLayershell.layer: WlrLayer.Overlay
    // takes the keyboard when it opens, then lets go of the exclusive hold: windows on the other
    // monitor can be focused meanwhile, a click on this panel brings the keys back
    WlrLayershell.keyboardFocus: !open ? WlrKeyboardFocus.None : keysHold.running ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand
    Timer { id: keysHold; interval: 600; running: win.open }


    // ── building ────────────────────────────────────────────────────────
    readonly property real storey: 580
    property var floors: []        // bottom first: { kind, id, name, w, h, mx, my, mon }
    property int home: 0           // the floor the picture opens from / closes to
    property int peel: 99          // floors above this one are ghosts
    property var ranks: ({})       // address -> { floor, n, of } stacking order on its floor
    property bool starting: false
    property int filled: 0         // windows whose picture arrived, for the report

    function addr(t) { const a = String(t?.address ?? ""); return a.startsWith("0x") ? a : "0x" + a; }
    function floorIdOf(t) {
        const w = t.lastIpcObject?.workspace;
        return !w ? 0 : w.name === "special:minimized" ? -99 : w.id > 0 ? w.id : 0;
    }
    function build() {
        const spot = m => { const s = m?.scale || 1; return { w: (m?.width ?? sw) / s, h: (m?.height ?? sh) / s, mx: m?.x ?? 0, my: m?.y ?? 0, mon: m?.name ?? "" }; };
        const list = [];
        const mine = Hyprland.monitors.values.find(m => m.name === monName);
        const tops = Hyprland.toplevels.values.filter(t => t.lastIpcObject?.at && t.lastIpcObject.mapped !== false);
        if (tops.some(t => floorIdOf(t) === -99)) list.push(Object.assign({ kind: "min", id: -99, name: "Minimized" }, spot(mine)));
        const ws = Hyprland.workspaces.values.filter(w => w.id > 0).sort((a, b) => a.id - b.id);
        for (const w of ws) list.push(Object.assign({ kind: "desk", id: w.id, name: w.name === String(w.id) ? "Desktop" : w.name }, spot(w.monitor ?? mine)));
        list.push(Object.assign({ kind: "new", id: Math.max(0, ...ws.map(w => w.id)) + 1, name: "New desktop" }, spot(mine)));
        const r = {};
        list.forEach((f, i) => {
            const on = tops.filter(t => floorIdOf(t) === f.id).map(t => t.lastIpcObject);
            // tiles lie lowest; among floating ones the last used is on top
            on.sort((a, b) => (a.floating - b.floating) || (b.focusHistoryID - a.focusHistoryID));
            on.forEach((o, n) => r[o.address] = { floor: i, n: n, of: on.length });
        });
        floors = list;
        ranks = r;
    }
    // Hyprland answers a refresh a moment later
    function refresh() { Hyprland.refreshToplevels(); Hyprland.refreshWorkspaces(); Hyprland.refreshMonitors(); settle.restart(); }
    Timer { id: settle; interval: 90; onTriggered: win.arrange() }
    function arrange() {
        build();
        fit();
        if (!starting) return;
        starting = false;
        const now = Hyprland.focusedWorkspace?.id ?? 1;
        home = Math.max(0, floors.findIndex(f => f.id === now));
        shown = true;
        rise.restart();
    }

    // ── camera ──────────────────────────────────────────────────────────
    readonly property real restYaw: -34
    readonly property real restPitch: 67
    property real t: 0
    property real yaw: restYaw     // degrees
    property real pitch: restPitch
    property real zoom: 1
    property real fitScale: 0.5
    property real shiftX: 0
    property real shiftY: 0
    property bool turning: false
    Behavior on yaw { enabled: !win.turning && win.t === 1; NumberAnimation { duration: Ink.slow; easing.type: Easing.OutCubic } }
    Behavior on pitch { enabled: !win.turning && win.t === 1; NumberAnimation { duration: Ink.slow; easing.type: Easing.OutCubic } }
    Behavior on zoom { NumberAnimation { duration: Ink.fast; easing.type: Easing.OutCubic } }

    readonly property real cy: Math.cos(yaw * t * Math.PI / 180)
    readonly property real sy: Math.sin(yaw * t * Math.PI / 180)
    readonly property real cp: Math.cos(pitch * t * Math.PI / 180)
    readonly property real sp: Math.sin(pitch * t * Math.PI / 180)
    readonly property real dist: Math.max(3400, floors.length * storey * 1.7)
    readonly property real size: 1 + (fitScale * zoom - 1) * t
    readonly property real ox: sw / 2 + shiftX * t
    readonly property real oy: sh / 2 + shiftY * t
    function levelZ(i) { return (i - (floors.length - 1) / 2) * storey * t; }

    // matrix of an item whose local (u, v) sits at world (x + u, y + v, z)
    function plane(x, y, z) {
        const s = size, D = dist;
        const x0 = x * cy - y * sy, y0 = x * sy + y * cy;
        const Aw = -sy * sp / D, Bw = -cy * sp / D, W0 = 1 - (y0 * sp + z * cp) / D;
        return Qt.matrix4x4(s * cy + ox * Aw, -s * sy + ox * Bw, 0, s * x0 + ox * W0,
                            s * sy * cp + oy * Aw, s * cy * cp + oy * Bw, 0, s * (y0 * cp - z * sp) + oy * W0,
                            0, 0, 1, 0,
                            Aw, Bw, 0, W0);
    }
    function project(x, y, z) {
        const x1 = x * cy - y * sy, y1 = x * sy + y * cy;
        const w = 1 - (y1 * sp + z * cp) / dist;
        return Qt.point(ox + size * x1 / w, oy + size * (y1 * cp - z * sp) / w);
    }
    // the point of plane z seen at screen (px, py), or null (behind the horizon)
    function unproject(px, py, z) {
        const a = (px - ox) / size, b = (py - oy) / size;
        const den = cp + b * sp / dist;
        if (den < 1e-4) return null;
        const y1 = (b - b * z * cp / dist + z * sp) / den;
        const w = 1 - (y1 * sp + z * cp) / dist;
        if (w < 0.05) return null;
        const x1 = a * w;
        return { x: x1 * cy + y1 * sy, y: -x1 * sy + y1 * cy };
    }
    // scale and shift that show the whole building from the resting angle
    function fit() {
        const Y = restYaw * Math.PI / 180, P = restPitch * Math.PI / 180;
        let l = 1e9, r = -1e9, u = 1e9, d = -1e9;
        floors.forEach((f, i) => {
            const z = (i - (floors.length - 1) / 2) * storey;
            for (const [x, y] of [[-1, -1], [1, -1], [1, 1], [-1, 1]]) {
                const X = x * f.w / 2, V = y * f.h / 2;
                const x1 = X * Math.cos(Y) - V * Math.sin(Y), y1 = X * Math.sin(Y) + V * Math.cos(Y);
                const w = 1 - (y1 * Math.sin(P) + z * Math.cos(P)) / dist;
                const a = x1 / w, b = (y1 * Math.cos(P) - z * Math.sin(P)) / w;
                l = Math.min(l, a); r = Math.max(r, a); u = Math.min(u, b); d = Math.max(d, b);
            }
        });
        fitScale = Math.min((sw - 420) / (r - l), (sh - 190) / (d - u));
        shiftX = -(l + r) / 2 * fitScale;
        shiftY = -(u + d) / 2 * fitScale;
    }
    function look(y, p, z) { yaw = y; pitch = Math.max(0, Math.min(82, p)); zoom = Math.max(0.5, Math.min(4, z)); }

    // ── opening and closing ─────────────────────────────────────────────
    onOpenChanged: {
        if (open) {
            fall.stop(); fade.stop();
            measure();
            Strata.view = win;
            t = 0; peel = 99; carried = ""; hot = null;
            look(restYaw, restPitch, 1);
            root.opacity = 1;
            starting = true;
            filled = 0;
            keys.forceActiveFocus();
            refresh();
        } else if (shown) {
            rise.stop();
            carried = "";
            // land on the real windows if they are on this screen, otherwise just fade
            if (floors[home]?.mon === monName && floors[home]?.kind === "desk") fall.restart();
            else fade.restart();
        } else starting = false;
    }
    NumberAnimation { id: rise; target: win; property: "t"; to: 1; duration: 900; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.45, 0, 0.1, 1, 1, 1] }
    SequentialAnimation {
        id: fall
        NumberAnimation { target: win; property: "t"; to: 0; duration: 520; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.5, 0, 0.1, 1, 1, 1] }
        NumberAnimation { target: root; property: "opacity"; to: 0; duration: 120 }
        ScriptAction { script: { win.shown = false; } }
    }
    SequentialAnimation {
        id: fade
        NumberAnimation { target: root; property: "opacity"; to: 0; duration: Ink.medium }
        ScriptAction { script: { win.shown = false; win.t = 0; } }
    }

    // ── what the mouse is on ────────────────────────────────────────────
    property var hot: null         // { floor, address } under the mouse
    property string carried: ""    // address of the window being dragged
    property int carryFloor: -1
    property real carryX: 0        // its middle, in world coordinates
    property real carryY: 0

    function liftOf(r) { return (46 + r.n * Math.min(64, 250 / r.of)) * t; }
    function boxOf(o) {            // window in world coordinates
        const r = ranks[o.address], f = r ? floors[r.floor] : null;
        if (!f) return null;
        return { x: o.at[0] - f.mx - f.w / 2, y: o.at[1] - f.my - f.h / 2, w: o.size[0], h: o.size[1], z: levelZ(r.floor) + liftOf(r), floor: r.floor };
    }
    function objects() { return Hyprland.toplevels.values.map(t => t.lastIpcObject).filter(o => o?.at && ranks[o.address]); }
    function pick(px, py, floorsOnly) {
        for (let i = Math.min(peel, floors.length - 1); i >= 0; i--) {
            if (!floorsOnly) {
                const on = objects().filter(o => ranks[o.address].floor === i).sort((a, b) => ranks[b.address].n - ranks[a.address].n);
                for (const o of on) {
                    const b = boxOf(o), p = unproject(px, py, b.z);
                    if (p && p.x >= b.x && p.x <= b.x + b.w && p.y >= b.y && p.y <= b.y + b.h) return { floor: i, address: o.address };
                }
            }
            const f = floors[i], q = unproject(px, py, levelZ(i));
            if (q && Math.abs(q.x) <= f.w / 2 && Math.abs(q.y) <= f.h / 2) return { floor: i, address: "", x: q.x, y: q.y };
        }
        return null;
    }

    function go(h) {
        const f = floors[h.floor];
        if (!f) return;
        const top = h.address ? Hyprland.toplevels.values.find(x => addr(x) === h.address) : null;
        if (f.kind === "min") { if (!top) return; Dock.restore(top); }
        else if (top) { home = h.floor; Dock.focusWindow(top); }
        else { home = h.floor; Hyprland.dispatch(`hl.dsp.focus({ workspace = ${f.id} })`); }
        Strata.open = false;
    }
    function drop(address, i, x, y) {
        const f = floors[i], r = ranks[address];
        const o = objects().find(v => v.address === address);
        if (!f || !o || !/^0x[0-9a-f]+$/.test(address)) return;
        const w = `window = "address:${address}"`;
        if (r.floor !== i) Hyprland.dispatch(`hl.dsp.window.move({ ${w}, workspace = ${f.kind === "min" ? '"special:minimized"' : f.id}, follow = false })`);
        // a floating window also stays where it was put
        if (o.floating && f.kind === "desk") {
            const nx = Math.max(10, Math.min(f.w - o.size[0] - 10, x + f.w / 2 - o.size[0] / 2));
            const ny = Math.max(46, Math.min(f.h - o.size[1] - 10, y + f.h / 2 - o.size[1] / 2));
            Hyprland.dispatch(`hl.dsp.window.move({ ${w}, x = ${Math.round(f.mx + nx)}, y = ${Math.round(f.my + ny)} })`);
        }
        refresh();
    }


    // for `qs ipc call strata …`; no titles in it
    function carry(address, i) {
        if (!floors[i] || !ranks[address]) return "no such window or floor";
        drop(address, i, 0, 0);
        return "ok";
    }
    function report() {
        const wins = objects().map(o => {
            const b = boxOf(o), p = project(b.x + b.w / 2, b.y + b.h / 2, b.z), q = unproject(p.x, p.y, b.z), h = pick(p.x, p.y, false);
            return { a: o.address, c: o.class, floor: b.floor, n: ranks[o.address].n, at: [Math.round(p.x), Math.round(p.y)],
                     err: q ? Math.max(Math.abs(q.x - b.x - b.w / 2), Math.abs(q.y - b.y - b.h / 2)).toFixed(4) : "none",
                     picks: h?.address === o.address ? "itself" : h ? "floor " + h.floor + " " + h.address : "nothing" };
        });
        return JSON.stringify({ mon: monName, blank: Strata.blank, shown: shown, t: t, filled: filled, scale: fitScale, floors: floors.map(f => f.id + " " + f.name + "@" + f.mon), home: home, wins: wins });
    }
    Component.onCompleted: { measure(); if (!Strata.view) Strata.view = win; }
    Component.onDestruction: { if (Strata.view === win) Strata.view = null; if (open) Strata.open = false; }

    Item {
        id: keys
        focus: true
        Keys.onPressed: ev => {
            const n = ev.key - Qt.Key_0, top = win.floors.length - 1;
            if (ev.key === Qt.Key_Escape) Strata.open = false;
            else if (ev.key === Qt.Key_Left) win.yaw -= 15;
            else if (ev.key === Qt.Key_Right) win.yaw += 15;
            else if (ev.key === Qt.Key_Down) win.peel = Math.max(0, Math.min(win.peel, top) - 1);
            else if (ev.key === Qt.Key_Up) win.peel = Math.min(top, win.peel + 1);
            else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) win.go({ floor: Math.min(win.peel, top), address: "" });
            else if (n >= 1 && n <= 9) { const i = win.floors.findIndex(f => f.kind === "desk" && f.id === n); if (i >= 0) win.go({ floor: i, address: "" }); }
            else return;
            ev.accepted = true;
        }
    }

    Item {
        id: root
        anchors.fill: parent
        visible: win.shown

        Rectangle {
            anchors.fill: parent
            color: Ink.dark ? "#050505" : "#e9e9e7"
            opacity: Math.min(1, win.t * 2.6)
        }

        Item {
            id: scene
            anchors.fill: parent

            Repeater {
                model: win.floors
                Item {
                    id: plate
                    required property var modelData
                    required property int index
                    readonly property bool fresh: modelData.kind === "new"
                    readonly property bool lit: win.carried !== "" ? win.carryFloor === index : win.hot?.floor === index
                    width: modelData.w; height: modelData.h
                    z: index * 1000
                    opacity: win.t * (index > win.peel ? 0.12 : 1)
                    transform: Matrix4x4 { matrix: win.plane(-plate.width / 2, -plate.height / 2, win.levelZ(plate.index)) }
                    Rectangle {
                        anchors.fill: parent
                        radius: 26
                        antialiasing: true
                        color: Ink.dark ? Qt.rgba(0.075, 0.075, 0.075, plate.fresh ? 0.35 : 0.9) : Qt.rgba(0.99, 0.99, 0.985, plate.fresh ? 0.35 : 0.9)
                        border.width: plate.lit ? 7 : 3
                        border.color: plate.lit ? Ink.text : Ink.strokeStrong
                    }
                    DotGrid { anchors { fill: parent; margins: 30 } step: 48; dot: 5; ink: Ink.tint(plate.fresh ? 0.08 : 0.16) }
                    DotText { anchors.centerIn: parent; visible: plate.fresh; text: "+"; font.pixelSize: 420; opacity: plate.lit ? 1 : 0.35 }
                }
            }

            // shadows on the floors: what makes the height readable
            Repeater {
                model: Hyprland.toplevels
                Rectangle {
                    id: shade
                    required property var modelData
                    readonly property var o: modelData.lastIpcObject
                    readonly property var r: o ? win.ranks[o.address] : undefined
                    readonly property var b: r && o.at ? win.boxOf(o) : null
                    visible: b !== null && win.carried !== o.address && win.t > 0
                    width: b?.w ?? 0; height: b?.h ?? 0
                    z: r ? r.floor * 1000 + 1 : 0
                    radius: 14; antialiasing: true
                    color: "#000000"
                    opacity: (Ink.dark ? 0.55 : 0.16) * win.t * (r && r.floor > win.peel ? 0.1 : 1)
                    transform: Matrix4x4 { matrix: shade.b ? win.plane(shade.b.x, shade.b.y, win.levelZ(shade.b.floor)) : Qt.matrix4x4() }
                }
            }

            Repeater {
                model: Hyprland.toplevels
                Item {
                    id: pane
                    required property var modelData
                    readonly property var o: modelData.lastIpcObject
                    readonly property var r: o ? win.ranks[o.address] : undefined
                    readonly property var b: r && o.at ? win.boxOf(o) : null
                    readonly property bool held: b !== null && win.carried === o.address
                    readonly property bool lit: b !== null && (held || (win.carried === "" && win.hot?.address === o.address))
                    readonly property bool ghost: !held && r !== undefined && r.floor > win.peel
                    property real hover: lit ? 34 : 0
                    Behavior on hover { NumberAnimation { duration: Ink.fast; easing.type: Easing.OutCubic } }

                    visible: b !== null
                    width: b?.w ?? 0; height: b?.h ?? 0
                    z: !b ? 0 : held ? win.carryFloor * 1000 + 900 : r.floor * 1000 + 10 + r.n
                    opacity: !b ? 0 : (r.floor === win.home ? 1 : Math.min(1, win.t * 1.6)) * (ghost ? 0.12 : 1)
                    transform: Matrix4x4 {
                        matrix: !pane.b ? Qt.matrix4x4()
                              : pane.held ? win.plane(win.carryX - pane.b.w / 2, win.carryY - pane.b.h / 2, win.levelZ(win.carryFloor) + 190)
                              : win.plane(pane.b.x, pane.b.y, pane.b.z + pane.hover * win.t)
                    }

                    Item {
                        anchors.fill: parent
                        // drawn flat once per change, then tilted with mipmaps: no shimmer
                        layer.enabled: win.wired && pane.visible && win.shown
                        layer.smooth: true
                        layer.mipmap: true
                        Rectangle { anchors.fill: parent; color: Ink.dark ? "#1a1a1a" : "#ffffff" }
                        LText { anchors.centerIn: parent; text: Strata.blank ? pane.o?.class ?? "" : pane.modelData.title ?? ""; font.pixelSize: 40; width: parent.width - 80; horizontalAlignment: Text.AlignHCenter; color: Ink.textDim }
                        ScreencopyView {
                            onHasContentChanged: if (hasContent) win.filled++
                            anchors.fill: parent
                            captureSource: (win.shown || win.starting) && !Strata.blank ? pane.modelData.wayland : null
                            live: true
                        }
                    }
                    Rectangle {
                        anchors { fill: parent; margins: -3 }
                        color: "transparent"; antialiasing: true; radius: 4
                        border.width: pane.lit ? 7 : 3
                        border.color: pane.lit ? Ink.text : Ink.strokeStrong
                        opacity: win.t
                    }
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            property real x0: 0
            property real y0: 0
            property real yaw0: 0
            property real pitch0: 0
            property var grabbed: null
            property bool moved: false
            cursorShape: win.turning || win.carried ? Qt.ClosedHandCursor : win.hot ? Qt.PointingHandCursor : Qt.OpenHandCursor

            onPressed: ev => {
                x0 = ev.x; y0 = ev.y; yaw0 = win.yaw; pitch0 = win.pitch; moved = false;
                grabbed = win.t === 1 && ev.button === Qt.LeftButton ? win.pick(ev.x, ev.y, false) : null;
            }
            onPositionChanged: ev => {
                if (!win.open || win.t < 1) return;
                if (!pressed) { win.hot = win.pick(ev.x, ev.y, false); return; }
                if (!moved && Math.hypot(ev.x - x0, ev.y - y0) < 8) return;
                moved = true;
                if (grabbed?.address) {
                    const h = win.pick(ev.x, ev.y, true);
                    if (h) { win.carryFloor = h.floor; win.carryX = h.x; win.carryY = h.y; win.carried = grabbed.address; }
                } else {
                    win.turning = true;
                    win.yaw = yaw0 + (ev.x - x0) * 0.25;
                    win.pitch = Math.max(0, Math.min(82, pitch0 - (ev.y - y0) * 0.2));
                }
            }
            onReleased: ev => {
                win.turning = false;
                if (win.carried) {
                    // let go outside every floor: it goes back
                    if (win.pick(ev.x, ev.y, true)) win.drop(win.carried, win.carryFloor, win.carryX, win.carryY);
                    win.carried = ""; win.carryFloor = -1;
                } else if (!moved && win.open && win.t === 1) {
                    if (grabbed) win.go(grabbed); else if (ev.button === Qt.LeftButton) Strata.open = false;
                }
                grabbed = null;
            }
            onCanceled: { win.turning = false; win.carried = ""; win.carryFloor = -1; grabbed = null; }
            onWheel: ev => win.zoom = Math.max(0.5, Math.min(4, win.zoom * (ev.angleDelta.y > 0 ? 1.12 : 1 / 1.12)))
        }

        // names stay upright, at the left end of their floor
        Repeater {
            model: win.floors
            Column {
                id: tag
                required property var modelData
                required property int index
                readonly property var spot: {
                    let best = null;
                    for (const [x, y] of [[-1, -1], [1, -1], [1, 1], [-1, 1]]) {
                        const p = win.project(x * modelData.w / 2, y * modelData.h / 2, win.levelZ(index));
                        if (!best || p.x < best.x) best = p;
                    }
                    return best;
                }
                x: Math.max(20, spot.x - width - 22); y: spot.y - height / 2
                opacity: Math.max(0, win.t * 3 - 2) * (index > win.peel ? 0.3 : 1)
                DotText { anchors.right: parent.right; visible: tag.modelData.kind === "desk"; text: tag.modelData.id; font.pixelSize: 40 }
                LLabel { anchors.right: parent.right; text: tag.modelData.name; color: win.hot?.floor === tag.index || win.carryFloor === tag.index ? Ink.text : Ink.textDim }
            }
        }

        DotText { x: 48; y: 38; text: "STRATA"; font.pixelSize: 44; opacity: Math.max(0, win.t * 3 - 2) }
        LText {
            readonly property var o: win.hot?.address && !Strata.blank ? win.objects().find(v => v.address === win.hot.address) : null
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 54 }
            width: Math.min(implicitWidth, 900)
            text: o?.title ?? ""
            font.pixelSize: Ink.large
            opacity: Math.max(0, win.t * 3 - 2)
        }
        LLabel {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 26 }
            color: Ink.textFaint
            opacity: Math.max(0, win.t * 3 - 2)
            text: "Drag the space to turn   Drag a window to another floor   Wheel zoom   Up Down lift floors away   Esc close"
        }
    }
}

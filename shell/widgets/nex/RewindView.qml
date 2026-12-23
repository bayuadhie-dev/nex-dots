import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.services
import qs.theme

// Rewind (SUPER+T): the day as a strip of dots, and above it the desktops as they were at the
// moment under the playhead. Scrub and the windows fly to where they used to be; Space replays
// the whole day; Enter puts the real windows back that way. Data: services/Rewind.qml.
PanelWindow {
    id: win

    readonly property bool open: Rewind.open
    property bool shown: false
    property var targetScreen: Quickshell.screens[0]
    screen: targetScreen
    visible: true
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    mask: Region { item: win.shown ? root : null }
    WlrLayershell.namespace: "quickshell:nex-rewind"
    WlrLayershell.layer: WlrLayer.Overlay
    // takes the keyboard when it opens, then lets go of the exclusive hold: windows on the other
    // monitor can be focused meanwhile, a click on this panel brings the keys back
    WlrLayershell.keyboardFocus: !open ? WlrKeyboardFocus.None : keysHold.running ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand
    Timer { id: keysHold; interval: 600; running: win.open }

    // ── state ─────────────────────────────────────────────────────────────
    property string day: ""
    property var records: []
    property double now: Date.now()
    property double cursor: 0          // the moment being looked at (ms)
    property bool playing: false

    readonly property bool isToday: day === Rewind.todayKey
    readonly property double dayStart: {
        const p = day.split("-");
        return p.length === 3 ? new Date(+p[0], +p[1] - 1, +p[2]).getTime() : 0;
    }
    readonly property double dayMs: 86400000
    readonly property int index: Rewind.indexAt(records, cursor)
    readonly property var rec: index >= 0 ? records[index] : null
    readonly property double recEnd: rec ? (isToday && index === records.length - 1 ? now : rec.e) : 0
    readonly property bool asleep: !rec || cursor > recEnd + 6 * 60000
    readonly property bool live: isToday && index === records.length - 1
    readonly property var here: {
        const m = {};
        for (const w of rec?.w ?? []) m[w.a] = w;
        return m;
    }
    readonly property var todo: rec && shown ? Rewind.plan(rec, 0, Rewind.clients) : { move: [], missing: [], extra: [] }

    // every window and desktop seen that day, so the miniatures persist while scrubbing
    property var allWindows: []
    property var desktops: [1]

    function loadDay(key, atEnd) {
        playing = false;
        day = key;
        records = Rewind.read(key);
        const wins = {}, ws = {};
        for (const r of records) {
            ws[r.ws] = true;
            for (const w of r.w) { wins[w.a] = w.c; ws[w.ws] = true; }
        }
        allWindows = Object.keys(wins).map(a => ({ a, c: wins[a] }));
        const ids = Object.keys(ws).map(Number).filter(n => n > 0).sort((a, b) => a - b);
        desktops = ids.length ? ids : [1];
        cursor = isToday && atEnd ? now : (records[records.length - 1]?.t ?? dayStart);
        tape.build();
    }
    function shiftDay(n) {
        const i = Rewind.days.indexOf(day) + n;
        if (i >= 0 && i < Rewind.days.length) loadDay(Rewind.days[i], true);
    }
    function seek(t) {
        const last = isToday ? now : dayStart + dayMs - 1;
        cursor = Math.max(records[0]?.t ?? dayStart, Math.min(last, t));
    }
    // to the previous / next change of arrangement
    function step(n) {
        playing = false;
        let i = index;
        if (n < 0) {
            while (i > 0 && records[i - 1].w === records[i].w) i--;   // start of this one
            if (cursor - (records[i]?.t ?? 0) < 1500 && i > 0) {
                i--;
                while (i > 0 && records[i - 1].w === records[i].w) i--;
            }
        } else {
            const w = records[i]?.w;
            while (i < records.length && records[i]?.w === w) i++;
            if (i >= records.length) { seek(isToday ? now : records[records.length - 1]?.t ?? 0); return; }
        }
        if (records[i]) seek(records[i].t);
    }
    function play() {
        if (!playing && index >= records.length - 1) cursor = records[0]?.t ?? cursor;
        playing = !playing && records.length > 1;
    }
    function restore(ws, reopen) {
        const r = rec;
        Rewind.open = false;
        Rewind.restore(r, ws, reopen);
    }
    function undo() {
        if (!Rewind.beforeRestore) return;
        const r = Rewind.today[Rewind.indexAt(Rewind.today, Rewind.beforeRestore)];
        Rewind.open = false;
        Rewind.restore(r, 0, false);
    }

    Connections { target: Rewind; function onPlayAsked() { win.play(); } }
    onOpenChanged: {
        if (open) {
            const sc = Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0];
            if (sc !== targetScreen) targetScreen = sc;
            now = Date.now();
            Rewind.look();
            const w = Rewind.want;
            Rewind.want = null;
            loadDay(w && /^\d{4}-\d\d-\d\d$/.test(w.day) ? w.day : Rewind.todayKey, true);
            if (w) {
                const p = w.time.split(":");
                seek(dayStart + (+p[0] * 60 + +(p[1] ?? 0)) * 60000);
            }
            shown = true;
            keys.forceActiveFocus();
        } else {
            playing = false;
            hideTimer.restart();
        }
    }
    Timer { id: hideTimer; interval: Ink.medium + 60; onTriggered: if (!win.open) win.shown = false }

    // A whole day in 14 s of awake time; hours the laptop was off are skipped
    FrameAnimation {
        running: win.playing && win.open
        onTriggered: {
            let t = win.cursor + tape.awake / 14 * Math.min(frameTime, 0.1);
            const i = Rewind.indexAt(win.records, t), r = win.records[i], next = win.records[i + 1];
            if (r && next && t > r.e + 1000) t = next.t;
            const end = win.isToday ? win.now : (win.records[win.records.length - 1]?.e ?? 0);
            if (t >= end) { t = end; win.playing = false; }
            win.seek(t);
        }
    }

    // ── wording ───────────────────────────────────────────────────────────
    function clock(t) { return Qt.formatTime(new Date(t), "HH:mm"); }
    function ago(ms) {
        const m = Math.round(ms / 60000);
        if (m < 1) return "just now";
        if (m < 60) return m + " min ago";
        if (m < 1440) return Math.floor(m / 60) + " h " + (m % 60) + " min ago";
        return Math.floor(m / 1440) + " d " + Math.floor(m % 1440 / 60) + " h ago";
    }
    function nameOf(cls) { return DesktopEntries.heuristicLookup(cls)?.name ?? cls; }
    function glyphOf(cls) {
        const e = DesktopEntries.heuristicLookup(cls);
        return e ? AppGlyph.forEntry(e) : AppGlyph.glyph("", cls, "", "");
    }
    readonly property string caption: {
        if (!records.length) return "Nothing recorded yet";
        if (asleep) return "Laptop was off";
        const f = here[rec.f];
        return (f ? nameOf(f.c) + " in front · " : "") + rec.w.length + (rec.w.length === 1 ? " window" : " windows");
    }

    Item {
        id: keys
        focus: true
        Keys.onPressed: ev => {
            const shift = ev.modifiers & Qt.ShiftModifier;
            switch (ev.key) {
            case Qt.Key_Escape: Rewind.open = false; break;
            case Qt.Key_Left: if (shift) { win.playing = false; win.seek(win.cursor - 600000); } else win.step(-1); break;
            case Qt.Key_Right: if (shift) { win.playing = false; win.seek(win.cursor + 600000); } else win.step(1); break;
            case Qt.Key_Up: win.shiftDay(-1); break;
            case Qt.Key_Down: win.shiftDay(1); break;
            case Qt.Key_Home: win.playing = false; win.seek(0); break;
            case Qt.Key_End: win.playing = false; win.seek(Infinity); break;
            case Qt.Key_Space: win.play(); break;
            case Qt.Key_Backspace: win.undo(); break;
            case Qt.Key_Return:
            case Qt.Key_Enter: if (win.rec && !win.live) win.restore(0, !!shift); break;
            default: return;
            }
            ev.accepted = true;
        }
    }

    component Key: Rectangle {
        id: k
        property string label
        property string hint
        property bool strong: false
        property bool on: true
        signal act()
        width: kr.width + 28; height: 38; radius: Ink.pillRadius
        opacity: on ? 1 : 0.35
        color: strong ? (ka.containsMouse ? Ink.accentHi : Ink.text) : ka.containsMouse ? Ink.glassHover : "transparent"
        border.width: strong ? 0 : 1
        border.color: Ink.stroke
        Row {
            id: kr
            anchors.centerIn: parent
            spacing: 10
            LText { text: k.label; color: k.strong ? Ink.textInverse : Ink.text; anchors.verticalCenter: parent.verticalCenter }
            LLabel { text: k.hint; color: k.strong ? Ink.textInverse : Ink.textDim; anchors.verticalCenter: parent.verticalCenter }
        }
        MouseArea { id: ka; anchors.fill: parent; hoverEnabled: true; enabled: k.on; cursorShape: Qt.PointingHandCursor; onClicked: k.act() }
    }

    Item {
        id: root
        anchors.fill: parent
        opacity: win.open ? 1 : 0
        visible: win.shown
        Behavior on opacity { NumberAnimation { duration: Ink.medium } }

        readonly property real side: Math.max(40, width * 0.06)

        Rectangle {
            anchors.fill: parent
            color: Ink.dark ? "#050505" : "#f2f2f1"
            MouseArea {
                anchors.fill: parent
                onClicked: Rewind.open = false
                onWheel: ev => win.step(ev.angleDelta.y > 0 ? -1 : 1)
            }
        }
        DotGrid { anchors.fill: parent; step: 14 }

        // ── the moment ────────────────────────────────────────────────────
        DotText {
            id: bigTime
            x: root.side; y: 44
            text: win.clock(win.cursor)
            font.pixelSize: 104
            opacity: win.asleep ? 0.4 : 1
        }
        Column {
            anchors { left: bigTime.right; leftMargin: 28; verticalCenter: bigTime.verticalCenter }
            spacing: 6
            LLabel { text: win.live ? "Now" : win.ago(win.now - win.cursor) }
            LText { text: win.caption; font.pixelSize: Ink.large }
        }

        // days
        Row {
            anchors { right: parent.right; rightMargin: root.side; verticalCenter: bigTime.verticalCenter }
            spacing: 6
            Repeater {
                model: Rewind.days.slice(-Rewind.keepDays)
                Rectangle {
                    id: chip
                    required property string modelData
                    readonly property bool sel: modelData === win.day
                    readonly property date when: new Date(modelData + "T12:00:00")
                    width: 58; height: 62; radius: Ink.pillRadius
                    color: sel ? Ink.chipOn : dm.containsMouse ? Ink.glassHover : "transparent"
                    border.width: sel ? 0 : 1
                    border.color: Ink.stroke
                    Column {
                        anchors.centerIn: parent
                        LLabel { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatDate(chip.when, "ddd"); color: chip.sel ? Ink.chipOnText : Ink.textDim }
                        DotText { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatDate(chip.when, "dd"); color: chip.sel ? Ink.chipOnText : Ink.text }
                    }
                    MouseArea { id: dm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.loadDay(chip.modelData, true) }
                }
            }
        }

        // ── the desktops as they were ─────────────────────────────────────
        Item {
            id: stage
            anchors { left: parent.left; right: parent.right; leftMargin: root.side; rightMargin: root.side }
            y: 190
            height: tapeBox.y - y - 34

            readonly property int n: win.desktops.length
            readonly property real aspect: root.width / Math.max(1, root.height)
            readonly property real gap: 26
            readonly property real head: 30        // label above each desktop
            readonly property real shelf: 58       // minimised windows below
            // the number of columns that gives the biggest miniatures
            readonly property int cols: {
                let best = 1, size = 0;
                for (let c = 1; c <= n; c++) {
                    const s = widthFor(c);
                    if (s > size) { size = s; best = c; }
                }
                return best;
            }
            readonly property int rows: Math.ceil(n / cols)
            readonly property real cw: widthFor(cols)
            readonly property real ch: cw / aspect
            function widthFor(c) {
                const r = Math.ceil(n / c);
                return Math.min((width - gap * (c - 1)) / c, ((height - gap * (r - 1)) / r - head - shelf) * aspect);
            }
            function slot(ws) {
                const i = Math.max(0, win.desktops.indexOf(ws)), r = Math.floor(i / cols);
                const inRow = Math.min(cols, n - r * cols);
                const left = (width - inRow * cw - (inRow - 1) * gap) / 2;
                const tall = rows * (head + ch + shelf) + (rows - 1) * gap;
                return Qt.point(left + (i % cols) * (cw + gap), (height - tall) / 2 + r * (head + ch + shelf + gap) + head);
            }

            Repeater {
                model: win.desktops
                Item {
                    id: desk
                    required property int modelData
                    readonly property point at: stage.slot(modelData)
                    readonly property bool front: win.rec?.ws === modelData && !win.asleep
                    x: at.x; y: at.y; width: stage.cw; height: stage.ch

                    Rectangle {
                        anchors.fill: parent
                        radius: Ink.cardRadius
                        color: Ink.panel
                        border.width: desk.front ? 2 : 1
                        border.color: desk.front ? Ink.text : Ink.stroke
                        DotGrid { anchors.fill: parent; radius: Ink.cardRadius }
                    }
                    LLabel {
                        y: -24
                        text: desk.modelData + "  " + (Hyprland.workspaces.values.find(w => w.id === desk.modelData)?.name.replace(/^\d+$/, "") ?? "")
                        color: desk.front ? Ink.text : Ink.textDim
                    }
                    LLabel {
                        anchors.right: parent.right
                        y: -24
                        visible: !win.live && !win.asleep
                        text: "Restore only this"
                        color: only.containsMouse ? Ink.text : Ink.textFaint
                        MouseArea { id: only; anchors.fill: parent; anchors.margins: -8; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.restore(desk.modelData, false) }
                    }
                }
            }

            Repeater {
                model: win.allWindows
                Rectangle {
                    id: mini
                    required property var modelData
                    readonly property var st: win.here[modelData.a] ?? null
                    property var last: null          // keeps its place while fading out
                    onStChanged: if (st) last = st
                    Component.onCompleted: if (st) last = st
                    readonly property bool small: last?.m === 1
                    readonly property point at: stage.slot(last?.ws ?? 1)
                    readonly property var mon: Hyprland.monitors.values.find(m => m.id === last?.s) ?? Hyprland.monitors.values[0]
                    readonly property real k: stage.cw / Math.max(1, root.width)
                    readonly property int shelfPos: small && win.rec ? win.rec.w.filter(w => w.m && w.ws === last.ws).findIndex(w => w.a === modelData.a) : 0
                    readonly property bool front: !!st && win.rec?.f === modelData.a && !win.asleep

                    x: small ? at.x + Math.max(0, shelfPos) * 48 : at.x + ((last?.g[0] ?? 0) - (mon?.x ?? 0)) * k
                    y: small ? at.y + stage.ch + 12 : at.y + ((last?.g[1] ?? 0) - (mon?.y ?? 0)) * k
                    width: small ? 40 : Math.max(16, (last?.g[2] ?? 0) * k)
                    height: small ? 40 : Math.max(16, (last?.g[3] ?? 0) * k)
                    z: front ? 3 : last?.f ? 2 : 1
                    radius: 5
                    color: front ? Ink.text : Ink.glassStrong
                    border.width: 1
                    border.color: front ? Ink.text : Ink.strokeStrong
                    opacity: !st ? 0 : win.asleep ? 0.25 : small ? 0.6 : 1
                    visible: opacity > 0.01
                    scale: st ? 1 : 0.85

                    component Glide: NumberAnimation { duration: win.playing ? 180 : Ink.slow; easing.type: Easing.BezierSpline; easing.bezierCurve: Ink.glide }
                    Behavior on x { enabled: mini.visible; Glide {} }
                    Behavior on y { enabled: mini.visible; Glide {} }
                    Behavior on width { enabled: mini.visible; Glide {} }
                    Behavior on height { enabled: mini.visible; Glide {} }
                    Behavior on opacity { NumberAnimation { duration: Ink.fast } }
                    Behavior on scale { Glide {} }

                    LIcon {
                        anchors.centerIn: parent
                        name: win.glyphOf(mini.modelData.c)
                        size: mini.small ? 20 : Math.max(16, Math.min(64, Math.min(mini.width, mini.height) * 0.4))
                        color: mini.front ? Ink.textInverse : Ink.text
                    }
                }
            }
        }

        // ── the day in dots ───────────────────────────────────────────────
        // One column per 10 minutes. Height: windows open. Brightness: how much changed.
        Item {
            id: tapeBox
            anchors { left: parent.left; right: parent.right; leftMargin: root.side; rightMargin: root.side; bottom: parent.bottom; bottomMargin: 112 }
            height: 142

            Canvas {
                id: tape
                width: parent.width; height: 92
                readonly property int bins: 144
                readonly property int dots: 8
                property var open: []
                property var busy: []
                property var hourApp: []
                property double awake: 1

                function build() {
                    const o = new Array(bins).fill(0), b = new Array(bins).fill(0), h = [];
                    for (let i = 0; i < 24; i++) h.push({});
                    const size = win.dayMs / bins, rs = win.records;
                    let on = 0;
                    for (let i = 0; i < rs.length; i++) {
                        const r = rs[i], end = i === rs.length - 1 && win.isToday ? win.now : r.e;
                        on += Math.max(0, end - r.t);
                        const from = Math.max(0, Math.floor((r.t - win.dayStart) / size));
                        const to = Math.min(bins - 1, Math.floor((end - win.dayStart) / size));
                        for (let k = from; k <= to; k++) o[k] = Math.max(o[k], r.w.length, 1);
                        if (from < bins) b[from]++;
                        const cls = r.w.find(w => w.a === r.f)?.c;
                        for (let t = r.t; cls && t < end;) {
                            const hr = Math.min(23, Math.floor((t - win.dayStart) / 3600000));
                            const stop = Math.min(end, win.dayStart + (hr + 1) * 3600000);
                            h[hr][cls] = (h[hr][cls] ?? 0) + stop - t;
                            if (stop <= t) break;
                            t = stop;
                        }
                    }
                    open = o; busy = b; awake = Math.max(1, on);
                    hourApp = h.map(m => Object.keys(m).sort((x, y) => m[y] - m[x])[0] ?? "");
                    requestPaint();
                }
                Connections { target: Ink; function onDarkChanged() { tape.requestPaint(); } }
                onWidthChanged: requestPaint()
                onPaint: {
                    const ctx = getContext("2d");
                    ctx.reset();
                    const cw = width / bins, rh = height / dots, r = Math.min(cw, rh) * 0.34;
                    for (let i = 0; i < bins; i++) {
                        const n = Math.min(dots, open[i] ?? 0);
                        for (let j = 0; j < dots; j++) {
                            const lit = j < n;
                            if (!lit && j > 0) continue;
                            ctx.globalAlpha = lit ? Math.min(1, 0.38 + (busy[i] ?? 0) * 0.09) : 0.16;
                            ctx.fillStyle = Ink.text;
                            ctx.beginPath();
                            ctx.arc((i + 0.5) * cw, height - (j + 0.5) * rh, r, 0, Math.PI * 2);
                            ctx.fill();
                        }
                    }
                }
            }

            // playhead
            Rectangle {
                x: (win.cursor - win.dayStart) / win.dayMs * parent.width - 1
                y: -14; width: 2; height: tape.height + 20
                color: Ink.text
                Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: -4; width: 10; height: 10; radius: 5; color: Ink.text }
            }

            // hours, with the app that was in front the longest
            Repeater {
                model: 24
                Item {
                    id: hour
                    required property int index
                    x: index * tapeBox.width / 24; y: tape.height + 10
                    width: tapeBox.width / 24; height: 40
                    LLabel { text: Rewind.pad(hour.index); color: Ink.textFaint }
                    LIcon {
                        y: 18
                        visible: !!tape.hourApp[hour.index]
                        name: visible ? win.glyphOf(tape.hourApp[hour.index]) : ""
                        size: 18
                        color: Ink.textDim
                    }
                }
            }

            MouseArea {
                anchors { fill: parent; topMargin: -16 }
                cursorShape: Qt.SizeHorCursor
                function go(m) { win.playing = false; win.seek(win.dayStart + m.x / width * win.dayMs); }
                onPressed: m => go(m)
                onPositionChanged: m => go(m)
                onWheel: ev => win.step(ev.angleDelta.y > 0 ? -1 : 1)
            }
        }

        // ── actions ───────────────────────────────────────────────────────
        Row {
            anchors { left: parent.left; leftMargin: root.side; bottom: parent.bottom; bottomMargin: 40 }
            spacing: 8
            Key { label: win.playing ? "Pause" : "Replay the day"; hint: "Space"; on: win.records.length > 1; onAct: win.play() }
            Key { label: "Undo last restore"; hint: "Backspace"; visible: Rewind.beforeRestore > 0; onAct: win.undo() }
        }
        LLabel {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 53 }
            text: "← → change   ↑ ↓ day   Esc close"
            color: Ink.textFaint
        }
        Row {
            anchors { right: parent.right; rightMargin: root.side; bottom: parent.bottom; bottomMargin: 40 }
            spacing: 8
            Key {
                visible: win.todo.missing.length > 0 && !win.asleep
                label: "Restore and reopen " + win.todo.missing.length; hint: "Shift Enter"
                onAct: win.restore(0, true)
            }
            Key { strong: true; label: "Restore"; hint: "Enter"; on: !!win.rec && !win.live; onAct: win.restore(0, false) }
        }
    }
}

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.services
import qs.theme

// Singularity (SUPER+H): the desktop is redrawn here (wallpaper and live windows), then seen
// through a black hole that follows the mouse. Windows: shaders/fall.*; light: shaders/hole.frag.
// Holding the button makes it heavier and it swallows what is near (= minimise); the right
// button gives everything back.
PanelWindow {
    id: win

    // one panel per monitor (shell.qml). Never move one to another monitor: Quickshell then makes a
    // new window and hands the items over one by one, and the effect sources crash Qt meanwhile
    required property string modelData       // a key of Monitors
    readonly property bool gone: Monitors.gone.includes(modelData)
    readonly property bool open: Singularity.open && Singularity.screen === monName && !gone
    property bool shown: false
    // copied when made and when opened, never bound: see Monitors
    property string monName: ""
    property real sw: 1920
    property real sh: 1200
    function measure() { const m = Monitors.table[modelData]; if (m?.screen) { monName = m.name; sw = m.screen.width; sh = m.screen.height; } }
    // effects hold on to the window their sources are in, and crash Qt when that window is taken
    // away; so they are only connected while the panel is in use
    readonly property bool wired: (shown || starting) && !gone
    onGoneChanged: if (gone) { if (Singularity.screen === monName) Singularity.open = false; shown = false; }

    screen: Monitors.table[modelData].screen
    visible: (open || wired) && !gone      // unmapped otherwise: every full-screen layer costs Hyprland GPU time on every change
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    mask: Region { item: win.shown ? root : null }
    WlrLayershell.namespace: "quickshell:nex-singularity"
    WlrLayershell.layer: WlrLayer.Overlay
    // takes the keyboard when it opens, then lets go of the exclusive hold: windows on the other
    // monitor can be focused meanwhile, a click on this panel brings the keys back
    WlrLayershell.keyboardFocus: !open ? WlrKeyboardFocus.None : keysHold.running ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand
    Timer { id: keysHold; interval: 600; running: win.open }

    readonly property int barH: 36
    // apps without a title bar (as in hypr/nex/snap.lua)
    readonly property var noBar: /^(chromium|brave-browser|firefox|zen|org\.gnome\..*|code|codium|vscodium|discord|vesktop|equibop|legcord|spotify|obsidian|dev\.zed\.Zed|windsurf|kiro|thorium-browser|microsoft-edge|vivaldi-stable|opera)$/

    property int ws: 1
    property real monX: 0
    property real monY: 0
    property bool starting: false
    property int eaten: 0

    // ── the hole ────────────────────────────────────────────────────────
    property real aimX: 0
    property real aimY: 0
    property real holeX: 0
    property real holeY: 0
    property real rs: 0
    property real clock: 0
    property real heat: 0
    property bool held: false
    property real heldFor: 0
    property int frames: 0
    property real framesFor: 0

    FrameAnimation {
        running: win.shown
        onTriggered: {
            const dt = Math.min(0.05, frameTime);
            win.frames++;
            win.framesFor += frameTime;
            win.clock += dt;
            const grab = win.held && win.open;
            win.heldFor = grab ? win.heldFor + dt : 0;
            win.heat += ((grab ? 1 : 0) - win.heat) * Math.min(1, dt * 3);
            win.holeX += (win.aimX - win.holeX) * Math.min(1, dt * 7);
            win.holeY += (win.aimY - win.holeY) * Math.min(1, dt * 7);
            const goal = win.open && !intro.running ? 44 + 30 * win.heat : 0;
            win.rs += (goal - win.rs) * Math.min(1, dt * (win.open ? 2.6 : 7));
            let busy = false;
            for (let i = 0; i < panes.count; i++) if (panes.itemAt(i)?.step(dt, grab)) busy = true;
            if (!win.open && win.rs < 0.6 && !busy && !outro.running) outro.start();
        }
    }

    function each(fn) { for (let i = 0; i < panes.count; i++) { const p = panes.itemAt(i); if (p) fn(p); } }
    function refresh() { Hyprland.refreshToplevels(); settle.restart(); }
    Timer {
        id: settle
        interval: 90
        onTriggered: {
            win.each(p => p.place());
            if (!win.starting) return;
            win.starting = false;
            win.shown = true;
            intro.restart();
        }
    }
    function send(address, target) {
        if (!/^0x[0-9a-f]+$/.test(address)) return;
        Hyprland.dispatch(`hl.dsp.window.move({ window = "address:${address}", workspace = ${target}, follow = false })`);
        refresh();
    }
    // give back what was swallowed; if nothing was, whatever is minimised
    function spit() {
        if (!open) return;
        held = false;
        let some = false;
        each(p => { if (p.phase === "gone") { p.comeBack(); some = true; } });
        if (!some) each(p => { if (p.phase === "free" && p.tucked) p.comeBack(); });
        eaten = 0;
    }

    onOpenChanged: {
        if (open) {
            outro.stop();
            measure();
            Singularity.view = win;
            ws = Hyprland.focusedWorkspace?.id ?? 1;
            monX = Hyprland.focusedMonitor?.x ?? 0;
            monY = Hyprland.focusedMonitor?.y ?? 0;
            aimX = holeX = sw / 2;
            aimY = holeY = sh * 0.42;
            rs = 0; heat = 0; held = false; eaten = 0; frames = 0; framesFor = 0;
            each(p => p.reset());
            starting = true;
            keys.forceActiveFocus();
            refresh();
        } else { held = false; if (!shown) starting = false; }
    }
    NumberAnimation { id: intro; target: root; property: "opacity"; from: 0; to: 1; duration: Ink.medium }
    SequentialAnimation {
        id: outro
        NumberAnimation { target: root; property: "opacity"; to: 0; duration: Ink.medium }
        ScriptAction { script: { win.shown = false; } }
    }


    // for `qs ipc call singularity status`; no titles in it
    function report() {
        const l = [];
        each(p => { if (p.here) l.push({ c: p.o?.class, phase: p.phase, fall: Number(p.fall.toFixed(2)), at: [p.x, p.y, p.width, p.height].map(Math.round) }); });
        return JSON.stringify({ mon: monName, blank: Singularity.blank, shown: shown, opacity: root.opacity, rs: Math.round(rs), fps: Math.round(frames / Math.max(0.001, framesFor)), eaten: eaten, wins: l });
    }
    Component.onCompleted: { measure(); if (!Singularity.view) Singularity.view = win; }
    Component.onDestruction: { if (Singularity.view === win) Singularity.view = null; if (open) Singularity.open = false; }

    Item {
        id: keys
        focus: true
        Keys.onPressed: ev => {
            if (ev.key === Qt.Key_Escape) Singularity.open = false;
            else if (ev.key === Qt.Key_Space) win.spit();
            else return;
            ev.accepted = true;
        }
    }

    Item {
        id: root
        anchors.fill: parent
        visible: win.shown

        Item {
            id: scene
            anchors.fill: parent
            Rectangle { anchors.fill: parent; color: "#000000" }
            Image {
                anchors.fill: parent
                source: win.shown || win.starting ? Wallpaper.url(Wallpaper.still) : ""
                fillMode: Image.PreserveAspectCrop
                sourceSize: Qt.size(win.sw, win.sh)
                asynchronous: true
            }

            Repeater {
                id: panes
                model: Hyprland.toplevels
                Item {
                    id: pane
                    required property var modelData
                    readonly property var o: modelData.lastIpcObject
                    readonly property string address: Dock.addressOf(modelData)
                    readonly property bool tucked: o?.workspace?.name === "special:minimized"
                    property bool here: false
                    property string phase: "free"      // free, fall, gone, out
                    property real fall: 0
                    property bool settled: false       // has a place, so later changes glide
                    readonly property int bar: win.noBar.test(o?.class ?? "") || o?.class === "Code" ? 0 : win.barH

                    function reset() { phase = "free"; fall = 0; here = false; settled = false; }
                    function place() {
                        if (!o?.at) return;
                        const mine = o.workspace?.id === win.ws && o.mapped !== false;
                        if (phase === "free") here = mine;
                        if (!mine) return;
                        x = o.at[0] - win.monX; y = o.at[1] - win.monY - bar;
                        width = o.size[0]; height = o.size[1] + bar;
                        if (phase === "out") here = true;
                        if (!settled) Qt.callLater(() => pane.settled = true);
                    }
                    function comeBack() {
                        phase = "out"; fall = 1; settled = false;
                        win.send(address, String(win.ws));
                    }
                    // true while it is still moving
                    function step(dt, grab) {
                        if (!here) return false;
                        if (phase === "free") {
                            const dx = Math.max(x - win.holeX, 0, win.holeX - x - width), dy = Math.max(y - win.holeY, 0, win.holeY - y - height);
                            if (grab && win.heldFor > 0.25 && Math.hypot(dx, dy) < (win.heldFor - 0.25) * 380) phase = "fall";
                            return false;
                        }
                        if (phase === "fall") {
                            // let go early and it springs back; past the middle nothing returns
                            fall += dt * (grab || (fall > 0.45 && win.open) ? 0.38 + fall * 0.8 : -1.6);
                            if (fall <= 0) { fall = 0; phase = "free"; return false; }
                            if (fall >= 1) { fall = 1; phase = "gone"; win.eaten++; win.send(address, '"special:minimized"'); return false; }
                            return true;
                        }
                        if (phase === "out") {
                            fall = Math.max(0, fall - dt * 0.95);
                            if (fall === 0) phase = "free";
                            return true;
                        }
                        return false;
                    }

                    visible: here && phase !== "gone" && width > 0
                    z: !o ? 0 : (o.floating ? 1000 : 0) + 500 - (o.focusHistoryID ?? 0)
                    Behavior on x { enabled: pane.settled; NumberAnimation { duration: Ink.slow; easing.type: Easing.OutCubic } }
                    Behavior on y { enabled: pane.settled; NumberAnimation { duration: Ink.slow; easing.type: Easing.OutCubic } }
                    Behavior on width { enabled: pane.settled; NumberAnimation { duration: Ink.slow; easing.type: Easing.OutCubic } }
                    Behavior on height { enabled: pane.settled; NumberAnimation { duration: Ink.slow; easing.type: Easing.OutCubic } }

                    Item {
                        id: skin
                        anchors.fill: parent
                        Rectangle { anchors.fill: parent; color: Ink.dark ? "#161616" : "#fafafa" }
                        LText { visible: pane.bar > 0; width: parent.width - 220; x: 110; height: pane.bar; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 12; text: Singularity.blank ? pane.o?.class ?? "" : pane.modelData.title ?? "" }
                        ScreencopyView {
                            y: pane.bar; width: parent.width; height: parent.height - pane.bar
                            captureSource: (win.shown || win.starting) && pane.here && !Singularity.blank ? pane.modelData.wayland : null
                            live: true
                        }
                        // the test mode needs something whose bending can be seen
                        DotGrid { visible: Singularity.blank; onVisibleChanged: requestPaint(); anchors.fill: parent; step: 24; dot: 5; ink: Ink.textDim }
                    }
                    ShaderEffectSource { id: tex; sourceItem: win.wired ? skin : null; hideSource: true; live: pane.visible && win.shown; smooth: true; visible: false }
                    ShaderEffect {
                        anchors.fill: parent
                        property var source: win.wired ? tex : null
                        property size size: Qt.size(width, height)
                        property point hole: Qt.point(win.holeX - pane.x, win.holeY - pane.y)
                        property real rs: win.rs
                        property real fall: pane.fall
                        readonly property real ex: Math.max(-hole.x, 0, hole.x - width)
                        readonly property real ey: Math.max(-hole.y, 0, hole.y - height)
                        property real rmin: Math.hypot(ex, ey)
                        property real rmax: Math.hypot(Math.max(Math.abs(hole.x), Math.abs(width - hole.x)), Math.max(Math.abs(hole.y), Math.abs(height - hole.y)))
                        mesh: GridMesh { resolution: Qt.size(56, 40) }
                        vertexShader: Quickshell.shellDir + "/shaders/fall.vert.qsb"
                        fragmentShader: Quickshell.shellDir + "/shaders/fall.frag.qsb"
                    }
                }
            }
        }
        ShaderEffectSource { id: sceneTex; sourceItem: win.wired ? scene : null; hideSource: true; live: win.shown; smooth: true; visible: false }
        ShaderEffect {
            anchors.fill: parent
            property var source: win.wired ? sceneTex : null
            property size size: Qt.size(width, height)
            property point hole: Qt.point(win.holeX, win.holeY)
            property real rs: win.rs
            property real time: win.clock
            property real heat: win.heat
            fragmentShader: Quickshell.shellDir + "/shaders/hole.frag.qsb"
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.BlankCursor
            onPositionChanged: ev => { win.aimX = ev.x; win.aimY = ev.y; }
            onPressed: ev => { if (ev.button === Qt.RightButton) win.spit(); else win.held = true; }
            onReleased: ev => { if (ev.button === Qt.LeftButton) win.held = false; }
            onCanceled: win.held = false
        }

        Row {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 30 }
            spacing: 18
            opacity: Math.min(1, win.rs / 40)
            DotText { visible: win.eaten > 0; text: win.eaten; font.pixelSize: 34 }
            LLabel {
                anchors.verticalCenter: parent.verticalCenter
                color: "#c8c8c8"
                text: (win.eaten > 0 ? "swallowed (minimised)      " : "") + "Hold to swallow   Right click or Space gives back   Esc close"
            }
        }
    }
}

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.services
import qs.theme

// Melt (SUPER+K): the desktop is redrawn here (wallpaper and live windows) and flows. A real
// fluid (incompressible Navier-Stokes on a grid of 4 px cells) runs in shaders/melt/*: carry,
// forces, divergence, `solves` pressure iterations, projection, then the memory map that says
// which spot of the desktop each point shows. With no flow the picture is the desktop itself.
PanelWindow {
    id: win

    // one panel per monitor (shell.qml). Never move one to another monitor: Quickshell then makes a
    // new window and hands the items over one by one, and the effect sources crash Qt meanwhile
    required property string modelData       // a key of Monitors
    readonly property bool gone: Monitors.gone.includes(modelData)
    readonly property bool open: Melt.open && Melt.screen === monName && !gone
    property bool shown: false
    // copied when made and when opened, never bound: see Monitors
    property string monName: ""
    property real sw: 1920
    property real sh: 1200
    function measure() { const m = Monitors.table[modelData]; if (m?.screen) { monName = m.name; sw = m.screen.width; sh = m.screen.height; } }
    // effects hold on to the window their sources are in, and crash Qt when that window is taken
    // away; so they are only connected while the panel is in use
    readonly property bool wired: (shown || starting) && !gone
    onGoneChanged: if (gone) { if (Melt.screen === monName) Melt.open = false; shown = false; }

    screen: Monitors.table[modelData].screen
    visible: (open || wired) && !gone      // unmapped otherwise: every full-screen layer costs Hyprland GPU time on every change
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    mask: Region { item: win.shown ? root : null }
    WlrLayershell.namespace: "quickshell:nex-melt"
    WlrLayershell.layer: WlrLayer.Overlay
    // takes the keyboard when it opens, then lets go of the exclusive hold: windows on the other
    // monitor can be focused meanwhile, a click on this panel brings the keys back
    WlrLayershell.keyboardFocus: !open ? WlrKeyboardFocus.None : keysHold.running ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand
    Timer { id: keysHold; interval: 600; running: win.open }

    readonly property int solves: 40
    readonly property size grid: Qt.size(Math.round(sw / 4), Math.round(sh / 4))
    readonly property size fine: Qt.size(Math.round(sw / 2), Math.round(sh / 2))
    readonly property point cell: Qt.point(1 / grid.width, 1 / grid.height)
    readonly property size full: Qt.size(sw, sh)
    readonly property string dir: Quickshell.shellDir + "/shaders/melt/"
    readonly property var noBar: /^(chromium|brave-browser|firefox|zen|org\.gnome\..*|code|Code|codium|vscodium|discord|vesktop|equibop|legcord|spotify|obsidian|dev\.zed\.Zed|windsurf|kiro|thorium-browser|microsoft-edge|vivaldi-stable|opera)$/

    property int ws: 1
    property real monX: 0
    property real monY: 0
    property bool starting: false

    // ── what drives the fluid ───────────────────────────────────────────
    property real aimX: 0
    property real aimY: 0
    property real lastX: 0
    property real lastY: 0
    property bool fresh: true          // the next mouse position is a jump, not a stroke
    property point mouse: Qt.point(0, 0)
    property point push: Qt.point(0, 0)
    property bool held: false
    property bool dripping: false
    property real burst: 0
    property real blast: 0
    property real melting: 0
    property real heal: 0
    property real gloss: 0
    property real dt: 0
    property real tick: 0
    property int warm: 0               // frames since opening; the first ones clear the grids
    property real demoFor: 0
    property int frames: 0
    property real framesFor: 0
    property bool mending: false
    property real mendFor: 0

    function blow() { if (open) { mending = false; blast = 26; } }
    function mend() { dripping = false; melting = 0; blast = 0; mending = true; mendFor = 0; }
    function demo() { demoFor = 2.4; mending = false; }

    FrameAnimation {
        running: win.shown
        onTriggered: {
            const dt = Math.min(1 / 30, Math.max(0.001, frameTime));
            win.frames++; win.framesFor += frameTime; win.warm++;
            win.tick += dt;
            if (win.demoFor > 0) {
                win.demoFor -= dt;
                const a = win.demoFor * 2.6;
                win.aimX = win.sw * (0.5 + 0.30 * Math.cos(a)); win.aimY = win.sh * (0.48 + 0.26 * Math.sin(a * 1.7));
            }
            if (win.fresh) { win.lastX = win.aimX; win.lastY = win.aimY; win.fresh = false; }
            const vx = (win.aimX - win.lastX) / dt, vy = (win.aimY - win.lastY) / dt;
            win.lastX = win.aimX; win.lastY = win.aimY;
            const k = win.open && !win.mending ? (win.held || win.demoFor > 0 ? 1 : 0.35) : 0;
            const keepPush = Math.exp(-dt * 26);
            win.push = Qt.point(win.push.x * keepPush + vx * k * (1 - keepPush), win.push.y * keepPush + vy * k * (1 - keepPush));
            win.mouse = Qt.point(win.aimX, win.aimY);
            win.melting += ((win.dripping && win.open ? 1 : 0) - win.melting) * Math.min(1, dt * 2);
            if (win.mending) { win.mendFor += dt; if (win.open && win.mendFor > 1.8) { win.mending = false; win.warm = 0; } }      // what is left is far below a pixel: wipe it
            win.heal = win.mending || !win.open ? Math.min(9, win.heal + dt * 9) : 0;
            win.gloss += ((win.open ? 1 : 0) - win.gloss) * Math.min(1, dt * 5);
            win.dt = dt;
            win.burst = win.blast; win.blast = 0;       // for exactly one frame
            if (!win.open && win.mendFor > 1.35 && !outro.running) { win.warm = 0; outro.start(); }
        }
    }

    function refresh() { Hyprland.refreshToplevels(); settle.restart(); }
    Timer { id: settle; interval: 90; onTriggered: if (win.starting) { win.starting = false; win.shown = true; intro.restart(); } }
    onOpenChanged: {
        if (open) {
            outro.stop();
            measure();
            Melt.view = win;
            ws = Hyprland.focusedWorkspace?.id ?? 1;
            monX = Hyprland.focusedMonitor?.x ?? 0;
            monY = Hyprland.focusedMonitor?.y ?? 0;
            fresh = true; held = false; dripping = false; mending = false; melting = 0; burst = 0; heal = 0; gloss = 0;
            push = Qt.point(0, 0); warm = 0; frames = 0; framesFor = 0; demoFor = 0;
            starting = true;
            keys.forceActiveFocus();
            refresh();
        } else { held = false; demoFor = 0; if (shown) mend(); else starting = false; }
    }
    NumberAnimation { id: intro; target: root; property: "opacity"; from: 0; to: 1; duration: Ink.medium }
    SequentialAnimation {
        id: outro
        NumberAnimation { target: root; property: "opacity"; to: 0; duration: Ink.medium }
        ScriptAction { script: { win.shown = false; } }
    }

    function report() { return JSON.stringify({ mon: monName, blank: Melt.blank, shown: shown, opacity: root.opacity, fps: Math.round(frames / Math.max(0.001, framesFor)), passes: solves + 5, linked: jacobi.linked, heal: heal, drip: melting }); }
    Component.onCompleted: { measure(); if (!Melt.view) Melt.view = win; }
    Component.onDestruction: { if (Melt.view === win) Melt.view = null; if (open) Melt.open = false; }

    Item {
        id: keys
        focus: true
        Keys.onPressed: ev => {
            if (ev.key === Qt.Key_Escape) Melt.open = false;
            else if (ev.key === Qt.Key_Space) win.mend();
            else if (ev.key === Qt.Key_M) { win.mending = false; win.dripping = !win.dripping; }
            else return;
            ev.accepted = true;
        }
    }

    // one step of the simulation: a shader drawn into a float texture
    component Grid: ShaderEffect { width: win.grid.width; height: win.grid.height; blending: false; property point cell: win.cell; property real tick: win.tick }
    component Tex: ShaderEffectSource { hideSource: true; live: win.shown; smooth: true; visible: false; format: ShaderEffectSource.RGBA16F; textureSize: win.grid }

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
                model: Hyprland.toplevels
                Item {
                    id: pane
                    required property var modelData
                    readonly property var o: modelData.lastIpcObject
                    readonly property int bar: win.noBar.test(o?.class ?? "") ? 0 : 36
                    readonly property bool here: (win.shown || win.starting) && o?.at !== undefined && o.workspace?.id === win.ws && o.mapped !== false
                    visible: here
                    x: here ? o.at[0] - win.monX : 0; y: here ? o.at[1] - win.monY - bar : 0
                    width: here ? o.size[0] : 0; height: here ? o.size[1] + bar : 0
                    z: !o ? 0 : (o.floating ? 1000 : 0) + 500 - (o.focusHistoryID ?? 0)
                    Rectangle { anchors { fill: parent; margins: -1 } radius: 18; color: Ink.dark ? "#161616" : "#fafafa"; border.width: 2; border.color: "#5a5a5a" }
                    LText { visible: pane.bar > 0; width: parent.width - 220; x: 110; height: pane.bar; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 12; text: Melt.blank ? pane.o?.class ?? "" : pane.modelData.title ?? "" }
                    ScreencopyView {
                        y: pane.bar; width: parent.width; height: parent.height - pane.bar
                        captureSource: pane.here && !Melt.blank ? pane.modelData.wayland : null
                        live: true
                    }
                    // the test mode: made-up lines of text instead of the contents
                    Column {
                        visible: Melt.blank
                        x: 26; y: pane.bar + 22; spacing: 13
                        Repeater { model: Melt.blank ? Math.max(0, Math.floor((pane.height - 90) / 24)) : 0; Rectangle { required property int index; width: Math.max(20, (pane.width - 60) * (0.25 + 0.7 * Math.abs(Math.sin(index * 2.3)))); height: 11; color: index % 5 === 0 ? "#ffffff" : "#a8a8a8" } }
                    }
                }
            }
        }
        ShaderEffectSource { id: sceneTex; sourceItem: win.wired ? scene : null; hideSource: true; live: win.shown; smooth: true; visible: false }

        Grid {
            id: advect
            property var state: win.wired ? stateTex : null
            property var shift: win.wired ? shiftTex : null
            property var scene: win.wired ? sceneTex : null
            property size size: win.full
            property real dt: win.dt
            property real keep: win.warm < 30 ? 0 : 1      // ticks, not drawn frames: a busy GPU may skip many
            property real drag: win.mending || !win.open ? 7 : 0.35
            property point mouse: win.mouse
            property point push: win.push
            property real reach: win.held || win.demoFor > 0 ? 120 : 70
            property real burst: win.burst
            property real melt: win.melting
            property real swirl: 5
            fragmentShader: win.dir + "advect.frag.qsb"
        }
        Tex { id: flowTex; sourceItem: win.wired ? advect : null }
        Grid { id: divergence; property var flow: win.wired ? flowTex : null; fragmentShader: win.dir + "divergence.frag.qsb" }
        Tex { id: divTex; sourceItem: win.wired ? divergence : null }
        Repeater {
            id: jacobi
            model: win.solves
            // chained by hand: a binding on itemAt() is worked out before the neighbour exists
            property var last: null
            property int linked: 0
            onItemAdded: (i, item) => link()
            function link() {
                if (count < win.solves) return;
                let n = 0;
                for (let i = 0; i < win.solves; i++) {
                    const it = itemAt(i);
                    if (!it) return;
                    it.feed = i === 0 ? divTex : itemAt(i - 1).tex;
                    if (it.feed) n++;
                }
                linked = n;
                last = itemAt(win.solves - 1).tex;
            }
            Component.onCompleted: link()
            Item {
                id: turn
                required property int index
                property alias tex: out
                property var feed: null
                width: win.grid.width; height: win.grid.height
                Grid { id: step; property var guess: win.wired ? turn.feed : null; fragmentShader: win.dir + "jacobi.frag.qsb" }
                Tex { id: out; sourceItem: win.wired ? step : null }
            }
        }
        Grid {
            id: project
            property var flow: win.wired ? flowTex : null
            property var press: win.wired ? jacobi.last : null
            fragmentShader: win.dir + "project.frag.qsb"
        }
        // the loop closes here: the next frame starts from this one
        Tex { id: stateTex; sourceItem: win.wired ? project : null; recursive: true }

        ShaderEffect {
            id: carry
            width: win.fine.width; height: win.fine.height
            blending: false
            property var state: win.wired ? stateTex : null
            property var shift: win.wired ? shiftTex : null
            property size size: win.full
            property real dt: win.dt + win.tick * 1e-9
            property real keep: win.warm < 30 ? 0 : 1      // ticks, not drawn frames: a busy GPU may skip many
            property real heal: win.heal
            fragmentShader: win.dir + "carry.frag.qsb"
        }
        Tex { id: shiftTex; sourceItem: win.wired ? carry : null; recursive: true; format: ShaderEffectSource.RGBA32F; textureSize: win.fine }

        ShaderEffect {
            anchors.fill: parent
            property var state: win.wired ? stateTex : null
            property var shift: win.wired ? shiftTex : null
            property var scene: win.wired ? sceneTex : null
            property size size: win.full
            property point cell: win.cell
            property real gloss: win.gloss
            fragmentShader: win.dir + "show.frag.qsb"
        }

        MouseArea {
            anchors.fill: parent
            enabled: !Melt.blank        // the test mode must not be stirred by a passing mouse
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onEntered: win.fresh = true
            onPositionChanged: ev => { if (win.demoFor > 0) return; win.aimX = ev.x; win.aimY = ev.y; }
            onPressed: ev => { win.mending = false; if (ev.button === Qt.RightButton) win.blow(); else win.held = true; }
            onReleased: ev => { if (ev.button === Qt.LeftButton) win.held = false; }
            onCanceled: win.held = false
        }
        Rectangle {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 22 }
            width: hint.implicitWidth + 32; height: 32; radius: Ink.pillRadius
            color: Qt.rgba(0, 0, 0, 0.72)
            opacity: win.gloss
            LLabel { id: hint; anchors.centerIn: parent; color: "#d0d0d0"; text: "Drag to stir   Right click bursts   M melts   Space puts it back   Esc close" }
        }
    }
}

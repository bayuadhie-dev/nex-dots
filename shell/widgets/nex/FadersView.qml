import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.services
import qs.theme

// Faders (SUPER+U): a volume fader on every window that makes sound. Scroll over a window to
// change it, click to mute, drag the dots to set it. State: services/Faders.qml.
PanelWindow {
    id: win

    readonly property bool open: Faders.open
    property bool shown: false
    readonly property var mon: Hyprland.monitors.values.find(m => m.name === screen?.name) ?? null
    readonly property bool main: Hyprland.focusedMonitor?.name === screen?.name
    readonly property var here: Faders.windows.filter(w => w.on && w.mon === mon?.id)
    readonly property var away: Faders.windows.filter(w => !w.on && Faders.of(w.pid).length > 0)

    visible: true
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    mask: Region { item: win.shown ? root : null }
    WlrLayershell.namespace: "quickshell:nex-faders"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open && main ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    onOpenChanged: {
        if (open) { shown = true; keys.forceActiveFocus(); }
        else hideTimer.restart();
    }
    Timer { id: hideTimer; interval: Ink.medium + 60; onTriggered: if (!win.open) win.shown = false }

    function nameOf(cls) { return DesktopEntries.heuristicLookup(cls)?.name ?? cls; }
    function glyphOf(cls) {
        const e = DesktopEntries.heuristicLookup(cls);
        return e ? AppGlyph.forEntry(e) : AppGlyph.glyph("", cls, "", "");
    }

    Item {
        id: keys
        focus: true
        Keys.onPressed: ev => {
            if (ev.key === Qt.Key_Escape) Faders.open = false;
            else if (ev.key === Qt.Key_F) Faders.toggleFollow();
            else return;
            ev.accepted = true;
        }
    }

    component Chip: Rectangle {
        id: chip
        property string label
        property bool on: false
        signal act()
        width: cl.implicitWidth + 28; height: 34; radius: Ink.pillRadius
        color: on ? Ink.text : cm.containsMouse ? Ink.cardHover : Ink.dark ? "#0b0b0b" : "#fafaf9"
        border.width: 1; border.color: on ? Ink.text : Ink.strokeStrong
        LLabel { id: cl; anchors.centerIn: parent; text: chip.label; color: chip.on ? Ink.textInverse : Ink.text }
        MouseArea { id: cm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: chip.act() }
    }

    // Volume as columns of dots; the live level lights them from below
    component Fader: Item {
        id: f
        property int pid
        property int rows: 9
        readonly property int cols: Math.max(10, Math.floor(width / 13))
        readonly property real volume: Faders.volumeOf(pid)
        readonly property bool muted: Faders.mutedOf(pid)
        readonly property real level: muted ? 0 : Math.min(1, peak)
        height: rows * 13

        property real peak: 0
        readonly property int node: Faders.of(pid)[0]?.id ?? 0
        readonly property bool listen: win.open && node > 0
        onListenChanged: if (!listen) reader.running = false
        onNodeChanged: reader.running = false      // started again below, on the new stream
        Timer { running: f.listen && !reader.running; interval: 200; repeat: true; onTriggered: reader.running = true }
        Process {
            id: reader
            command: ["python3", Quickshell.shellDir + "/assets/scripts/level.py", String(f.node)]
            stdout: SplitParser { onRead: line => f.peak = Number(line) || 0 }
            onRunningChanged: if (!running) f.peak = 0
        }
        Canvas {
            anchors.fill: parent
            readonly property var what: [f.volume, f.level, f.muted, f.cols, Ink.dark]
            onWhatChanged: requestPaint()
            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                ctx.fillStyle = Ink.text;
                const cw = width / f.cols, rh = height / f.rows, r = 3.4, lit = Math.round(f.volume * f.cols);
                // perceived loudness, not raw amplitude
                const up = Math.pow(f.level, 0.45) * f.rows;
                for (let i = 0; i < f.cols; i++) {
                    // a hump over the lit part, so the meter reads as one moving shape
                    const h = lit > 0 ? up * (0.55 + 0.45 * Math.sin((i + 0.5) / lit * Math.PI)) : 0;
                    for (let j = 0; j < f.rows; j++) {
                        ctx.globalAlpha = i >= lit ? 0.12 : f.muted ? 0.25 : j < h ? 1 : 0.38;
                        ctx.beginPath();
                        ctx.arc((i + 0.5) * cw, height - (j + 0.5) * rh, r, 0, Math.PI * 2);
                        ctx.fill();
                    }
                }
            }
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.SizeHorCursor
            onPressed: m => Faders.set(f.pid, m.x / width)
            onPositionChanged: m => Faders.set(f.pid, m.x / width)
            onWheel: ev => Faders.set(f.pid, f.volume + (ev.angleDelta.y > 0 ? 0.05 : -0.05))
        }
    }

    Item {
        id: root
        anchors.fill: parent
        opacity: win.open ? 1 : 0
        visible: win.shown
        Behavior on opacity { NumberAnimation { duration: Ink.medium } }

        Rectangle {
            anchors.fill: parent
            color: Ink.dark ? "#050505" : "#f2f2f1"
            MouseArea { anchors.fill: parent; onClicked: Faders.open = false }
        }

        DotText { x: 24; height: 62; text: "FADERS"; font.pixelSize: 30 }
        LLabel {
            anchors.horizontalCenter: parent.horizontalCenter
            height: 62
            text: "Scroll to change   Click to mute   Esc close"
            color: Ink.textFaint
        }
        Chip {
            anchors { right: parent.right; rightMargin: 24 }
            y: 14
            label: Faders.follow ? "Follow focus on   F" : "Follow focus   F"
            on: Faders.follow
            onAct: Faders.toggleFollow()
        }

        Repeater {
            model: ScriptModel { values: win.here; objectProp: "a" }
            Rectangle {
                id: card
                required property var modelData
                readonly property var w: modelData
                readonly property bool loud: Faders.of(w.pid).length > 0
                readonly property bool muted: Faders.mutedOf(w.pid)
                readonly property bool low: Faders.lowered(w.pid)

                x: w.g[0] - (win.mon?.x ?? 0); y: w.g[1] - (win.mon?.y ?? 0)
                width: w.g[2]; height: w.g[3]
                z: (w.fl ? 1000 : 0) + 500 - w.z
                radius: Ink.cardRadius
                color: hit.containsMouse && loud ? Ink.panel : Ink.dark ? "#0b0b0b" : "#fafaf9"
                border.width: 1
                border.color: loud ? Ink.strokeStrong : Ink.stroke
                clip: true

                DotGrid { anchors.fill: parent; radius: Ink.cardRadius; step: 14 }
                MouseArea {
                    id: hit
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: card.loud ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: if (card.loud) Faders.mute(card.w.pid); else Faders.open = false
                    onWheel: ev => { if (card.loud) Faders.set(card.w.pid, Faders.volumeOf(card.w.pid) + (ev.angleDelta.y > 0 ? 0.05 : -0.05)); }
                }

                Row {
                    x: 28; y: 26; spacing: 12
                    LIcon { name: win.glyphOf(card.w.c); size: 20; color: card.loud ? Ink.text : Ink.textFaint; anchors.verticalCenter: parent.verticalCenter }
                    LLabel { text: win.nameOf(card.w.c); color: card.loud ? Ink.text : Ink.textFaint; anchors.verticalCenter: parent.verticalCenter }
                }
                LLabel {
                    anchors.centerIn: parent
                    visible: !card.loud
                    text: "Silent"
                    color: Ink.textFaint
                }
                Column {
                    visible: card.loud
                    anchors.centerIn: parent
                    width: Math.min(card.width - 56, 760)
                    spacing: 26
                    DotText {
                        text: card.muted ? "MUTED" : Math.round(Faders.volumeOf(card.w.pid) * 100) + "%"
                        font.pixelSize: Math.min(120, card.height * 0.22, card.width * 0.2)
                        opacity: card.muted ? 0.4 : 1
                    }
                    Fader { width: parent.width; pid: card.w.pid; rows: card.height > 420 ? 9 : 4 }
                    Row {
                        spacing: 10
                        visible: card.height > 300
                        Chip { label: "Only this"; on: Faders.solo === card.w.pid; onAct: Faders.toggleSolo(card.w.pid) }
                        LLabel {
                            height: 34
                            visible: card.low
                            text: Faders.solo ? "Silenced by another window" : "Turned down, not in focus"
                        }
                    }
                }
            }
        }

        // sound from windows you cannot see
        Row {
            visible: win.main && win.away.length > 0
            anchors { left: parent.left; leftMargin: 14; bottom: parent.bottom; bottomMargin: 16 }
            spacing: 8
            LLabel { text: "Out of sight"; width: 110; height: 66 }
            Repeater {
                model: ScriptModel { values: win.away.slice(0, 4); objectProp: "a" }
                Rectangle {
                    id: far
                    required property var modelData
                    width: 330; height: 66; radius: Ink.pillRadius
                    color: fm.containsMouse ? Ink.panel : Ink.dark ? "#0b0b0b" : "#fafaf9"
                    border.width: 1; border.color: Ink.strokeStrong
                    MouseArea {
                        id: fm
                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: Faders.mute(far.modelData.pid)
                        onWheel: ev => Faders.set(far.modelData.pid, Faders.volumeOf(far.modelData.pid) + (ev.angleDelta.y > 0 ? 0.05 : -0.05))
                    }
                    LIcon { x: 14; height: parent.height; name: win.glyphOf(far.modelData.c); size: 22 }
                    Fader { x: 50; width: 190; rows: 3; pid: far.modelData.pid; anchors.verticalCenter: parent.verticalCenter }
                    LText { anchors.right: parent.right; anchors.rightMargin: 14; height: parent.height; text: Faders.mutedOf(far.modelData.pid) ? "Muted" : Math.round(Faders.volumeOf(far.modelData.pid) * 100) + "%" }
                }
            }
        }
    }
}

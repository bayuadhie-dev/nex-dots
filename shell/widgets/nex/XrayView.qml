import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.services
import qs.theme

// X-Ray (SUPER+I): every window turns into a readout of what runs behind it, drawn exactly
// where the window is: the command, folder and git branch in a terminal, open ports, CPU
// and memory of the whole process tree. Click one to go to it. Data: services/Xray.qml.
PanelWindow {
    id: win

    readonly property bool open: Xray.open
    property bool shown: false
    readonly property var mon: Hyprland.monitors.values.find(m => m.name === screen?.name) ?? null
    readonly property bool main: Hyprland.focusedMonitor?.name === screen?.name
    readonly property var here: Xray.windows.filter(w => w.on && w.mon === mon?.id)
    readonly property var away: Xray.windows.filter(w => !w.on)

    visible: true
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    mask: Region { item: win.shown ? root : null }
    WlrLayershell.namespace: "quickshell:nex-xray"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open && main ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    onOpenChanged: {
        if (open) { shown = true; keys.forceActiveFocus(); }
        else hideTimer.restart();
    }
    Timer { id: hideTimer; interval: Ink.medium + 60; onTriggered: if (!win.open) win.shown = false }

    function size(b) {
        const m = (b ?? 0) / 1048576;
        return m >= 1000 ? (m / 1024).toFixed(1) + " GB" : Math.round(m) + " MB";
    }
    function age(s) {
        if (!(s >= 0)) return "";
        if (s < 60) return Math.floor(s) + " s";
        if (s < 3600) return Math.floor(s / 60) + " min";
        if (s < 86400) return Math.floor(s / 3600) + " h " + Math.floor(s % 3600 / 60) + " min";
        return Math.floor(s / 86400) + " d " + Math.floor(s % 86400 / 3600) + " h";
    }
    function percent(c) { return (c ?? 0) < 9.95 ? (c ?? 0).toFixed(1) : String(Math.round(c)); }
    function nameOf(cls) { return DesktopEntries.heuristicLookup(cls)?.name ?? cls; }
    function glyphOf(cls) {
        const e = DesktopEntries.heuristicLookup(cls);
        return e ? AppGlyph.forEntry(e) : AppGlyph.glyph("", cls, "", "");
    }
    function visit(w) {
        Xray.open = false;
        const t = Hyprland.toplevels.values.find(x => Dock.addressOf(x) === w.a);
        if (!t) return;
        if (Dock.isMinimized(t)) Dock.restore(t);
        else Dock.focusWindow(t);
    }

    Item {
        id: keys
        focus: true
        Keys.onEscapePressed: Xray.open = false
    }

    component Fact: Row {
        property string label
        property string value
        visible: value !== ""
        spacing: 14
        LLabel { width: 72; text: parent.label; color: Ink.textFaint; anchors.verticalCenter: parent.verticalCenter }
        LText { width: Math.max(0, parent.width - 86); text: parent.value; elide: Text.ElideMiddle; anchors.verticalCenter: parent.verticalCenter }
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
            MouseArea { anchors.fill: parent; onClicked: Xray.open = false }
        }

        // ── the whole laptop ──────────────────────────────────────────────
        Row {
            x: 24; y: 0; height: 62; spacing: 18
            DotText { text: "X-RAY"; font.pixelSize: 30; anchors.verticalCenter: parent.verticalCenter }
            LLabel {
                anchors.verticalCenter: parent.verticalCenter
                text: Xray.total > 0 ? "Memory " + win.size(Xray.used) + " of " + win.size(Xray.total) : "Looking"
            }
            // one dot per 1/40 of the memory
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                Repeater {
                    model: 40
                    Rectangle {
                        required property int index
                        width: 6; height: 6; radius: 3
                        color: Ink.text
                        opacity: Xray.total > 0 && index < Xray.used / Xray.total * 40 ? 1 : 0.18
                    }
                }
            }
        }
        LLabel {
            anchors { right: parent.right; rightMargin: 24 }
            height: 62
            text: "Click a window to go to it   Esc close"
            color: Ink.textFaint
        }

        // ── the windows, where they are ───────────────────────────────────
        Repeater {
            model: ScriptModel { values: win.here; objectProp: "a" }
            Rectangle {
                id: card
                required property var modelData
                readonly property var w: modelData
                readonly property bool wide: width > 420 && height > 330
                readonly property bool heavy: w.pid === Xray.heaviest
                readonly property bool busy: w.pid === Xray.busiest
                readonly property var cpu: Xray.history[w.pid] ?? []

                x: w.g[0] - (win.mon?.x ?? 0); y: w.g[1] - (win.mon?.y ?? 0)
                width: w.g[2]; height: w.g[3]
                z: (w.fl ? 1000 : 0) + 500 - w.z
                radius: Ink.cardRadius
                color: hit.containsMouse ? Ink.panel : Ink.dark ? "#0b0b0b" : "#fafaf9"
                border.width: hit.containsMouse ? 2 : 1
                border.color: hit.containsMouse ? Ink.text : Ink.strokeStrong
                clip: true

                DotGrid { anchors.fill: parent; radius: Ink.cardRadius; step: 14 }
                MouseArea { id: hit; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.visit(card.w) }

                Column {
                    x: 28; y: 26
                    width: parent.width - 56
                    spacing: 18

                    Row {
                        width: parent.width
                        spacing: 12
                        LIcon { name: win.glyphOf(card.w.c); size: 20; anchors.verticalCenter: parent.verticalCenter }
                        LLabel { text: win.nameOf(card.w.c); anchors.verticalCenter: parent.verticalCenter }
                        Repeater {
                            model: [card.heavy ? "Most memory" : "", card.busy ? "Busiest" : ""].filter(x => x)
                            Rectangle {
                                required property string modelData
                                width: tag.implicitWidth + 14; height: 20; radius: 4
                                color: Ink.text
                                anchors.verticalCenter: parent.verticalCenter
                                LLabel { id: tag; anchors.centerIn: parent; text: parent.modelData; color: Ink.textInverse }
                            }
                        }
                    }
                    DotText {
                        width: parent.width
                        text: card.w.cmd === undefined ? win.nameOf(card.w.c) : card.w.idle ? "idle" : card.w.cmd
                        font.pixelSize: card.wide ? 46 : 28
                        elide: Text.ElideRight
                    }
                    Column {
                        width: parent.width
                        spacing: 9
                        visible: card.height > 300
                        Fact { width: parent.width; label: "Folder"; value: card.w.cwd ?? "" }
                        Fact {
                            width: parent.width; label: "Git"
                            value: card.w.git ? card.w.git.branch + " · " + (card.w.git.dirty ? card.w.git.dirty + " changed" : "clean") : ""
                        }
                        Fact { width: parent.width; label: "Running"; value: win.age(card.w.cmd !== undefined && !card.w.idle ? card.w.cmdAge : card.w.age) }
                        Fact { width: parent.width; label: "Ports"; value: (card.w.ports ?? []).join("  ") }
                        Fact { width: parent.width; label: "Online"; value: card.w.conns ? card.w.conns + (card.w.conns === 1 ? " connection" : " connections") : "" }
                        Fact { width: parent.width; label: "Process"; value: (card.w.procs ?? 1) + (card.w.shared > 1 ? " · shared by " + card.w.shared + " windows" : "") }
                    }
                }

                // what the memory is made of
                Column {
                    x: 28
                    width: parent.width - 56
                    anchors.bottom: meters.top
                    anchors.bottomMargin: 40
                    spacing: 9
                    visible: card.wide && card.height > 760
                    LLabel { text: "Inside"; bottomPadding: 6 }
                    Repeater {
                        model: card.w.top ?? []
                        Item {
                            id: part
                            required property var modelData
                            width: parent.width; height: 20
                            LText { width: 190; height: 20; text: part.modelData[0] + (part.modelData[1] > 1 ? "  ×" + part.modelData[1] : "") }
                            Row {
                                x: 204; spacing: 4
                                anchors.verticalCenter: parent.verticalCenter
                                Repeater {
                                    model: Math.max(0, Math.floor((part.width - 204 - 90) / 10))
                                    Rectangle {
                                        required property int index
                                        width: 6; height: 6; radius: 3
                                        color: Ink.text
                                        opacity: index < part.modelData[2] / Math.max(1, card.w.mem) * Math.floor((part.width - 294) / 10) ? 1 : 0.12
                                    }
                                }
                            }
                            LText { anchors.right: parent.right; height: 20; text: win.size(part.modelData[2]); color: Ink.textDim }
                        }
                    }
                }

                // CPU and memory, and the last minute of CPU as columns of dots
                Column {
                    id: meters
                    x: 28
                    width: parent.width - 56
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 26
                    spacing: 16
                    visible: card.height > 180
                    Row {
                        spacing: 40
                        Column {
                            LLabel { text: "CPU"; color: Ink.textFaint }
                            DotText { text: win.percent(card.w.cpu) + "%"; font.pixelSize: card.wide ? 40 : 24 }
                        }
                        Column {
                            LLabel { text: "Memory"; color: Ink.textFaint }
                            DotText { text: win.size(card.w.mem); font.pixelSize: card.wide ? 40 : 24 }
                        }
                    }
                    Canvas {
                        id: graph
                        visible: card.wide
                        width: parent.width; height: 96
                        readonly property var data: card.cpu
                        readonly property color ink: Ink.text
                        onDataChanged: requestPaint()
                        onInkChanged: requestPaint()
                        onWidthChanged: requestPaint()
                        onPaint: {
                            const ctx = getContext("2d");
                            ctx.reset();
                            const n = Xray.samples, rows = 8, cw = width / n, rh = height / rows, r = Math.min(cw, rh) * 0.3;
                            // scaled to its own peak, but never finer than 5 % for the full height
                            const peak = Math.max(5, ...data);
                            ctx.fillStyle = ink;
                            for (let i = 0; i < n; i++) {
                                const v = data[data.length - n + i];
                                const lit = v === undefined ? 0 : Math.max(1, Math.round(v / peak * rows));
                                for (let j = 0; j < rows; j++) {
                                    ctx.globalAlpha = j < lit ? 1 : 0.1;
                                    ctx.beginPath();
                                    ctx.arc((i + 0.5) * cw, height - (j + 0.5) * rh, r, 0, Math.PI * 2);
                                    ctx.fill();
                                }
                            }
                        }
                    }
                }
            }
        }

        // ── windows you cannot see right now ──────────────────────────────
        Row {
            visible: win.main && win.away.length > 0
            anchors { left: parent.left; leftMargin: 14; bottom: parent.bottom; bottomMargin: 20 }
            height: 62
            spacing: 8
            LLabel { text: "Out of sight"; width: 110; anchors.verticalCenter: parent.verticalCenter }
            Repeater {
                model: ScriptModel { values: win.away.slice(0, 7); objectProp: "a" }
                Rectangle {
                    id: chip
                    required property var modelData
                    readonly property bool loud: modelData.pid === Xray.heaviest || modelData.pid === Xray.busiest
                    width: cr.width + 28; height: 62; radius: Ink.pillRadius
                    color: ch.containsMouse ? Ink.panel : Ink.dark ? "#0b0b0b" : "#fafaf9"
                    border.width: 1
                    border.color: loud ? Ink.text : Ink.stroke
                    Row {
                        id: cr
                        anchors.centerIn: parent
                        spacing: 12
                        LIcon { name: win.glyphOf(chip.modelData.c); size: 22; anchors.verticalCenter: parent.verticalCenter }
                        Column {
                            spacing: 3
                            LText { text: win.nameOf(chip.modelData.c) }
                            LLabel { text: win.size(chip.modelData.mem) + "  " + win.percent(chip.modelData.cpu) + "%" + (chip.modelData.pid === Xray.heaviest ? "  most memory" : "") }
                        }
                    }
                    MouseArea { id: ch; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.visit(chip.modelData) }
                }
            }
        }
    }
}

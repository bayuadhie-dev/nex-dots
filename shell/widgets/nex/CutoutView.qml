import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.services
import qs.theme

// Cutout (SUPER+O): drag a box over part of a window and that part stays on screen, live.
// Drag a piece to move it, scroll to resize, click to go to its window. The bell tells you
// when the picture stops moving. State: services/Cutout.qml.
Scope {
    id: scope
    required property ShellScreen screen
    readonly property var mon: Hyprland.monitors.values.find(m => m.name === screen?.name) ?? null
    readonly property var mine: Cutout.pieces.filter(p => p.screen === screen?.name)

    // ── choosing ──────────────────────────────────────────────────────────
    PanelWindow {
        id: picker
        screen: scope.screen
        visible: Cutout.picking
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.namespace: "quickshell:nex-cutout"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: visible && Hyprland.focusedMonitor?.name === scope.screen.name ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        readonly property var windows: Cutout.picking ? Cutout.visibleOn(scope.mon) : []
        property var target: null
        function under(x, y) {
            const gx = x + (scope.mon?.x ?? 0), gy = y + (scope.mon?.y ?? 0);
            return windows.find(c => gx >= c.at[0] && gy >= c.at[1] && gx < c.at[0] + c.size[0] && gy < c.at[1] + c.size[1]) ?? null;
        }
        onVisibleChanged: { target = null; area.drawn = false; if (visible) esc.forceActiveFocus(); }

        Item { id: esc; focus: true; Keys.onEscapePressed: Cutout.picking = false }

        // the box to cut (or the whole window under the pointer), with the rest dimmed around it
        Item {
            id: box
            readonly property var t: picker.target
            readonly property real tx: t ? t.at[0] - (scope.mon?.x ?? 0) : 0
            readonly property real ty: t ? t.at[1] - (scope.mon?.y ?? 0) : 0
            x: !t ? 0 : area.drawn ? Math.max(tx, Math.min(area.x0, area.x1)) : tx
            y: !t ? 0 : area.drawn ? Math.max(ty, Math.min(area.y0, area.y1)) : ty
            width: !t ? 0 : area.drawn ? Math.max(0, Math.min(tx + t.size[0], Math.max(area.x0, area.x1)) - x) : t.size[0]
            height: !t ? 0 : area.drawn ? Math.max(0, Math.min(ty + t.size[1], Math.max(area.y0, area.y1)) - y) : t.size[1]
        }
        component Dim: Rectangle { color: Qt.rgba(0, 0, 0, 0.6) }
        Dim { width: parent.width; height: box.y }
        Dim { y: box.y + box.height; width: parent.width; height: parent.height - y }
        Dim { y: box.y; width: box.x; height: box.height }
        Dim { x: box.x + box.width; y: box.y; width: parent.width - x; height: box.height }
        Rectangle { x: box.x - 1; y: box.y - 1; width: box.width + 2; height: box.height + 2; color: "transparent"; border.width: 2; border.color: "white"; visible: !!box.t }

        Rectangle {
            anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 10 }
            width: hint.implicitWidth + 32; height: 40; radius: Ink.pillRadius
            color: Ink.glassStrong
            border.width: 1; border.color: Ink.stroke
            LLabel { id: hint; anchors.centerIn: parent; color: Ink.text; text: "Drag over a part to pin   Click for the whole window   Esc" }
        }

        MouseArea {
            id: area
            property real x0: 0; property real y0: 0
            property real x1: 0; property real y1: 0
            property bool drawn: false
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.CrossCursor
            onPressed: m => {
                if (m.button === Qt.RightButton) { Cutout.picking = false; return; }
                x0 = x1 = m.x; y0 = y1 = m.y;
                picker.target = picker.under(m.x, m.y);
            }
            onPositionChanged: m => {
                if (!pressed) { picker.target = picker.under(m.x, m.y); return; }
                x1 = m.x; y1 = m.y;
                if (Math.abs(x1 - x0) + Math.abs(y1 - y0) > 12) drawn = true;
            }
            onReleased: m => {
                if (m.button !== Qt.LeftButton) return;
                if (box.t) Cutout.add(box.t, box.x - box.tx, box.y - box.ty, box.width, box.height, scope.screen.name);
                Cutout.picking = false;
            }
        }
    }

    // ── the pieces ────────────────────────────────────────────────────────
    PanelWindow {
        id: board
        screen: scope.screen
        visible: scope.mine.length > 0
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.namespace: "quickshell:nex-cutout"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        mask: Region { regions: regions.instances }
        Variants {
            id: regions
            model: tiles.count > 0 ? scope.mine.map(p => p.id) : []
            Region {
                required property string modelData
                item: { tiles.count; for (let i = 0; i < tiles.count; i++) { const t = tiles.itemAt(i); if (t?.modelData.id === modelData) return t; } return null; }
            }
        }

        Repeater {
            id: tiles
            model: ScriptModel { values: scope.mine; objectProp: "id" }
            Rectangle {
                id: tile
                required property var modelData
                required property int index
                readonly property var p: modelData
                readonly property var source: Cutout.toplevel(p.a)
                readonly property real aspect: p.w / p.h
                property real wide: Math.min(p.w, 460, 340 * aspect)
                readonly property real bar: 30

                // moving / still
                property string mark: ""
                property double changed: Date.now()
                property double since: Date.now()   // start of the current run of movement
                property double now: Date.now()
                property bool bell: false
                property bool rang: false
                readonly property bool quiet: now - changed > 6000
                // Hidden windows may simply have stopped drawing: no change says nothing then,
                // unless this one has been seen moving while hidden
                readonly property bool hidden: !!source && (Dock.isMinimized(source) || source.workspace?.active === false)
                property double hiddenAt: 0
                onHiddenChanged: { if (hidden) hiddenAt = Date.now(); else changed = Date.now(); rejoin.restart(); }
                // A capture goes blank when its window moves between desktops: connect it anew
                property bool feed: true
                Timer { id: rejoin; interval: 350; onTriggered: { tile.feed = false; refeed.restart(); } }
                Timer { id: refeed; interval: 60; onTriggered: tile.feed = true }
                readonly property bool paused: quiet && hidden && changed < hiddenAt + 3000
                readonly property bool still: quiet && !paused

                width: Math.round(wide) + 2
                height: Math.round(wide / aspect) + bar + 1
                x: scope.screen.width - width - 24 - (index % 3) * 28
                y: scope.screen.height - height - Ink.reserve - 16 - index * 44
                z: grab.pressed ? 2 : 1
                radius: Ink.pillRadius
                color: Ink.dark ? "#0b0b0b" : "#fafaf9"
                border.width: rang ? 3 : 1
                border.color: rang || hover.hovered ? Ink.text : Ink.strokeStrong

                function clampIn() {
                    x = Math.max(0, Math.min(scope.screen.width - width, x));
                    y = Math.max(0, Math.min(scope.screen.height - height, y));
                }
                Component.onCompleted: { x = x; y = y; clampIn(); }   // from here on it is moved by hand
                HoverHandler { id: hover }

                Item {
                    id: crop
                    x: 1; y: tile.bar
                    width: Math.round(tile.wide); height: Math.round(tile.wide / tile.aspect)
                    clip: true
                    ScreencopyView {
                        id: view
                        // same pixels even if the window is resized later
                        readonly property real full: crop.width / tile.p.r[2]
                        property real firstWidth: 0
                        onSourceSizeChanged: if (!firstWidth && sourceSize.width > 0) firstWidth = sourceSize.width
                        readonly property real k: firstWidth > 0 ? full / firstWidth : 0
                        width: k > 0 && sourceSize.width > 0 ? sourceSize.width * k : full
                        height: k > 0 && sourceSize.height > 0 ? sourceSize.height * k : crop.height / tile.p.r[3]
                        x: -tile.p.r[0] * full; y: -tile.p.r[1] * crop.height / tile.p.r[3]
                        captureSource: tile.feed ? tile.source?.wayland ?? null : null
                        live: true
                    }
                }

                MouseArea {
                    id: grab
                    anchors.fill: parent
                    property real px: 0; property real py: 0
                    property bool moved: false
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                    cursorShape: moved && pressed ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                    onPressed: m => { px = m.x; py = m.y; moved = false; tile.rang = false; }
                    onPositionChanged: m => {
                        if (!pressed) return;
                        if (Math.abs(m.x - px) + Math.abs(m.y - py) > 6) moved = true;
                        if (moved) { tile.x += m.x - px; tile.y += m.y - py; tile.clampIn(); }
                    }
                    onClicked: m => {
                        if (m.button === Qt.MiddleButton) Cutout.remove(tile.p.id);
                        else if (!moved) Cutout.visit(tile.p);
                    }
                    onWheel: ev => {
                        const old = tile.wide, oldH = tile.height;
                        tile.wide = Math.max(140, Math.min(scope.screen.width * 0.7, (scope.screen.height * 0.7) * tile.aspect, old * (ev.angleDelta.y > 0 ? 1.1 : 1 / 1.1)));
                        tile.x -= (tile.wide - old) / 2; tile.y -= (tile.height - oldH) / 2;
                        tile.clampIn();
                    }
                }

                Row {
                    x: 10; height: tile.bar; spacing: 8
                    Rectangle {
                        width: 7; height: 7; radius: 4
                        anchors.verticalCenter: parent.verticalCenter
                        color: tile.quiet ? "transparent" : Ink.text
                        border.width: 1; border.color: Ink.text
                    }
                    LLabel {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, tile.width - 86)
                        color: tile.quiet ? Ink.textDim : Ink.text
                        text: {
                            const s = Math.floor((tile.now - tile.changed) / 1000);
                            return tile.paused ? "Paused, window hidden" : !tile.still ? "Moving" : "Still " + (s < 60 ? s + " s" : Math.floor(s / 60) + " min");
                        }
                    }
                }
                Row {
                    anchors.right: parent.right; anchors.rightMargin: 4
                    height: tile.bar
                    LButton {
                        width: 26; height: 26; iconSize: 16
                        anchors.verticalCenter: parent.verticalCenter
                        icon: tile.bell ? "notifications_active" : "notifications"
                        active: tile.bell
                        onClicked: { tile.bell = !tile.bell; tile.since = tile.changed = Date.now(); tile.rang = false; }
                    }
                    LButton {
                        width: 26; height: 26; iconSize: 16
                        anchors.verticalCenter: parent.verticalCenter
                        icon: "close"
                        onClicked: Cutout.remove(tile.p.id)
                    }
                }

                Connections {
                    target: Cutout
                    function onWatchAll() { tile.bell = true; tile.since = tile.changed = Date.now(); }
                }

                // A small copy of the picture every 2 s; same checksum = nothing moved
                readonly property string file: Cutout.scratch + "/" + p.id + ".png"
                Timer {
                    interval: 2000; running: true; repeat: true; triggeredOnStart: false
                    onTriggered: {
                        tile.now = Date.now();
                        if (!view.hasContent) { rejoin.restart(); return; }
                        if (sum.running) return;
                        crop.grabToImage(r => { if (r.saveToFile(tile.file)) sum.running = true; });
                    }
                }
                Process {
                    id: sum
                    command: ["sh", "-c", 'md5sum < "$1"; rm -f "$1"', "cutout", tile.file]
                    stdout: StdioCollector {
                        onStreamFinished: {
                            if (tile.mark !== text) {
                                if (tile.still) tile.since = Date.now();
                                tile.mark = text;
                                tile.changed = Date.now();
                            }
                            tile.now = Date.now();
                            if (tile.bell && tile.still) {
                                tile.bell = false;
                                tile.rang = true;
                                Quickshell.execDetached(["notify-send", "-a", "Cutout", (DesktopEntries.heuristicLookup(tile.p.c)?.name ?? tile.p.c) + " stopped moving",
                                    "The pinned part has been still for " + Math.round((tile.now - tile.changed) / 1000) + " seconds."]);
                            }
                        }
                    }
                }
            }
        }
    }
}

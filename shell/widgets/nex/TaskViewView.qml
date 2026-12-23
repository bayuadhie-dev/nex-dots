import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import qs.services
import qs.theme

// Task View (SUPER+Tab, `overview` IPC): the desktops and their windows.
// Top: a strip of desktops (workspaces), each a live miniature of its windows,
// plus "New desktop". Middle: every window of the current desktop laid out side
// by side with a live preview. Click a window to go to it, hover for its close
// button, drag it onto a desktop (or onto "+") to move it there. Click a desktop
// to switch, Esc or an empty spot to leave.
//
// Always mapped like the switcher (a remapped layer showed stale frames); when
// closed it is empty and click-through.
PanelWindow {
    id: win

    readonly property bool open: GlobalStates.overviewOpen
    property bool shown: false
    property int viewWs: Hyprland.focusedWorkspace?.id ?? 1
    property var dragging: null        // the toplevel being dragged
    property int dropWs: 0             // desktop under the drag (-1 = new)

    // Set only when opening, and only if it really changed: reassigning a
    // PanelWindow's screen recreates its surface, and a binding on the focused
    // monitor fired on every focus change (Alt+Tab!), leaving frozen frames.
    property var targetScreen: Quickshell.screens[0]
    function pickScreen() {
        const sc = Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0];
        if (sc !== targetScreen) targetScreen = sc;
    }
    screen: targetScreen
    visible: true
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    mask: Region { item: win.shown ? root : null }
    WlrLayershell.namespace: "quickshell:nex-taskview"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    readonly property real sw: screen?.width ?? 1920
    readonly property real sh: screen?.height ?? 1200
    readonly property var monitorIpc: Hyprland.focusedMonitor?.lastIpcObject ?? null
    readonly property real monX: monitorIpc?.x ?? 0
    readonly property real monY: monitorIpc?.y ?? 0

    function addr(t) {
        const a = String(t?.address ?? "");
        return a.startsWith("0x") ? a : "0x" + a;
    }
    function appIdOf(t) { return t?.wayland?.appId ?? t?.lastIpcObject?.class ?? ""; }
    function glyphOf(t) {
        const id = appIdOf(t);
        const e = DesktopEntries.heuristicLookup(id);
        return e ? AppGlyph.forEntry(e) : AppGlyph.glyph("", id, "", "");
    }
    function iconOf(t) {
        const id = appIdOf(t);
        const e = DesktopEntries.heuristicLookup(id);
        return Quickshell.iconPath(e?.icon ?? id, "application-x-executable");
    }

    readonly property var toplevels: Hyprland.toplevels.values
    function windowsOn(id) {
        return toplevels.filter(t => t.workspace?.id === id && t.lastIpcObject?.mapped !== false && !(t.lastIpcObject?.hidden));
    }
    readonly property var desktops: {
        const ids = Hyprland.workspaces.values.map(w => w.id).filter(id => id > 0);
        if (!ids.includes(viewWs)) ids.push(viewWs);
        ids.sort((a, b) => a - b);
        return ids;
    }
    readonly property var current: windowsOn(viewWs)

    onOpenChanged: {
        if (open) {
            pickScreen();
            Hyprland.refreshToplevels();
            Hyprland.refreshWorkspaces();
            Hyprland.refreshMonitors();
            viewWs = Hyprland.focusedWorkspace?.id ?? 1;
            dragging = null;
            shown = true;
            keys.forceActiveFocus();
        } else {
            hideTimer.restart();
        }
    }
    Timer { id: hideTimer; interval: Ink.medium + 60; onTriggered: if (!win.open) win.shown = false }

    function close() { GlobalStates.overviewOpen = false; }
    function goTo(t) {
        close();
        if (Dock.isMinimized(t)) Dock.restore(t);
        else Dock.focusWindow(t);
    }
    function switchTo(id) {
        Hyprland.dispatch(`hl.dsp.focus({ workspace = ${id} })`);
        viewWs = id;
    }
    function moveTo(t, id) {
        Hyprland.dispatch(`hl.dsp.window.move({ window = "address:${addr(t)}", workspace = ${id}, follow = false })`);
        Qt.callLater(() => { Hyprland.refreshToplevels(); Hyprland.refreshWorkspaces(); });
    }
    function newDesktop() {
        return Math.max(0, ...desktops) + 1;
    }

    Item {
        id: keys
        focus: true
        Keys.onPressed: ev => {
            if (ev.key === Qt.Key_Escape) win.close();
            else if (ev.key === Qt.Key_Left) win.switchTo(Math.max(1, win.viewWs - 1));
            else if (ev.key === Qt.Key_Right) win.switchTo(win.viewWs + 1);
            ev.accepted = true;
        }
    }

    Item {
        id: root
        anchors.fill: parent
        opacity: win.open ? 1 : 0
        visible: win.shown
        Behavior on opacity { NumberAnimation { duration: Ink.medium; easing.type: Easing.BezierSpline; easing.bezierCurve: Ink.glide } }

        // dim backdrop; a click on empty space leaves
        Rectangle {
            anchors.fill: parent
            color: Ink.dark ? Qt.rgba(0.04, 0.05, 0.07, 0.86) : Qt.rgba(0.88, 0.9, 0.93, 0.86)
            MouseArea { anchors.fill: parent; onClicked: win.close() }
        }

        // ── desktops strip ──────────────────────────────────────────────
        readonly property real thumbH: 118
        readonly property real thumbW: thumbH * win.sw / win.sh

        Row {
            id: strip
            anchors.horizontalCenter: parent.horizontalCenter
            y: win.open ? 34 : 10
            Behavior on y { NumberAnimation { duration: Ink.medium; easing.type: Easing.BezierSpline; easing.bezierCurve: Ink.glide } }
            spacing: 18

            Repeater {
                model: win.desktops
                Item {
                    id: desk
                    required property int modelData
                    readonly property bool here: modelData === win.viewWs
                    readonly property bool target: win.dragging !== null && win.dropWs === modelData
                    width: root.thumbW
                    height: root.thumbH + 28

                    Rectangle {
                        id: deskFrame
                        width: root.thumbW
                        height: root.thumbH
                        radius: 8
                        color: Ink.tint(0.07)
                        border.width: desk.here || desk.target ? 2 : 1
                        border.color: desk.target ? Ink.accentHi : desk.here ? Ink.accent : Ink.stroke
                        scale: desk.target ? 1.06 : deskHover.hovered ? 1.03 : 1
                        Behavior on scale { NumberAnimation { duration: Ink.fast; easing.type: Easing.BezierSpline; easing.bezierCurve: Ink.glide } }

                        // miniature: each window at its real position
                        ClippingRectangle {
                            anchors.fill: parent
                            anchors.margins: 2
                            radius: 7
                            color: "transparent"
                            Repeater {
                                model: win.windowsOn(desk.modelData)
                                Item {
                                    id: mini
                                    required property var modelData
                                    readonly property var ipc: modelData.lastIpcObject
                                    readonly property real k: (root.thumbW - 4) / win.sw
                                    x: ((ipc?.at?.[0] ?? 0) - win.monX) * k
                                    y: ((ipc?.at?.[1] ?? 0) - win.monY) * k
                                    width: (ipc?.size?.[0] ?? 100) * k
                                    height: (ipc?.size?.[1] ?? 100) * k
                                    ClippingRectangle {
                                        anchors.fill: parent
                                        radius: 4
                                        color: Ink.tint(0.12)
                                        ScreencopyView {
                                            anchors.fill: parent
                                            captureSource: win.shown ? mini.modelData.wayland : null
                                            live: false
                                            constraintSize: Qt.size(mini.width * 2, mini.height * 2)
                                        }
                                    }
                                }
                            }
                        }

                        HoverHandler { id: deskHover }
                        TapHandler { onTapped: win.switchTo(desk.modelData) }
                    }
                    Text {
                        anchors.top: deskFrame.bottom
                        anchors.topMargin: 7
                        anchors.horizontalCenter: deskFrame.horizontalCenter
                        // Hyprland names desktops 1-3 (nex-desktops.lua: Terminal, Browser, Chat & Music)
                        readonly property string wsName: Hyprland.workspaces.values.find(w => w.id === desk.modelData)?.name ?? ""
                        text: wsName !== "" && wsName !== String(desk.modelData) ? wsName : "Desktop " + desk.modelData
                        font.family: Ink.font
                        font.pixelSize: 12
                        font.weight: desk.here ? Font.DemiBold : Font.Normal
                        color: desk.here ? Ink.text : Ink.textDim
                    }
                }
            }

            // New desktop
            Item {
                id: plus
                readonly property bool target: win.dragging !== null && win.dropWs === -1
                width: root.thumbH * 0.8
                height: root.thumbH + 28
                Rectangle {
                    width: parent.width
                    height: root.thumbH
                    radius: 8
                    color: plus.target ? Qt.alpha(Ink.accent, 0.25) : plusHover.hovered ? Ink.tint(0.12) : Ink.tint(0.06)
                    border.width: 1
                    border.color: plus.target ? Ink.accentHi : Ink.stroke
                    Text { anchors.centerIn: parent; text: "+"; font.pixelSize: 34; font.weight: Font.Light; color: Ink.textDim }
                    HoverHandler { id: plusHover }
                    TapHandler { onTapped: win.switchTo(win.newDesktop()) }
                }
                Text {
                    anchors.bottom: parent.bottom
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "New desktop"
                    font.family: Ink.font
                    font.pixelSize: 12
                    color: Ink.textDim
                }
            }
        }

        // ── windows of the current desktop ──────────────────────────────
        Item {
            id: stage
            anchors.top: strip.bottom
            anchors.topMargin: 36
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Ink.reserve + 20
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 80
            anchors.rightMargin: 80

            // grid: as square as possible, every card keeps its window's aspect
            readonly property int n: win.current.length
            readonly property int cols: Math.max(1, Math.ceil(Math.sqrt(n * width / Math.max(1, height) * 0.62)))
            readonly property int rows: Math.max(1, Math.ceil(n / cols))
            readonly property real gap: 28
            readonly property real cellW: (width - gap * (cols - 1)) / cols
            readonly property real cellH: (height - gap * (rows - 1)) / rows

            Text {
                anchors.centerIn: parent
                visible: stage.n === 0
                text: "No windows on this desktop"
                font.family: Ink.font
                font.pixelSize: 16
                color: Ink.textDim
            }

            Repeater {
                model: win.current
                Item {
                    id: tile
                    required property var modelData
                    required property int index
                    readonly property var ipc: modelData.lastIpcObject
                    readonly property real aspect: (ipc?.size?.[0] ?? 16) / Math.max(1, ipc?.size?.[1] ?? 10)
                    readonly property int row: Math.floor(index / stage.cols)
                    readonly property int col: index % stage.cols
                    readonly property int inRow: row === stage.rows - 1 ? stage.n - row * stage.cols : stage.cols
                    readonly property real rowOffset: (stage.cols - inRow) * (stage.cellW + stage.gap) / 2
                    // fit the window's aspect in the cell (title row below the preview)
                    readonly property real boxW: Math.min(stage.cellW, (stage.cellH - 40) * aspect, 900)
                    readonly property real boxH: boxW / aspect
                    readonly property real homeX: rowOffset + col * (stage.cellW + stage.gap) + (stage.cellW - boxW) / 2
                    readonly property real homeY: row * (stage.cellH + stage.gap) + (stage.cellH - boxH - 40) / 2

                    x: homeX + (drag.active ? drag.activeTranslation.x : 0)
                    y: homeY + (drag.active ? drag.activeTranslation.y : 0)
                    width: boxW
                    height: boxH + 40
                    z: drag.active ? 10 : 0
                    scale: drag.active ? 0.55 : hover.hovered ? 1.025 : 1
                    // tiles float up one after another when Task View opens
                    property real enterT: win.open ? 1 : 0
                    Behavior on enterT {
                        SequentialAnimation {
                            PauseAnimation { duration: win.open ? Math.min(tile.index, 8) * 28 : 0 }
                            NumberAnimation { duration: win.open ? Ink.enter : Ink.leave; easing.type: Easing.BezierSpline; easing.bezierCurve: win.open ? Ink.pop : Ink.exit }
                        }
                    }
                    opacity: Math.min(1, enterT * 1.6)
                    transform: [
                        Scale { origin.x: tile.width / 2; origin.y: tile.height / 2; xScale: 0.9 + 0.1 * tile.enterT; yScale: xScale },
                        Translate { y: (1 - tile.enterT) * 26 }
                    ]
                    Behavior on x { enabled: !drag.active; NumberAnimation { duration: Ink.medium; easing.type: Easing.BezierSpline; easing.bezierCurve: Ink.glide } }
                    Behavior on y { enabled: !drag.active; NumberAnimation { duration: Ink.medium; easing.type: Easing.BezierSpline; easing.bezierCurve: Ink.glide } }
                    Behavior on scale { NumberAnimation { duration: Ink.fast; easing.type: Easing.BezierSpline; easing.bezierCurve: Ink.glide } }

                    RectangularShadow {
                        anchors.fill: shot
                        radius: 8
                        blur: 30
                        offset.y: 10
                        color: Qt.rgba(0, 0, 0, 0.4)
                    }
                    ClippingRectangle {
                        id: shot
                        width: parent.width
                        height: tile.boxH
                        radius: 8
                        color: Ink.tint(0.08)
                        border.width: hover.hovered ? 2 : 0
                        border.color: Ink.accent
                        ScreencopyView {
                            anchors.fill: parent
                            captureSource: win.shown ? tile.modelData.wayland : null
                            live: win.open
                            constraintSize: Qt.size(tile.boxW * 1.5, tile.boxH * 1.5)
                        }
                    }
                    Row {
                        anchors.top: shot.bottom
                        anchors.topMargin: 10
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 8
                        AppIcon { size: 20; plain: true; glyph: win.glyphOf(tile.modelData); anchors.verticalCenter: parent.verticalCenter }
                        Text {
                            width: Math.min(implicitWidth, tile.width - 30)
                            text: tile.modelData.title || win.appIdOf(tile.modelData)
                            elide: Text.ElideRight
                            font.family: Ink.font
                            font.pixelSize: 13
                            color: Ink.text
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                    Rectangle {
                        visible: hover.hovered && !drag.active
                        anchors { right: shot.right; top: shot.top; margins: 10 }
                        width: 28; height: 28; radius: 8
                        color: closeHover.hovered ? Ink.danger : Qt.rgba(0, 0, 0, 0.5)
                        Text { anchors.centerIn: parent; text: "✕"; color: "white"; font.pixelSize: 13 }
                        HoverHandler { id: closeHover }
                        TapHandler { onTapped: Dock.closeWindow(tile.modelData) }
                    }

                    HoverHandler { id: hover }
                    TapHandler { onTapped: win.goTo(tile.modelData) }
                    DragHandler {
                        id: drag
                        target: null
                        onActiveChanged: {
                            if (active) {
                                win.dragging = tile.modelData;
                            } else {
                                const d = win.dropWs;
                                const t = win.dragging;
                                win.dragging = null;
                                win.dropWs = 0;
                                if (t && d === -1) win.moveTo(t, win.newDesktop());
                                else if (t && d > 0 && d !== win.viewWs) win.moveTo(t, d);
                            }
                        }
                        onCentroidChanged: {
                            if (!active) return;
                            // which desktop tile is under the pointer?
                            const p = tile.mapToItem(strip, centroid.position.x, centroid.position.y);
                            let hit = 0;
                            for (let i = 0; i < strip.children.length; i++) {
                                const c = strip.children[i];
                                if (!c.visible || c.width === 0) continue;
                                if (p.x >= c.x && p.x <= c.x + c.width && p.y >= c.y - 10 && p.y <= c.y + c.height + 10)
                                    hit = c === plus ? -1 : (c.modelData ?? 0);
                            }
                            win.dropWs = hit;
                        }
                    }
                }
            }
        }
    }
}

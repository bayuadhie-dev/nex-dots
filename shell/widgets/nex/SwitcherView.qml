import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import qs.services
import qs.theme

// Alt+Tab: a glass strip of live window previews, most recently
// used first. Hold Alt and tap Tab (Shift+Tab goes back), release Alt to switch.
// Also: arrows, mouse hover + click, Q/Delete closes the highlighted window,
// Esc cancels. Minimized windows are listed last and restored when picked.
//
// Hyprland binds ALT+Tab / ALT+SHIFT+Tab to `switcher next|prev` and the Alt
// release to `switcher commit` (nex-switcher in keybinds), so it works even
// if the release reaches the compositor before this window has keyboard focus.
PanelWindow {
    id: win

    property bool open: false
    property bool shown: false
    property int index: 0
    property var list: []          // HyprlandToplevel, MRU order
    // Hover only picks a card once the mouse really moves (a cursor that just
    // happens to sit where the strip appears must not steal the selection)
    property point mouseStart: Qt.point(-1, -1)
    property bool mouseArmed: false

    // Set only when opening, and only if it really changed: reassigning a
    // PanelWindow's screen recreates its surface, and a binding on the focused
    // monitor fired on every focus change (Alt+Tab!), leaving frozen frames.
    property var targetScreen: Quickshell.screens[0]
    function pickScreen() {
        const sc = Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0];
        if (sc !== targetScreen) targetScreen = sc;
    }
    screen: targetScreen
    // Always mapped: hiding and re-showing the layer left a stale frame on
    // screen. When closed it is empty and lets every click through (mask).
    visible: true
    mask: Region { item: win.open ? catcher : null }
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.namespace: "quickshell:nex-switcher"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    function addr(t) {
        const a = String(t?.address ?? "");
        return a.startsWith("0x") ? a : "0x" + a;
    }

    // Most-recently-used order, kept live from Hyprland's focus events (seeded
    // once from hyprctl), so opening needs no round trip: content and keyboard
    // focus arrive in the same frame. (Waiting on hyprctl first left the overlay
    // frozen on an empty frame now and then.)
    property var mru: []
    function touch(address) {
        if (!address) return;
        const a = address.startsWith("0x") ? address : "0x" + address;
        mru = [a].concat(mru.filter(x => x !== a));
    }
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "activewindowv2") win.touch(event.data);
            else if (event.name === "closewindow") win.mru = win.mru.filter(x => x !== "0x" + event.data && x !== event.data);
        }
    }
    Process {
        id: seed
        running: true
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                let raw = [];
                try { raw = JSON.parse(this.text); } catch (e) { raw = []; }
                raw.sort((a, b) => a.focusHistoryID - b.focusHistoryID);
                const seen = raw.map(c => c.address);
                win.mru = win.mru.concat(seen.filter(a => !win.mru.includes(a)));
            }
        }
    }

    // Warm-up: the very first time content appeared on this (always-mapped)
    // overlay it came up frozen, every time. So draw it once, invisibly (1 %
    // opacity, nothing clickable), a moment after the shell loads.
    property bool warming: false
    Timer {
        running: true
        interval: 2500
        onTriggered: {
            if (win.open) return;
            win.list = win.buildList();
            win.warming = true;
            win.shown = true;
            warmEnd.start();
        }
    }
    Timer {
        id: warmEnd
        interval: 700
        onTriggered: {
            win.warming = false;
            if (!win.open) { win.shown = false; win.list = []; }
        }
    }

    function buildList() {
        const tops = Hyprland.toplevels.values.filter(t => {
            const ws = String(t.workspace?.name ?? "");
            return Dock.isMinimized(t) || !ws.startsWith("special:");
        });
        const rank = t => { const i = mru.indexOf(addr(t)); return i < 0 ? 9999 : i; };
        return tops.slice().sort((a, b) => (Dock.isMinimized(a) - Dock.isMinimized(b)) || (rank(a) - rank(b)));
    }

    function step(d) {
        if (!open) {
            const l = buildList();
            if (l.length === 0) return;
            list = l;
            index = l.length > 1 ? (d >= 0 ? 1 : l.length - 1) : 0;
            mouseArmed = false;
            mouseStart = Qt.point(-1, -1);
            pickScreen();
            hideTimer.stop();
            warmEnd.stop();
            warming = false;
            shown = true;
            open = true;
            return;
        }
        if (list.length > 0) index = (index + d + list.length) % list.length;
    }
    function commit() {
        if (!open) return;
        const t = list[index];
        open = false;
        hideTimer.restart();
        if (!t) return;
        if (Dock.isMinimized(t)) Dock.restore(t);
        else Dock.focusWindow(t);
    }
    function cancel() {
        open = false;
        hideTimer.restart();
    }
    function closeCurrent() {
        const t = list[index];
        if (!t) return;
        Dock.closeWindow(t);
        const next = list.filter((x, i) => i !== index);
        list = next;
        if (list.length === 0) { cancel(); return; }
        index = Math.min(index, list.length - 1);
    }

    Timer { id: hideTimer; interval: Ink.fast + 60; onTriggered: if (!win.open) { win.shown = false; win.list = []; } }

    IpcHandler {
        target: "switcher"
        function next(): void { win.step(1); }
        function prev(): void { win.step(-1); }
        function commit(): void { win.commit(); }
        function cancel(): void { win.cancel(); }
        function state(): string { return JSON.stringify({ open: win.open, shown: win.shown, n: win.list.length, index: win.index, op: strip.opacity, sc: strip.scale, cw: win.cardW, ch: win.cardH, sw: strip.width, rw: row.implicitWidth, w: win.width, h: win.height }); }
    }

    // Click outside: cancel
    MouseArea { id: catcher; anchors.fill: parent; enabled: win.open; onClicked: win.cancel() }
    HoverHandler {
        onPointChanged: {
            const p = point.position;
            if (win.mouseStart.x < 0) { win.mouseStart = p; return; }
            if (Math.abs(p.x - win.mouseStart.x) + Math.abs(p.y - win.mouseStart.y) > 6) win.mouseArmed = true;
        }
    }

    Item {
        id: keys
        focus: true
        Keys.onPressed: ev => {
            if (ev.key === Qt.Key_Tab || ev.key === Qt.Key_Right) win.step(1);
            else if (ev.key === Qt.Key_Backtab || ev.key === Qt.Key_Left) win.step(-1);
            else if (ev.key === Qt.Key_Escape) win.cancel();
            else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter || ev.key === Qt.Key_Space) win.commit();
            else if (ev.key === Qt.Key_Q || ev.key === Qt.Key_Delete) win.closeCurrent();
            ev.accepted = true;
        }
        Keys.onReleased: ev => {
            if (ev.key === Qt.Key_Alt || ev.key === Qt.Key_Meta) win.commit();
        }
    }
    onOpenChanged: if (open) keys.forceActiveFocus()

    // ── the strip ───────────────────────────────────────────────────────
    // from the screen, not the window: a hidden layer surface reports a stale size
    readonly property real screenW: screen?.width ?? 1920
    readonly property int cardW: Math.max(140, Math.min(300, (screenW - 160) / Math.max(1, Math.min(list.length, 6)) - 14))
    readonly property int cardH: Math.round(cardW * 0.62) + 46

    // soft shadow (no layer: a layered item goes stale when the window hides)
    RectangularShadow {
        anchors.fill: strip
        radius: strip.radius
        blur: 48
        offset.y: 14
        color: Qt.rgba(0, 0, 0, 0.45)
        opacity: strip.opacity
        scale: strip.scale
    }

    Rectangle {
        id: strip
        anchors.centerIn: parent
        width: Math.min(win.screenW - 80, row.implicitWidth + 36)
        height: win.cardH + 36
        radius: 30
        color: Ink.glassStrong
        border.width: 1
        border.color: Ink.stroke
        opacity: win.open && win.shown ? 1 : win.warming ? 0.01 : 0
        scale: win.open && win.shown ? 1 : 0.94
        Behavior on opacity { NumberAnimation { duration: Ink.fast; easing.type: Easing.BezierSpline; easing.bezierCurve: Ink.glide } }
        Behavior on scale { NumberAnimation { duration: Ink.medium; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }

        MouseArea { anchors.fill: parent }   // don't cancel on clicks inside

        Flickable {
            id: flick
            anchors.fill: parent
            anchors.margins: 18
            contentWidth: row.implicitWidth
            clip: true
            interactive: contentWidth > width
            // keep the highlighted card in view
            readonly property real want: win.index * (win.cardW + 14)
            onWantChanged: {
                if (want < contentX) contentX = want;
                else if (want + win.cardW > contentX + width) contentX = want + win.cardW - width;
            }
            Behavior on contentX { NumberAnimation { duration: Ink.fast; easing.type: Easing.BezierSpline; easing.bezierCurve: Ink.glide } }

            Row {
                id: row
                spacing: 14
                Repeater {
                    model: win.list
                    Item {
                        id: card
                        required property var modelData
                        required property int index
                        readonly property bool current: index === win.index
                        readonly property bool minimized: Dock.isMinimized(modelData)
                        readonly property string appId: modelData.wayland?.appId ?? modelData.lastIpcObject?.class ?? ""
                        readonly property var entry: DesktopEntries.heuristicLookup(appId)
                        width: win.cardW
                        height: win.cardH

                        Rectangle {
                            anchors.fill: parent
                            radius: 12
                            color: card.current ? Ink.tint(0.14) : hover.hovered && win.mouseArmed ? Ink.tint(0.07) : "transparent"
                            border.width: card.current ? 2 : 0
                            border.color: Ink.accent
                            Behavior on color { ColorAnimation { duration: Ink.fast } }
                        }

                        // live preview
                        ClippingRectangle {
                            id: shot
                            x: 10; y: 10
                            width: parent.width - 20
                            height: parent.height - 56
                            radius: 8
                            color: Ink.tint(0.06)
                            ScreencopyView {
                                anchors.centerIn: parent
                                width: parent.width
                                height: parent.height
                                captureSource: win.shown && !card.minimized ? card.modelData.wayland : null
                                live: card.current
                                constraintSize: Qt.size(parent.width * 1.5, parent.height * 1.5)
                            }
                            // minimized windows have no live buffer: show the icon big
                            AppIcon {
                                anchors.centerIn: parent
                                visible: card.minimized
                                size: Math.min(parent.height * 0.5, 72)
                                glyph: card.entry ? AppGlyph.forEntry(card.entry) : AppGlyph.glyph("", card.appId, "", "")
                                opacity: 0.8
                            }
                            Rectangle {
                                visible: card.minimized
                                anchors { right: parent.right; bottom: parent.bottom; margins: 8 }
                                width: minLabel.implicitWidth + 16; height: 22; radius: 7
                                color: Ink.chip
                                Text { id: minLabel; anchors.centerIn: parent; text: "Minimized"; font.family: Ink.font; font.pixelSize: 11; color: Ink.textDim }
                            }
                        }

                        // icon + title
                        Row {
                            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 12; bottomMargin: 12 }
                            spacing: 8
                            AppIcon {
                                size: 22
                                plain: true
                                anchors.verticalCenter: parent.verticalCenter
                                glyph: card.entry ? AppGlyph.forEntry(card.entry) : AppGlyph.glyph("", card.appId, "", "")
                            }
                            Text {
                                width: parent.width - 30 - (closeBtn.visible ? 26 : 0)
                                anchors.verticalCenter: parent.verticalCenter
                                text: card.modelData.title || card.entry?.name || card.appId
                                elide: Text.ElideRight
                                font.family: Ink.font
                                font.pixelSize: 13
                                font.weight: card.current ? Font.DemiBold : Font.Normal
                                color: card.current ? Ink.text : Ink.textDim
                            }
                        }

                        HoverHandler { id: hover; onPointChanged: if (hovered && win.mouseArmed) win.index = card.index }
                        TapHandler { onTapped: { win.index = card.index; win.commit(); } }

                        // close button on the highlighted card
                        Rectangle {
                            id: closeBtn
                            visible: card.current
                            anchors { right: parent.right; top: parent.top; margins: 16 }
                            width: 26; height: 26; radius: 8
                            color: closeHover.hovered ? Ink.danger : Qt.rgba(0, 0, 0, 0.45)
                            Text { anchors.centerIn: parent; text: "✕"; color: "white"; font.pixelSize: 12 }
                            HoverHandler { id: closeHover }
                            TapHandler { onTapped: win.closeCurrent() }
                        }
                    }
                }
            }
        }
    }

    // hint under the strip
    Text {
        anchors.top: strip.bottom
        anchors.topMargin: 12
        anchors.horizontalCenter: strip.horizontalCenter
        opacity: strip.opacity * 0.85
        text: "Tab / ⇧Tab to move · Q to close · Esc to cancel"
        font.family: Ink.font
        font.pixelSize: 12
        color: "white"
        style: Text.Outline
        styleColor: Qt.rgba(0, 0, 0, 0.35)
    }
}

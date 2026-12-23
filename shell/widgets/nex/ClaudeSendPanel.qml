import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.theme

// The "Send to Claude" picker: what you're sending on top, an optional note,
// then your Claude Code sessions. 1-9 sends to that session, ↑/↓ + Enter to the
// highlighted one (the last one you used starts highlighted), Esc cancels.
GlassCard {
    id: root

    property bool open: false
    width: 560
    height: Math.min(maxHeight, col.implicitHeight + 32)
    property real maxHeight: 700
    radius: Ink.panelRadius

    property int current: 0
    property var picked: []          // "pick" mode: chosen recent files

    readonly property var sessions: ClaudeSend.sessions
    onSessionsChanged: {
        const i = sessions.findIndex(s => s.address === ClaudeSend.lastTarget);
        current = i >= 0 ? i : 0;
    }
    onOpenChanged: {
        if (!open) return;
        note.text = "";
        picked = [];
        current = 0;
        Qt.callLater(() => keys.forceActiveFocus());
    }

    function go(i) {
        const s = sessions[i];
        if (!s) return;
        if (ClaudeSend.kind === "pick") {
            if (picked.length === 0) return;
            ClaudeSend.files = picked;
        }
        ClaudeSend.send(s.address, note.text);
    }
    function togglePick(path) {
        picked = picked.includes(path) ? picked.filter(p => p !== path) : picked.concat([path]);
    }
    function isImage(p) { return /\.(png|jpe?g|webp|gif|bmp)$/i.test(p); }
    function name(p) { return p.split("/").pop(); }

    Item {
        id: keys
        focus: true
        Keys.onPressed: ev => {
            const n = root.sessions.length;
            if (ev.key >= Qt.Key_1 && ev.key <= Qt.Key_9) { root.go(ev.key - Qt.Key_1); }
            else if (ev.key === Qt.Key_Down) root.current = Math.min(n - 1, root.current + 1);
            else if (ev.key === Qt.Key_Up) root.current = Math.max(0, root.current - 1);
            else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) root.go(root.current);
            else if (ev.key === Qt.Key_Escape) ClaudeSend.close();
            else if (ev.key === Qt.Key_Tab) note.forceActiveFocus();
            else return;
            ev.accepted = true;
        }
    }

    ColumnLayout {
        id: col
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16 }
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Rectangle {
                Layout.preferredWidth: 32; Layout.preferredHeight: 32; radius: 6
                color: Ink.accent   // monochrome (was Claude orange)
                LIcon { anchors.centerIn: parent; name: "auto_awesome"; size: 18; color: Ink.textOnAccent; filled: true }
            }
            LText {
                Layout.fillWidth: true
                text: ClaudeSend.kind === "image" ? "Send screenshot to Claude"
                    : ClaudeSend.kind === "text" ? "Send text to Claude"
                    : ClaudeSend.kind === "pick" ? "Send files to Claude"
                    : "Send " + (ClaudeSend.files.length === 1 ? "file" : ClaudeSend.files.length + " files") + " to Claude"
                font.pixelSize: 17
                font.weight: Font.DemiBold
            }
        }

        // ── what is being sent ──────────────────────────────────────────
        ClippingRectangle {
            visible: ClaudeSend.kind === "image"
            Layout.fillWidth: true
            Layout.preferredHeight: visible ? Math.min(220, shotImg.implicitHeight > 0 ? width * shotImg.implicitHeight / shotImg.implicitWidth : 160) : 0
            radius: 8
            color: Ink.tint(0.06)
            Image {
                id: shotImg
                anchors.fill: parent
                source: ClaudeSend.kind === "image" && ClaudeSend.files.length > 0 ? "file://" + ClaudeSend.files[0] : ""
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                cache: false
            }
        }

        Rectangle {
            visible: ClaudeSend.kind === "text"
            Layout.fillWidth: true
            Layout.preferredHeight: visible ? Math.min(140, snippet.implicitHeight + 22) : 0
            radius: 8
            color: Ink.panel
            border.width: 1
            border.color: Ink.stroke
            LText {
                id: snippet
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 11 }
                text: ClaudeSend.text
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                maximumLineCount: 5
                font.pixelSize: 12
                color: Ink.textDim
            }
        }

        Flow {
            visible: ClaudeSend.kind === "files"
            Layout.fillWidth: true
            spacing: 6
            Repeater {
                model: ClaudeSend.kind === "files" ? ClaudeSend.files : []
                Rectangle {
                    required property string modelData
                    height: 30
                    width: Math.min(300, fmetrics.advanceWidth + 46)
                    TextMetrics { id: fmetrics; text: root.name(modelData); font.family: Ink.font; font.pixelSize: 12 }
                    radius: 8
                    color: Ink.chip
                    LIcon { id: ficon; anchors.left: parent.left; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter; name: root.isImage(modelData) ? "image" : "draft"; size: 15; color: Ink.textDim }
                    LText { id: fname; anchors.left: ficon.right; anchors.leftMargin: 6; anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: root.name(modelData); font.pixelSize: 12; elide: Text.ElideMiddle }
                }
            }
        }

        // pick mode: recent files and screenshots, tick the ones to send
        ColumnLayout {
            visible: ClaudeSend.kind === "pick"
            Layout.fillWidth: true
            spacing: 2
            LText { text: "Recent files: pick one or more"; font.pixelSize: 12; color: Ink.textDim }
            Repeater {
                model: ClaudeSend.kind === "pick" ? ClaudeSend.recent : []
                Rectangle {
                    id: rf
                    required property var modelData
                    readonly property bool on: root.picked.includes(modelData.path)
                    Layout.fillWidth: true
                    height: 36
                    radius: 6
                    color: on ? Qt.alpha(Ink.accent, 0.18) : rfHover.hovered ? Ink.glassHover : "transparent"
                    Row {
                        anchors.left: parent.left; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter
                        spacing: 10
                        LIcon { name: rf.on ? "check_box" : "check_box_outline_blank"; size: 18; color: rf.on ? Ink.accent : Ink.textFaint; filled: rf.on }
                        LIcon { name: root.isImage(rf.modelData.path) ? "image" : "draft"; size: 17; color: Ink.textDim }
                        LText { width: root.width - 120; text: root.name(rf.modelData.path); font.pixelSize: 13; elide: Text.ElideMiddle }
                    }
                    HoverHandler { id: rfHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: root.togglePick(rf.modelData.path) }
                }
            }
        }

        // optional note typed after the paste
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 40
            radius: 7
            color: Ink.field
            border.width: note.activeFocus ? 1 : 0
            border.color: Ink.accent
            TextInput {
                id: note
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 12; rightMargin: 12 }
                color: Ink.text
                font.family: Ink.font
                font.pixelSize: 14
                selectionColor: Ink.accent
                clip: true
                LText { visible: note.text === ""; text: "Add a message (optional) — Tab"; color: Ink.textFaint; font.pixelSize: 14; anchors.verticalCenter: parent.verticalCenter }
                Keys.onPressed: ev => {
                    if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) { root.go(root.current); ev.accepted = true; }
                    else if (ev.key === Qt.Key_Escape) { ClaudeSend.close(); ev.accepted = true; }
                    else if (ev.key === Qt.Key_Down || ev.key === Qt.Key_Up || ev.key === Qt.Key_Tab) { keys.forceActiveFocus(); ev.accepted = true; }
                }
            }
        }

        // ── sessions ────────────────────────────────────────────────────
        LText { text: "To which session?"; font.pixelSize: 12; font.weight: Font.DemiBold; color: Ink.textDim }

        LText {
            visible: root.sessions.length === 0
            Layout.fillWidth: true
            text: "No Claude Code session is open. Start `claude` in a terminal first."
            wrapMode: Text.Wrap
            color: Ink.textFaint
            font.pixelSize: 13
        }

        Repeater {
            model: root.sessions
            Rectangle {
                id: srow
                required property var modelData
                required property int index
                readonly property bool sel: index === root.current
                Layout.fillWidth: true
                height: 54
                radius: 8
                color: sel ? Ink.tint(0.13) : sHover.hovered ? Ink.tint(0.07) : Ink.panel
                border.width: sel ? 1 : 0
                border.color: Ink.accent
                Behavior on color { ColorAnimation { duration: Ink.fast } }

                Rectangle {
                    id: num
                    anchors.left: parent.left; anchors.leftMargin: 12; anchors.verticalCenter: parent.verticalCenter
                    width: 26; height: 26; radius: 8
                    color: srow.sel ? Ink.accent : Ink.chip
                    LText { anchors.centerIn: parent; text: srow.index < 9 ? srow.index + 1 : "·"; font.pixelSize: 12; font.weight: Font.DemiBold; color: srow.sel ? "white" : Ink.text }
                }
                Column {
                    anchors.left: num.right; anchors.leftMargin: 12
                    anchors.right: wsChip.left; anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    LText { width: parent.width; text: srow.modelData.project || "~"; font.pixelSize: 14; font.weight: Font.DemiBold }
                    LText { width: parent.width; text: srow.modelData.title; font.pixelSize: 11; color: Ink.textFaint }
                }
                Rectangle {
                    id: wsChip
                    anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
                    height: 22; width: wsText.implicitWidth + 16; radius: 7
                    color: Ink.chip
                    LText { id: wsText; anchors.centerIn: parent; text: srow.modelData.address === ClaudeSend.lastTarget ? "last used" : "desktop " + srow.modelData.workspace; font.pixelSize: 10; color: Ink.textDim }
                }
                HoverHandler { id: sHover; cursorShape: Qt.PointingHandCursor; onHoveredChanged: if (hovered) root.current = srow.index }
                TapHandler { onTapped: root.go(srow.index) }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 2
            Row {
                spacing: 8
                LIcon { name: ClaudeSend.submit ? "check_box" : "check_box_outline_blank"; size: 18; color: ClaudeSend.submit ? Ink.accent : Ink.textFaint; filled: ClaudeSend.submit; anchors.verticalCenter: parent.verticalCenter }
                LText { text: "Send right away (press Enter in Claude)"; font.pixelSize: 12; color: Ink.textDim; anchors.verticalCenter: parent.verticalCenter }
                TapHandler { onTapped: ClaudeSend.submit = !ClaudeSend.submit }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
            }
            Item { Layout.fillWidth: true }
            LText { text: "1-9 · ↑↓ Enter · Esc"; font.pixelSize: 11; color: Ink.textFaint }
        }
    }
}

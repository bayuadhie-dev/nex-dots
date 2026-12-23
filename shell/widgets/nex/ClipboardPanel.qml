import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.services
import qs.theme

// Clipboard history (SUPER+V, like Windows 11): everything you copied, newest
// first, text and images. Type to search, ↑/↓ + Enter or click to paste it into
// the window you were in, Delete to forget one, "Clear all" to wipe.
GlassCard {
    id: root

    property bool open: false
    signal done()

    width: 420
    height: 540
    radius: Ink.panelRadius

    property int current: 0
    readonly property string cacheDir: Quickshell.cacheDir + "/clip-thumbs"
    readonly property var items: {
        const q = search.text.trim().toLowerCase();
        const list = Clipboard.entries;
        if (q === "") return list;
        return list.filter(e => !e.isImage && e.preview.toLowerCase().includes(q));
    }

    onOpenChanged: {
        if (!open) return;
        Clipboard.refresh();
        search.text = "";
        current = 0;
        list.positionViewAtBeginning();
        Qt.callLater(() => search.forceActiveFocus());
        thumbs.running = true;
    }

    // decode image entries to small files once, for the thumbnails
    Process {
        id: thumbs
        command: ["sh", "-c", "mkdir -p \"$1\"; cliphist list | grep -E '^[0-9]+\t\\[\\[ binary data' | head -20 | cut -f1 | while read id; do [ -s \"$1/$id.img\" ] || cliphist decode \"$id\" > \"$1/$id.img\"; done", "sh", root.cacheDir]
        onExited: root.thumbRev++
    }
    property int thumbRev: 0

    // Copy, close, then paste into whatever had focus before
    function paste(entry) {
        if (!entry) return;
        Clipboard.copy(entry.id);
        root.done();
        pasteTimer.restart();
    }
    Timer {
        id: pasteTimer
        interval: 260
        // terminals paste with Ctrl+Shift+V, everything else Ctrl+V (ydotool: wtype drops first keys)
        onTriggered: Quickshell.execDetached(["sh", "-c",
            'export YDOTOOL_SOCKET="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/.ydotool_socket"; '
            + 'c=$(hyprctl activewindow -j | grep -o \'"class": "[^"]*"\' | cut -d\'"\' -f4); '
            + 'case "$c" in kitty|*ghostty*|Alacritty|foot|*terminal*|*Terminal*) ydotool key 29:1 42:1 47:1 47:0 42:0 29:0;; '
            + '*) ydotool key 29:1 47:1 47:0 29:0;; esac >/dev/null'])
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            LText { text: "Clipboard"; font.pixelSize: 18; font.weight: Font.DemiBold; Layout.fillWidth: true }
            Rectangle {
                visible: Clipboard.entries.length > 0
                Layout.preferredHeight: 30
                Layout.preferredWidth: clearText.implicitWidth + 22
                radius: 8
                color: clearHover.hovered ? Ink.tint(0.14) : Ink.chip
                LText { id: clearText; anchors.centerIn: parent; text: "Clear all"; font.pixelSize: 12 }
                HoverHandler { id: clearHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: Clipboard.wipeAll() }
            }
        }

        // search
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 40
            radius: 7
            color: Ink.field
            LIcon { id: sIcon; anchors.left: parent.left; anchors.leftMargin: 12; anchors.verticalCenter: parent.verticalCenter; name: "search"; size: 18; color: Ink.textDim }
            TextInput {
                id: search
                anchors.left: sIcon.right
                anchors.leftMargin: 8
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                color: Ink.text
                font.family: Ink.font
                font.pixelSize: 14
                selectionColor: Ink.accent
                clip: true
                onTextChanged: root.current = 0
                LText {
                    visible: search.text === ""
                    text: "Search what you copied"
                    color: Ink.textFaint
                    font.pixelSize: 14
                    anchors.verticalCenter: parent.verticalCenter
                }
                Keys.onPressed: ev => {
                    if (ev.key === Qt.Key_Down) { root.current = Math.min(root.items.length - 1, root.current + 1); list.positionViewAtIndex(root.current, ListView.Contain); ev.accepted = true; }
                    else if (ev.key === Qt.Key_Up) { root.current = Math.max(0, root.current - 1); list.positionViewAtIndex(root.current, ListView.Contain); ev.accepted = true; }
                    else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) { root.paste(root.items[root.current]); ev.accepted = true; }
                    else if (ev.key === Qt.Key_Delete && search.text === "") { const e = root.items[root.current]; if (e) Clipboard.remove(e.id); ev.accepted = true; }
                    else if (ev.key === Qt.Key_Escape) { root.done(); ev.accepted = true; }
                }
            }
        }

        ListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 8
            model: root.items
            boundsBehavior: Flickable.StopAtBounds

            LText {
                anchors.centerIn: parent
                visible: list.count === 0
                text: Clipboard.entries.length === 0 ? "Nothing copied yet" : "No match"
                color: Ink.textFaint
            }

            delegate: Rectangle {
                id: item
                required property var modelData
                required property int index
                readonly property bool sel: index === root.current
                width: list.width
                height: modelData.isImage ? 120 : Math.min(96, Math.max(48, label.implicitHeight + 24))
                radius: 8
                color: sel ? Ink.tint(0.13) : hover.hovered ? Ink.tint(0.07) : Ink.panel
                border.width: sel ? 1 : 0
                border.color: Ink.accent
                Behavior on color { ColorAnimation { duration: Ink.fast } }

                LText {
                    id: label
                    visible: !item.modelData.isImage
                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 14; rightMargin: 40 }
                    text: item.modelData.preview
                    wrapMode: Text.Wrap
                    maximumLineCount: 3
                    font.pixelSize: 13
                    textFormat: Text.PlainText
                }
                ClippingRectangle {
                    visible: item.modelData.isImage
                    anchors { left: parent.left; top: parent.top; bottom: parent.bottom; margins: 10 }
                    width: Math.min(parent.width - 60, img.implicitWidth > 0 ? (height * img.implicitWidth / img.implicitHeight) : 160)
                    radius: 8
                    color: Ink.tint(0.06)
                    Image {
                        id: img
                        anchors.fill: parent
                        source: item.modelData.isImage ? "file://" + root.cacheDir + "/" + item.modelData.id + ".img?" + root.thumbRev : ""
                        fillMode: Image.PreserveAspectFit
                        sourceSize.height: 200
                        asynchronous: true
                        cache: false
                    }
                    LIcon { anchors.centerIn: parent; visible: img.status !== Image.Ready; name: "image"; size: 28; color: Ink.textFaint }
                }

                Rectangle {
                    anchors { right: parent.right; top: parent.top; margins: 8 }
                    visible: hover.hovered || item.sel
                    width: 26; height: 26; radius: 8
                    color: delHover.hovered ? Ink.danger : "transparent"
                    LIcon { anchors.centerIn: parent; name: "delete"; size: 16; color: delHover.hovered ? "white" : Ink.textDim }
                    HoverHandler { id: delHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: Clipboard.remove(item.modelData.id) }
                }

                HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor; onHoveredChanged: if (hovered) root.current = item.index }
                TapHandler { onTapped: root.paste(item.modelData) }
            }
        }

        LText {
            Layout.alignment: Qt.AlignHCenter
            text: "Enter or click to paste · Del to remove · Esc to close"
            font.pixelSize: 11
            color: Ink.textFaint
        }
    }
}

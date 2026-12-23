import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.services
import qs.theme

// Notification Center: everything you missed, grouped by app, newest first.
// Click a notification to jump to its app, ✕ to dismiss one (or a whole app),
// "Clear all", and Do Not Disturb right in the header. Opens from the bell in
// the taskbar or SUPER+N (the `missed` IPC).
GlassCard {
    id: root

    width: 400
    // Capped and estimated from the rows (not the live content height, which a
    // lazy list only guesses and which would resize the window while scrolling)
    height: Math.min(maxHeight, 660, header.height + 36 + 12 + (rows.length === 0 ? 170 : estimate))
    property real maxHeight: 640

    // Dot-pixel layout: one flat list, newest first, no per-app cards. Each row says
    // APP · TIME in mono, then the title and the text, with a hairline between rows.
    // (A ListView builds only the rows on screen: 60 at once made opening hitch.)
    readonly property var rows: {
        const out = [];
        for (const a of Notifications.missedApps)
            for (const it of a.items) out.push({ kind: "item", app: a, item: it });
        out.sort((x, y) => y.item.time - x.item.time);
        return out;
    }
    readonly property real estimate: rows.length * 80
    radius: Ink.panelRadius

    // "image://icon//tmp/x.png" (a file path wrapped as an icon) shows a magenta
    // placeholder once the file is gone: load it as a plain file so a missing
    // one fails and the app icon shows instead.
    function picture(img) {
        if (!img) return "";
        // an app icon sent as the "image" (kitty, Chrome's icon.png…): draw the line glyph instead
        if (img.startsWith("image://icon") || img.includes("/icons/") || /icon[^/]*\.(png|svg)$/i.test(img)) return "";
        return img;
    }

    // The app's own icon from its desktop entry (appIcon may be a vanished /tmp file)
    function appIcon(data) {
        const fromPath = (data.appIcon || "").startsWith("/") || (data.appIcon || "").startsWith("file:");
        if (data.appIcon && !fromPath) return Notifications.iconFor(data);
        const e = DesktopEntries.heuristicLookup(data.desktopEntry || data.appName);
        return Quickshell.iconPath(e?.icon ?? (data.desktopEntry || data.appName || ""), "dialog-information");
    }

    function appGlyph(data) {
        const e = DesktopEntries.heuristicLookup(data.desktopEntry || data.appName);
        return e ? AppGlyph.forEntry(e) : AppGlyph.glyph(data.appIcon || "", data.desktopEntry || "", data.appName || "", "");
    }

    function ago(t) {
        const s = Math.max(0, (Time.now.getTime() - t) / 1000);
        if (s < 60) return "now";
        if (s < 3600) return Math.floor(s / 60) + " min";
        if (s < 86400) return Math.floor(s / 3600) + " h";
        const d = Math.floor(s / 86400);
        return d === 1 ? "yesterday" : d + " days";
    }

    // ── header ──────────────────────────────────────────────────────────
    Item {
        id: header
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 18 }
        height: 40

        DotText {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: "NOTIFS"
            font.pixelSize: 22
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            // Do Not Disturb pill
            Rectangle {
                height: 32
                width: dndRow.implicitWidth + 22
                radius: 8
                color: Dnd.enabled ? Ink.accent : dndHover.hovered ? Ink.tint(0.14) : Ink.chip
                Behavior on color { ColorAnimation { duration: Ink.fast } }
                Row {
                    id: dndRow
                    anchors.centerIn: parent
                    spacing: 6
                    LIcon { name: "do_not_disturb_on"; size: 16; filled: Dnd.enabled; color: Dnd.enabled ? Ink.textOnAccent : Ink.text; anchors.verticalCenter: parent.verticalCenter }
                    LLabel { text: "Silent"; font.pixelSize: 10; color: Dnd.enabled ? Ink.textOnAccent : Ink.text; anchors.verticalCenter: parent.verticalCenter }
                }
                HoverHandler { id: dndHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: Dnd.toggle() }
            }

            Rectangle {
                visible: Notifications.missedCount > 0
                height: 32
                width: clearText.implicitWidth + 22
                radius: 8
                color: clearHover.hovered ? Ink.tint(0.14) : Ink.chip
                LLabel { id: clearText; anchors.centerIn: parent; text: "Clear"; font.pixelSize: 10; color: Ink.text }
                HoverHandler { id: clearHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: Notifications.clearMissed() }
            }
        }
    }

    // ── list ────────────────────────────────────────────────────────────
    // empty state
    Item {
        visible: root.rows.length === 0
        anchors { left: parent.left; right: parent.right; top: header.bottom; topMargin: 8 }
        height: 170
        Column {
            anchors.centerIn: parent
            spacing: 10
            LIcon { anchors.horizontalCenter: parent.horizontalCenter; name: Dnd.enabled ? "do_not_disturb_on" : "notifications"; size: 40; color: Ink.textFaint }
            LText { anchors.horizontalCenter: parent.horizontalCenter; text: "You're all caught up"; color: Ink.textDim; font.pixelSize: 14 }
            LText {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: Dnd.enabled
                text: "Do not disturb is on: new notifications wait here quietly"
                color: Ink.textFaint
                font.pixelSize: 11
            }
        }
    }

    ListView {
        id: list
        anchors { left: parent.left; right: parent.right; top: header.bottom; bottom: parent.bottom; margins: 12; topMargin: 8 }
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        cacheBuffer: 200
        reuseItems: true
        model: root.rows
        delegate: Loader {
            required property var modelData
            width: list.width
            sourceComponent: itemRow
        }
    }

    Component {
        id: itemRow
        Item {
            id: slot
            readonly property var row: parent ? parent.modelData : null
            readonly property var appData: row ? row.app : null
            readonly property var g: row ? row.item : null
            width: parent ? parent.width : 0
            height: card.height + 1

            // hairline under every row
            Rectangle {
                anchors.bottom: parent.bottom
                x: 8; width: parent.width - 16; height: 1
                color: Ink.stroke
            }

            Rectangle {
                id: card
                width: parent.width
                height: Math.max(60, content.implicitHeight + 26)
                radius: 8
                color: cardHover.hovered ? Ink.tint(0.05) : "transparent"
                Behavior on color { ColorAnimation { duration: Ink.fast } }

                // swipe right to dismiss
                property real swipe: 0
                transform: Translate { x: card.swipe }
                opacity: 1 - Math.min(1, Math.abs(card.swipe) / 260)

                RowLayout {
                    id: content
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
                    spacing: 12

                    ClippingRectangle {
                        Layout.preferredWidth: 32
                        Layout.preferredHeight: 32
                        Layout.alignment: Qt.AlignTop
                        Layout.topMargin: 2
                        radius: 6
                        color: Ink.tint(0.08)
                        Image {
                            id: pic
                            anchors.fill: parent
                            source: slot.g ? root.picture(slot.g.data.image) : ""
                            sourceSize: Qt.size(80, 80)
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            visible: status === Image.Ready
                        }
                        AppIcon {
                            anchors.centerIn: parent
                            visible: !pic.visible
                            size: 20
                            plain: true
                            glyph: slot.g ? root.appGlyph(slot.g.data) : "apps"
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 3
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.rightMargin: 22
                            spacing: 8
                            LLabel {
                                Layout.fillWidth: true
                                text: slot.g ? slot.appData.name + "  ·  " + root.ago(slot.g.time) : ""
                                elide: Text.ElideRight
                                font.pixelSize: 10
                            }
                            Rectangle {
                                visible: slot.g && slot.g.count > 1
                                Layout.preferredHeight: 18
                                Layout.preferredWidth: Math.max(18, countText.implicitWidth + 10)
                                radius: 6
                                color: Ink.accent
                                LText { id: countText; anchors.centerIn: parent; text: slot.g ? slot.g.count : ""; font.pixelSize: 10; color: Ink.textOnAccent }
                            }
                        }
                        LText {
                            Layout.fillWidth: true
                            text: slot.g ? (slot.g.summary || slot.appData.name) : ""
                            elide: Text.ElideRight
                            font.pixelSize: 14
                            font.weight: Font.Medium
                        }
                        LText {
                            Layout.fillWidth: true
                            visible: text !== ""
                            text: slot.g ? (slot.g.data.body || "").replace(/<[^>]*>/g, "") : ""
                            wrapMode: Text.Wrap
                            maximumLineCount: 3
                            elide: Text.ElideRight
                            font.pixelSize: 12
                            color: Ink.textDim
                        }
                    }
                }

                // dismiss button on hover
                Rectangle {
                    visible: cardHover.hovered
                    anchors { right: parent.right; top: parent.top; margins: 8 }
                    width: 22; height: 22; radius: 6
                    color: xHover.hovered ? Ink.danger : Ink.tint(0.10)
                    LIcon { anchors.centerIn: parent; name: "close"; size: 13; color: xHover.hovered ? "white" : Ink.text }
                    HoverHandler { id: xHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: Notifications.forget(slot.g) }
                }

                HoverHandler { id: cardHover; cursorShape: Qt.PointingHandCursor }
                TapHandler {
                    onTapped: { GlobalStates.galaxyOpen = false; Notifications.openMissed(slot.g); }
                }
                DragHandler {
                    target: null
                    xAxis.enabled: true
                    yAxis.enabled: false
                    onTranslationChanged: card.swipe = Math.max(0, translation.x)
                    onActiveChanged: {
                        if (active) return;
                        if (card.swipe > 120) Notifications.forget(slot.g);
                        else swipeBack.start();
                    }
                }
                NumberAnimation { id: swipeBack; target: card; property: "swipe"; to: 0; duration: Ink.medium; easing.type: Easing.OutBack }
            }
        }
    }
}

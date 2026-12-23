import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.services
import qs.theme

// Versus (SUPER+D): the older copy on the left, the newest on the right. Text: changed words
// struck out / inverted. Pictures: a divider that follows the mouse, changed areas framed.
PanelWindow {
    id: win

    readonly property bool open: Versus.open
    readonly property var d: Versus.result
    readonly property string kind: Versus.twice ? "twice" : (d?.kind ?? "")
    property bool shown: false
    property bool frames: true
    property real split: 0.5
    property var targetScreen: Quickshell.screens[0]

    screen: targetScreen
    visible: true
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    mask: Region { item: win.shown ? root : null }
    WlrLayershell.namespace: "quickshell:nex-versus"
    WlrLayershell.layer: WlrLayer.Overlay
    // takes the keyboard when it opens, then lets go of the exclusive hold: windows on the other
    // monitor can be focused meanwhile, a click on this panel brings the keys back
    WlrLayershell.keyboardFocus: !open ? WlrKeyboardFocus.None : keysHold.running ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand
    Timer { id: keysHold; interval: 600; running: win.open }

    onOpenChanged: {
        if (open) {
            const sc = Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0];
            if (sc !== targetScreen) targetScreen = sc;
            split = 0.5;
            frames = true;
            shown = true;
            keys.forceActiveFocus();
        } else hideTimer.restart();
    }
    Timer { id: hideTimer; interval: Ink.medium + 60; onTriggered: if (!win.open) win.shown = false }

    function plural(n, one, many) { return n + " " + (n === 1 ? one : many); }
    readonly property string summary: {
        if (kind === "twice") return "";
        if (kind === "text") {
            const p = [];
            if (d.changed) p.push(plural(d.changed, "line changed", "lines changed"));
            if (d.added) p.push(d.added + " added");
            if (d.removed) p.push(d.removed + " removed");
            return (p.length ? p.join(", ") : "No difference") + (d.cut ? ". Very long, only the first part is compared" : "");
        }
        if (kind === "picture") {
            const s = d.share * 100;
            const size = d.sa[0] !== d.sb[0] || d.sa[1] !== d.sb[1] ? ". Sizes differ: " + d.sa.join(" x ") + " and " + d.sb.join(" x ") : "";
            return (d.areas ? plural(d.areas, "area", "areas") + " changed, " + (s < 0.1 ? "under 0.1" : s.toFixed(1)) + "% of the picture" : "No difference") + size;
        }
        return "";
    }
    function html(parts, older) {
        const mark = older ? "color:" + Ink.textDim + ";text-decoration:line-through" : "color:" + Ink.textInverse + ";background-color:" + Ink.text;
        return '<span style="white-space:pre-wrap">' + parts.map(p => {
            const t = p[1].replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
            return p[0] ? '<span style="' + mark + '">' + t + '</span>' : t;
        }).join("") + '</span>';
    }

    Item {
        id: keys
        focus: true
        Keys.onPressed: ev => {
            if (ev.key === Qt.Key_Escape) Versus.open = false;
            else if (ev.key === Qt.Key_Left) Versus.step(1);
            else if (ev.key === Qt.Key_Right) Versus.step(-1);
            else if (ev.key === Qt.Key_Down) list.go(80);
            else if (ev.key === Qt.Key_Up) list.go(-80);
            else if (ev.key === Qt.Key_PageDown) list.go(list.height * 0.9);
            else if (ev.key === Qt.Key_PageUp) list.go(-list.height * 0.9);
            else if (ev.key === Qt.Key_M) win.frames = !win.frames;
            else if (ev.key === Qt.Key_C) Versus.copyPatch();
            else return;
            ev.accepted = true;
        }
    }

    component No: Text { width: 44; y: 3; horizontalAlignment: Text.AlignRight; font.family: Ink.mono; font.pixelSize: 11; color: Ink.textFaint }
    component Side: Text { y: 2; textFormat: Text.RichText; wrapMode: Text.WrapAtWordBoundaryOrAnywhere; font.family: Ink.mono; font.pixelSize: 14; color: Ink.text }

    component Chip: Rectangle {
        id: chip
        property alias label: cl.text
        property bool on: false
        property bool usable: true
        signal hit()
        width: cl.implicitWidth + 28; height: 34; radius: Ink.pillRadius
        opacity: usable ? 1 : 0.35
        color: on ? Ink.text : cm.containsMouse ? Ink.cardHover : "transparent"
        border.width: 1; border.color: on ? Ink.text : Ink.strokeStrong
        LLabel { id: cl; anchors.centerIn: parent; color: chip.on ? Ink.textInverse : Ink.text }
        MouseArea { id: cm; anchors.fill: parent; enabled: chip.usable; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: chip.hit() }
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
            DotGrid { anchors.fill: parent; step: 14 }
            MouseArea { anchors.fill: parent; onClicked: Versus.open = false }
        }

        DotText { id: title; x: 48; y: 38; text: "VERSUS"; font.pixelSize: 44 }
        LText {
            anchors { left: title.right; leftMargin: 28; right: tools.left; rightMargin: 20; verticalCenter: title.verticalCenter }
            text: win.summary
            font.pixelSize: Ink.large
        }
        Row {
            id: tools
            anchors { right: parent.right; rightMargin: 48; verticalCenter: title.verticalCenter }
            spacing: 8
            Chip { visible: win.kind === "picture"; label: "Mark changes"; on: win.frames; onHit: win.frames = !win.frames }
            Chip { visible: win.kind === "text"; label: Versus.copied ? "Copied" : "Copy difference"; usable: !Versus.copied; onHit: Versus.copyPatch() }
            Chip { visible: (win.d?.most ?? 0) > 1; label: "Older"; usable: Versus.back < (win.d?.most ?? 0); onHit: Versus.step(1) }
            Chip { visible: (win.d?.most ?? 0) > 1; label: "Newer"; usable: Versus.back > 1 || (Versus.passed && Versus.repeated); onHit: Versus.step(-1) }
        }

        Item {
            id: body
            anchors { fill: parent; leftMargin: 48; rightMargin: 48; topMargin: 146; bottomMargin: 74 }

            LLabel { id: ha; y: -28; x: 2; text: Versus.files.length ? "Before" : Versus.back === 1 ? "Copied before" : Versus.back + " copies back"; visible: win.kind === "text" || win.kind === "picture" }
            LLabel { y: -28; x: win.kind === "text" ? body.width / 2 + 12 : body.width - implicitWidth - 2; text: Versus.files.length ? "After" : "Copied last"; visible: ha.visible }

            Column {
                anchors.centerIn: parent
                spacing: 10
                visible: win.kind === "none" || win.kind === "twice"
                DotText { anchors.horizontalCenter: parent.horizontalCenter; font.pixelSize: 64; text: win.kind === "twice" ? "IDENTICAL" : "NOTHING YET" }
                LText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    color: Ink.textDim
                    text: win.kind === "twice" ? "The last two copies are exactly the same. Left arrow compares with an older one." : (win.d?.why ?? "")
                }
            }

            Rectangle {
                anchors.fill: parent
                visible: win.kind === "text"
                radius: Ink.cardRadius
                color: Ink.dark ? "#0b0b0b" : "#fafaf9"
                border.width: 1; border.color: Ink.stroke
                Rectangle { x: parent.width / 2; width: 1; height: parent.height; color: Ink.stroke }
                ListView {
                    id: list
                    function go(px) { contentY = Math.max(originY, Math.min(originY + Math.max(0, contentHeight - height), contentY + px)); }
                    anchors { fill: parent; margins: 12 }
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: win.kind === "text" ? win.d.rows : []
                    delegate: Item {
                        id: row
                        required property var modelData
                        readonly property bool gap: modelData.k === "gap"
                        width: list.width
                        height: gap ? 38 : Math.max(24, ta.implicitHeight + 4, tb.implicitHeight + 4)
                        LLabel { visible: row.gap; anchors.centerIn: parent; color: Ink.textFaint; text: row.gap ? win.plural(row.modelData.n, "same line", "same lines") : "" }
                        Rectangle { visible: row.modelData.k === "diff"; anchors.fill: parent; radius: 3; color: Ink.tint(0.06) }
                        No { visible: !row.gap; text: row.modelData.la || "" }
                        Side { id: ta; x: 58; width: list.width / 2 - 76; text: row.gap ? "" : win.html(row.modelData.a, true) }
                        No { visible: !row.gap; x: list.width / 2 + 4; text: row.modelData.lb || "" }
                        Side { id: tb; x: list.width / 2 + 62; width: list.width / 2 - 76; text: row.gap ? "" : win.html(row.modelData.b, false) }
                    }
                }
            }

            Item {
                id: pic
                visible: win.kind === "picture"
                readonly property real k: visible ? Math.min(body.width / win.d.w, body.height / win.d.h, 3) : 1
                width: visible ? win.d.w * k : 0
                height: visible ? win.d.h * k : 0
                anchors.centerIn: parent

                Rectangle { anchors.fill: parent; color: Ink.dark ? "#0b0b0b" : "#fafaf9" }
                Image { source: pic.visible ? "file://" + win.d.pb : ""; width: pic.visible ? win.d.sb[0] * pic.k : 0; height: pic.visible ? win.d.sb[1] * pic.k : 0; asynchronous: true; cache: false; smooth: pic.k < 1 }
                Item {
                    width: pic.width * win.split
                    height: pic.height
                    clip: true
                    Rectangle { anchors.fill: parent; color: Ink.dark ? "#0b0b0b" : "#fafaf9" }
                    Image { source: pic.visible ? "file://" + win.d.pa : ""; width: pic.visible ? win.d.sa[0] * pic.k : 0; height: pic.visible ? win.d.sa[1] * pic.k : 0; asynchronous: true; cache: false; smooth: pic.k < 1 }
                }
                Repeater {
                    model: pic.visible && win.frames ? win.d.boxes : []
                    // white inside black: seen on any picture
                    Rectangle {
                        required property var modelData
                        x: modelData[0] * pic.k - 3; y: modelData[1] * pic.k - 3
                        width: modelData[2] * pic.k + 6; height: modelData[3] * pic.k + 6
                        color: "transparent"; radius: 4
                        border.width: 3; border.color: "#000000"
                        Rectangle { anchors { fill: parent; margins: 1 } color: "transparent"; radius: 3; border.width: 1; border.color: "#ffffff" }
                    }
                }
                Rectangle {
                    x: pic.width * win.split - 2; width: 4; height: pic.height; color: "#000000"
                    Rectangle { x: 1; width: 2; height: parent.height; color: "#ffffff" }
                    Rectangle {
                        anchors.centerIn: parent; width: 36; height: 36; radius: 18; color: "#ffffff"; border.width: 1; border.color: "#000000"
                        LIcon { anchors.centerIn: parent; name: "swap_horiz"; size: 20; color: "#0a0a0a" }
                    }
                }
                Rectangle { anchors.fill: parent; color: "transparent"; border.width: 1; border.color: Ink.strokeStrong }
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.SplitHCursor
                    onPositionChanged: ev => win.split = Math.max(0, Math.min(1, ev.x / width))
                }
            }
        }

        LLabel {
            anchors { bottom: parent.bottom; bottomMargin: 34; horizontalCenter: parent.horizontalCenter }
            color: Ink.textFaint
            text: (win.kind === "picture" ? "Move the mouse to slide   M marks   " : win.kind === "text" ? "Up Down scroll   C copy difference   " : "") + ((win.d?.most ?? 0) > 1 ? "Left Right older newer   " : "") + "Esc close"
        }
    }
}

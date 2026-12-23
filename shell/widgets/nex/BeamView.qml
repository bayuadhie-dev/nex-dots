import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.services
import qs.theme

// Beam (SUPER+B): the code to scan on the left; what the phone gets and what it sent on the
// right. State and server: services/Beam.qml.
PanelWindow {
    id: win

    readonly property bool open: Beam.open
    property bool shown: false
    property int pick: 0
    readonly property var net: Beam.nets[Math.min(pick, Beam.nets.length - 1)] ?? null
    property bool slow: false          // nobody came: probably the firewall
    property var targetScreen: Quickshell.screens[0]

    screen: targetScreen
    visible: true
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    mask: Region { item: win.shown ? root : null }
    WlrLayershell.namespace: "quickshell:nex-beam"
    WlrLayershell.layer: WlrLayer.Overlay
    // takes the keyboard when it opens, then lets go of the exclusive hold: windows on the other
    // monitor can be focused meanwhile, a click on this panel brings the keys back
    WlrLayershell.keyboardFocus: !open ? WlrKeyboardFocus.None : keysHold.running ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand
    Timer { id: keysHold; interval: 600; running: win.open }

    onOpenChanged: {
        if (open) {
            const sc = Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0];
            if (sc !== targetScreen) targetScreen = sc;
            slow = false;
            shown = true;
            keys.forceActiveFocus();
        } else hideTimer.restart();
    }
    Timer { id: hideTimer; interval: Ink.medium + 60; onTriggered: if (!win.open) win.shown = false }
    Timer { interval: 25000; running: win.open && !Beam.visited; onTriggered: win.slow = true }

    Item {
        id: keys
        focus: true
        Keys.onPressed: ev => {
            if (ev.key === Qt.Key_Escape) Beam.open = false;
            else if (ev.key === Qt.Key_Tab && Beam.nets.length > 1) win.pick = (Math.min(win.pick, Beam.nets.length - 1) + 1) % Beam.nets.length;
            else return;
            ev.accepted = true;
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
            color: Qt.rgba(0, 0, 0, 0.55)
            MouseArea { anchors.fill: parent; onClicked: Beam.open = false }
        }

        Rectangle {
            anchors.centerIn: parent
            width: 980; height: 520
            radius: Ink.panelRadius
            color: Ink.dark ? "#0b0b0b" : "#fafaf9"
            border.width: 1; border.color: Ink.strokeStrong
            scale: win.open ? 1 : 0.97
            Behavior on scale { NumberAnimation { duration: Ink.enter; easing.type: Easing.BezierSpline; easing.bezierCurve: Ink.glide } }
            DotGrid { anchors.fill: parent; radius: Ink.panelRadius; step: 14 }
            MouseArea { anchors.fill: parent }

            // the code: always black on white, whatever the theme, so every phone reads it
            Rectangle {
                id: plate
                x: 30; y: 30; width: 460; height: 460
                radius: Ink.cardRadius
                color: "white"
                Canvas {
                    anchors.fill: parent
                    readonly property var code: win.net?.qr ?? []
                    onCodeChanged: requestPaint()
                    onPaint: {
                        const ctx = getContext("2d"), n = code.length;
                        ctx.reset();
                        if (!n) return;
                        const c = width / (n + 8), o = c * 4;      // 4 modules of quiet zone
                        ctx.fillStyle = "#050505";
                        const eye = (x, y) => (x < 7 && y < 7) || (x >= n - 7 && y < 7) || (x < 7 && y >= n - 7);
                        for (let y = 0; y < n; y++)
                            for (let x = 0; x < n; x++) {
                                if (code[y][x] !== "1") continue;
                                // the three corner eyes stay solid: scanners look for them first
                                if (eye(x, y)) { ctx.fillRect(o + x * c - 0.3, o + y * c - 0.3, c + 0.6, c + 0.6); continue; }
                                ctx.beginPath();
                                ctx.arc(o + (x + 0.5) * c, o + (y + 0.5) * c, c * 0.46, 0, Math.PI * 2);
                                ctx.fill();
                            }
                    }
                }
                LText {
                    anchors.centerIn: parent
                    width: parent.width - 80
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    visible: !win.net
                    color: "#0a0a0a"
                    text: Beam.error || (settling.running ? "Starting" : "No Wi-Fi, LAN or hotspot to reach a phone on")
                    Timer { id: settling; interval: 2500; running: win.open && !win.net }
                }
            }

            Column {
                x: 526; y: 34
                width: parent.width - x - 34
                spacing: 14

                DotText { text: "BEAM"; font.pixelSize: 40 }
                LText { width: parent.width; wrapMode: Text.Wrap; color: Ink.textDim; text: "Scan with the phone's camera. " + (!win.net ? "" : win.net.wifi ? "The phone has to be on the Wi-Fi \"" + win.net.wifi + "\"." : "The phone has to be on the Wi-Fi of the router this laptop is wired to.") }
                Row {
                    spacing: 8
                    Repeater {
                        model: Beam.nets
                        Rectangle {
                            id: chip
                            required property var modelData
                            required property int index
                            readonly property bool on: index === Math.min(win.pick, Beam.nets.length - 1)
                            width: cl.implicitWidth + 28; height: 34; radius: Ink.pillRadius
                            color: on ? Ink.text : cm.containsMouse ? Ink.cardHover : "transparent"
                            border.width: 1; border.color: on ? Ink.text : Ink.strokeStrong
                            LLabel { id: cl; anchors.centerIn: parent; text: chip.modelData.label; color: chip.on ? Ink.textInverse : Ink.text }
                            MouseArea { id: cm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.pick = chip.index }
                        }
                    }
                }

                Item { width: 1; height: 2 }
                LLabel { text: "The phone gets" }
                Repeater {
                    model: Beam.items.slice(0, 3)
                    Row {
                        id: offer
                        required property var modelData
                        spacing: 12
                        LIcon { name: offer.modelData.kind === "text" ? "notes" : offer.modelData.kind === "image" ? "image" : "draft"; size: 20; height: 22 }
                        LText {
                            width: 330; height: 22
                            text: offer.modelData.kind === "text" ? offer.modelData.peek.replace(/\s+/g, " ").trim() : offer.modelData.kind === "image" ? "Copied picture" : offer.modelData.name
                        }
                        LText { height: 22; color: Ink.textDim; text: Beam.size(offer.modelData.size) }
                    }
                }
                LText {
                    visible: Beam.items.length === 0 || Beam.items.length > 3
                    color: Ink.textDim
                    text: Beam.items.length ? "and " + (Beam.items.length - 3) + " more" : "Nothing copied, but it can still send"
                }

                Item { width: 1; height: 2 }
                LLabel { text: Beam.busy > 0 ? "Transferring" : "From the phone" }
                Repeater {
                    model: Beam.log.slice(0, 4)
                    Row {
                        id: entry
                        required property var modelData
                        spacing: 12
                        LIcon { name: entry.modelData.icon; size: 20; height: 22 }
                        LText {
                            width: 380; height: 22
                            text: entry.modelData.text
                            font.underline: em.containsMouse && entry.modelData.path !== ""
                            MouseArea {
                                id: em
                                anchors.fill: parent; hoverEnabled: true
                                enabled: entry.modelData.path !== ""
                                cursorShape: Qt.PointingHandCursor
                                // the folder, never the file itself
                                onClicked: { Quickshell.execDetached(["xdg-open", entry.modelData.path.replace(/\/[^/]*$/, "")]); Beam.open = false; }
                            }
                        }
                    }
                }
                LText {
                    visible: Beam.log.length === 0
                    width: parent.width
                    wrapMode: Text.Wrap
                    color: Ink.textDim
                    text: Beam.visited ? "Phone connected" : Beam.refusedWhy === "https" ? "The phone tried https. Type the address with http:// in front" : Beam.reached ? "The phone reached the laptop, waiting for the page" : win.slow ? "No phone has reached the laptop yet: check which Wi-Fi it is on, and firewall port " + Beam.port + "." : "Files land in Downloads, text on the clipboard"
                }
            }
            LLabel {
                anchors { right: parent.right; bottom: parent.bottom; margins: 24 }
                text: (Beam.nets.length > 1 ? "Tab network   " : "") + "Esc close and stop"
                color: Ink.textFaint
            }
        }
    }
}

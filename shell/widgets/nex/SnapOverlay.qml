import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Hyprland
import qs.services
import qs.theme

// What you see of snapping, per screen: the landing preview while dragging,
// Snap Assist after a snap, and the Snap Layouts flyout.
Variants {
    model: Quickshell.screens

    PanelWindow {
        id: win

        required property ShellScreen modelData
        readonly property string screenName: modelData?.name ?? ""
        readonly property var st: SnapState.state
        readonly property bool previewHere: SnapState.phase === "preview" && st.monitor === screenName
        readonly property bool assistHere: SnapState.assisting && SnapState.assistMonitor === screenName && candidates.length > 0
        readonly property bool layoutsHere: SnapState.layoutsOpen && SnapState.layoutsMonitor === screenName
        readonly property bool wantsInput: assistHere || layoutsHere
        property bool held: false

        function norm(a) { a = String(a); return a.startsWith("0x") ? a : "0x" + a; }

        // Windows Snap Assist can offer: same workspace, not the one just snapped, not minimised
        readonly property var candidates: {
            Dock.minimizedSet;
            if (!SnapState.assisting) return [];
            return Hyprland.toplevels.values.filter(t =>
                (t.workspace?.name ?? "") === SnapState.assistWorkspace
                && norm(t.address) !== SnapState.assistSnapped
                && !Dock.isMinimized(t)
                && (t.wayland ?? null) !== null);
        }
        readonly property var zone: SnapState.assistZones.length > 0 ? SnapState.assistZones[0] : null

        onPreviewHereChanged: bump()
        onAssistHereChanged: bump()
        onLayoutsHereChanged: bump()
        function bump() {
            if (previewHere || assistHere || layoutsHere) { hideTimer.stop(); held = true; }
            else hideTimer.restart();
            if (assistHere || layoutsHere) catcher.forceActiveFocus();
        }
        Timer { id: hideTimer; interval: 450; onTriggered: win.held = false }

        screen: modelData
        visible: previewHere || assistHere || layoutsHere || held
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell:nex-snap"
        WlrLayershell.keyboardFocus: wantsInput ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        // Input only while there is something to pick; the preview never blocks the drag
        property Region inputMask: Region { item: catcher }
        property Region noInput: Region {}
        mask: wantsInput ? inputMask : noInput

        Item {
            id: catcher
            anchors.fill: parent
            focus: true
            Keys.onEscapePressed: { SnapState.dismissAssist(); SnapState.layoutsOpen = false; }
            MouseArea {
                anchors.fill: parent
                enabled: win.wantsInput
                onClicked: { SnapState.dismissAssist(); SnapState.layoutsOpen = false; }
            }
        }

        // ── Landing preview ─────────────────────────────────────────
        Item {
            id: preview
            property bool shown: win.previewHere
            readonly property real tx: shown ? win.st.x : (win.st.cx ?? win.width / 2) - 40
            readonly property real ty: shown ? win.st.y : (win.st.cy ?? win.height / 2) - 40
            x: tx; y: ty
            width: shown ? win.st.w : 80
            height: shown ? win.st.h : 80
            opacity: shown ? 1 : 0
            visible: opacity > 0.01
            Behavior on x { SpringAnimation { spring: 4.5; damping: 0.38; epsilon: 0.5 } }
            Behavior on y { SpringAnimation { spring: 4.5; damping: 0.38; epsilon: 0.5 } }
            Behavior on width { SpringAnimation { spring: 4.5; damping: 0.38; epsilon: 0.5 } }
            Behavior on height { SpringAnimation { spring: 4.5; damping: 0.38; epsilon: 0.5 } }
            Behavior on opacity { NumberAnimation { duration: Ink.medium } }

            RectangularShadow {
                anchors.fill: parent
                radius: 12
                blur: 30
                color: Qt.rgba(0, 0, 0, 0.18)
            }
            Rectangle {
                anchors.fill: parent
                radius: 12
                color: Qt.rgba(Ink.accent.r, Ink.accent.g, Ink.accent.b, 0.20)
                border.width: 2
                border.color: Qt.rgba(Ink.accent.r, Ink.accent.g, Ink.accent.b, 0.85)
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 6
                    radius: 10
                    color: Ink.tint(0.10)
                    border.width: 1
                    border.color: Ink.tint(0.35)
                }
            }
        }

        // ── Snap Assist ─────────────────────────────────────────────
        // Faint outlines for every zone still free; the first one gets the window cards
        Repeater {
            model: win.assistHere ? SnapState.assistZones : []
            Rectangle {
                required property var modelData
                required property int index
                x: modelData.x; y: modelData.y; width: modelData.w; height: modelData.h
                radius: 12
                color: index === 0 ? "transparent" : Ink.tint(0.05)
                border.width: index === 0 ? 0 : 1
                border.color: Ink.tint(0.25)
                opacity: win.assistHere ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Ink.medium } }
            }
        }

        GlassCard {
            id: assistCard
            visible: opacity > 0.01
            opacity: win.assistHere && win.zone ? 1 : 0
            scale: win.assistHere ? 1 : 0.96
            Behavior on opacity { NumberAnimation { duration: Ink.medium } }
            Behavior on scale { NumberAnimation { duration: Ink.slow; easing.type: Easing.OutBack } }
            x: win.zone ? win.zone.x : 0
            y: win.zone ? win.zone.y : 0
            width: win.zone ? win.zone.w : 0
            height: win.zone ? win.zone.h : 0
            radius: 12
            fill: Ink.glass

            MouseArea { anchors.fill: parent }   // clicks inside don't dismiss

            LText {
                id: assistTitle
                anchors.top: parent.top
                anchors.topMargin: 18
                anchors.horizontalCenter: parent.horizontalCenter
                text: "Choose a window for this side"
                font.pixelSize: 15
                font.weight: Font.DemiBold
                color: Ink.textDim
            }

            Flickable {
                anchors.top: assistTitle.bottom
                anchors.topMargin: 14
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 16
                contentHeight: grid.height
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Flow {
                    id: grid
                    width: parent.width
                    spacing: 14
                    readonly property real cardW: Math.max(180, Math.min(300, (width - spacing) / 2))

                    Repeater {
                        model: win.candidates
                        Item {
                            id: card
                            required property var modelData
                            readonly property var entry: DesktopEntries.heuristicLookup(modelData.wayland?.appId ?? "")
                            width: grid.cardW
                            height: width * 0.62 + 40
                            scale: cardMouse.pressed ? 0.96 : cardMouse.containsMouse ? 1.03 : 1
                            Behavior on scale { NumberAnimation { duration: Ink.fast; easing.type: Easing.OutBack } }

                            Rectangle {
                                anchors.fill: parent
                                radius: 10
                                color: cardMouse.containsMouse ? Ink.tint(0.12) : Ink.tint(0.06)
                                border.width: cardMouse.containsMouse ? 2 : 1
                                border.color: cardMouse.containsMouse ? Ink.accent : Ink.stroke
                                Behavior on color { ColorAnimation { duration: Ink.fast } }
                            }
                            ClippingRectangle {
                                id: thumb
                                x: 8; y: 8
                                width: parent.width - 16
                                height: parent.height - 48
                                radius: 6
                                color: Qt.rgba(0, 0, 0, 0.25)
                                ScreencopyView {
                                    anchors.fill: parent
                                    captureSource: win.assistHere ? card.modelData.wayland : null
                                    live: false
                                    constraintSize: Qt.size(600, 400)
                                }
                            }
                            Row {
                                anchors.left: parent.left
                                anchors.leftMargin: 12
                                anchors.right: parent.right
                                anchors.rightMargin: 12
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: 10
                                spacing: 8
                                IconImage {
                                    implicitSize: 20
                                    source: Quickshell.iconPath(card.entry?.icon ?? card.modelData.wayland?.appId ?? "", "application-x-executable")
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                LText {
                                    width: parent.width - 28
                                    text: card.modelData.title || card.entry?.name || ""
                                    font.pixelSize: 13
                                    font.weight: Font.Medium
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }
                            MouseArea {
                                id: cardMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: SnapState.pickForZone(win.norm(card.modelData.address), win.zone)
                            }
                        }
                    }
                }
            }
        }

        // ── Snap Layouts flyout ─────────────────────────────────────
        GlassCard {
            id: flyout
            property bool entered: false
            width: 324
            height: flyGrid.implicitHeight + 52
            x: Math.max(8, Math.min(win.width - width - 8, SnapState.layoutsAt.x - (win.modelData?.x ?? 0)))
            y: Math.max(8, Math.min(win.height - height - Ink.reserve, SnapState.layoutsAt.y - (win.modelData?.y ?? 0)))
            opacity: win.layoutsHere ? 1 : 0
            scale: win.layoutsHere ? 1 : 0.9
            transformOrigin: Item.Top
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: Ink.medium } }
            Behavior on scale { NumberAnimation { duration: Ink.slow; easing.type: Easing.OutBack } }
            radius: 12

            onVisibleChanged: if (visible) { entered = false; neverEntered.restart(); }
            Timer {
                id: neverEntered
                interval: 1600
                onTriggered: if (!flyout.entered && !flyHover.hovered) SnapState.layoutsOpen = false
            }
            Timer {
                id: leaveTimer
                interval: 350
                onTriggered: if (!flyHover.hovered) SnapState.layoutsOpen = false
            }
            HoverHandler {
                id: flyHover
                onHoveredChanged: {
                    if (hovered) { flyout.entered = true; leaveTimer.stop(); }
                    else if (flyout.entered) leaveTimer.restart();
                }
            }
            MouseArea { anchors.fill: parent }

            LText {
                id: flyTitle
                x: 16; y: 12
                text: "Snap layouts"
                font.pixelSize: 13
                font.weight: Font.DemiBold
                color: Ink.textDim
            }

            Grid {
                id: flyGrid
                anchors.top: flyTitle.bottom
                anchors.topMargin: 10
                anchors.horizontalCenter: parent.horizontalCenter
                columns: 3
                spacing: 10

                Repeater {
                    model: SnapState.layouts
                    Rectangle {
                        id: layoutCard
                        required property var modelData
                        width: 92; height: 60
                        radius: 6
                        color: Ink.tint(0.06)
                        border.width: 1
                        border.color: Ink.stroke

                        Repeater {
                            model: layoutCard.modelData
                            Rectangle {
                                id: cell
                                required property var modelData
                                required property int index
                                x: 5 + modelData[0] * (layoutCard.width - 10) + (modelData[0] > 0 ? 2 : 0)
                                y: 5 + modelData[1] * (layoutCard.height - 10) + (modelData[1] > 0 ? 2 : 0)
                                width: (modelData[2] - modelData[0]) * (layoutCard.width - 10) - (modelData[0] > 0 ? 2 : 0) - (modelData[2] < 1 ? 2 : 0)
                                height: (modelData[3] - modelData[1]) * (layoutCard.height - 10) - (modelData[1] > 0 ? 2 : 0) - (modelData[3] < 1 ? 2 : 0)
                                radius: 5
                                color: cellMouse.containsMouse ? Ink.accent : Ink.tint(0.22)
                                Behavior on color { ColorAnimation { duration: Ink.fast } }
                                MouseArea {
                                    id: cellMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        const rest = layoutCard.modelData.filter((_, i) => i !== cell.index);
                                        SnapState.snapTo(SnapState.layoutsAddress, cell.modelData, SnapState.layoutsMonitor, rest);
                                        SnapState.layoutsOpen = false;
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

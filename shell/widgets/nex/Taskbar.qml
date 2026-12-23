import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Services.SystemTray
import qs.services
import qs.theme

// The taskbar (dot-pixel layout): one flat strip along the bottom edge.
// Left: the time in dot-matrix with the date. Centre: the X launcher and the apps.
// Right: tray, the media capsule while something plays, notifications, plain status icons.
Variants {
    model: Quickshell.screens

    PanelWindow {
        id: win

        required property ShellScreen modelData
        readonly property string screenName: modelData?.name ?? ""
        readonly property var appKeys: Dock.pinned.concat(Dock.running)
        property Item tipTarget: null
        property string tipText: ""

        // Entrance: the bar rises in after login and after every unlock,
        // with the app group sliding in from the left and the status group from the right
        property real enter: 0
        readonly property bool locked: Lock.wanted
        onLockedChanged: {
            if (locked) { enterAnim.stop(); enter = 0; }
            else enterAnim.restart();
        }
        Component.onCompleted: if (!locked) enterAnim.restart()
        SequentialAnimation {
            id: enterAnim
            PauseAnimation { duration: 120 }
            NumberAnimation { target: win; property: "enter"; from: 0; to: 1; duration: 900; easing.type: Easing.BezierSpline; easing.bezierCurve: Ink.glide }
        }
        function stage(t, a, b) { return Math.max(0, Math.min(1, (t - a) / (b - a))); }

        property real pillX: 0
        property real pillW: 44
        property real pillH: 44
        property real pillY: 0

        function hint(target, text) {
            if (target) {
                const p = target.mapToItem(bar, 0, 0);
                pillX = p.x; pillY = p.y; pillW = target.width; pillH = target.height;
                tipText = text;
                tipTarget = target;
                tip.x = Math.round(target.mapToItem(win.contentItem, target.width / 2, 0).x - tip.width / 2);
            } else if (tipTarget) {
                tipTarget = null;
            }
        }

        screen: modelData
        anchors { bottom: true; left: true; right: true }
        implicitHeight: Ink.reserve + 52
        exclusiveZone: Ink.reserve
        color: "transparent"

        WlrLayershell.namespace: "quickshell:nex-bar"
        WlrLayershell.layer: WlrLayer.Top

        // Only the bar itself takes input; the space above it (for hover labels) lets
        // clicks through to the windows underneath
        // The input region follows a still box at the bar's resting place: the bar itself
        // slides in with a transform, and a region taken from it would stay where the
        // slide started (below the screen), leaving the whole taskbar unclickable.
        mask: Region { item: hitbox }

        Item {
            id: hitbox
            x: Ink.barMargin
            width: parent.width - Ink.barMargin * 2
            height: Ink.barHeight
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Ink.barMargin
        }


        IdleInhibitor {
            window: win
            enabled: KeepAwake.enabled
        }

        RectangularShadow {
            anchors.fill: bar
            opacity: win.stage(win.enter, 0.5, 1)
            radius: bar.radius
            blur: 22
            offset.y: 3
            color: Qt.rgba(0, 0, 0, 0.22)
        }

        Rectangle {
            id: bar
            x: Ink.barMargin
            width: parent.width - Ink.barMargin * 2
            height: Ink.barHeight
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Ink.barMargin
            radius: Ink.barRadius
            color: Ink.glass
            border.width: 1
            border.color: Ink.stroke
            opacity: win.stage(win.enter, 0, 0.45)
            transform: Translate { y: (1 - win.stage(win.enter, 0, 0.6)) * (Ink.reserve + 10) }

            // One hover highlight for the whole bar, sliding from icon to icon
            Rectangle {
                id: hoverPill
                x: win.pillX + 1
                y: win.pillY + 1
                width: win.pillW - 2
                height: win.pillH - 2
                radius: 10
                color: Ink.tint(0.10)
                border.width: 1
                border.color: Ink.tint(0.08)
                opacity: win.tipTarget ? 1 : 0
                Behavior on x { enabled: hoverPill.opacity > 0.05; SpringAnimation { spring: 5; damping: 0.42; epsilon: 0.3 } }
                Behavior on width { SpringAnimation { spring: 5; damping: 0.42 } }
                Behavior on opacity { NumberAnimation { duration: Ink.medium } }
            }

            // Volume on scroll anywhere over the bar's empty space
            WheelHandler {
                property real acc: 0
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: e => {
                    acc += e.angleDelta.y;
                    if (Math.abs(acc) < 120) return;
                    if (Audio.ready) Audio.setVolume(Audio.volume + (acc > 0 ? 0.05 : -0.05));
                    acc = 0;
                }
            }

            // Right-click on the bar's empty space: the taskbar menu (AppMenu, "@taskbar").
            // Declared before the rows, so buttons on top keep their own clicks.
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.RightButton
                onClicked: m => Look.openAppMenu("@taskbar", win.screenName, mapToItem(null, m.x, 0).x)
            }

            // ── Left: the time ─────────────────────────────────────────
            Row {
                id: left
                anchors.left: parent.left
                anchors.leftMargin: 10 - (1 - win.stage(win.enter, 0.3, 1)) * 60
                opacity: win.stage(win.enter, 0.3, 0.8)
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8
                // Time (big, dot-matrix) and the date as a small mono stack; opens the calendar
                Rectangle {
                    id: clock
                    anchors.verticalCenter: parent.verticalCenter
                    readonly property bool open: GlobalStates.calendarOpen && GlobalStates.isOn(win.screenName)
                    width: clockText.implicitWidth + 20
                    height: 52
                    radius: 8
                    color: open ? Ink.tint(0.14) : clockMouse.containsMouse ? Ink.glassHover : "transparent"
                    Behavior on color { ColorAnimation { duration: Ink.fast } }

                    Row {
                        id: clockText
                        anchors.centerIn: parent
                        spacing: 12
                        DotText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Time.time
                            font.pixelSize: 34
                        }
                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 1
                            LLabel { text: Qt.formatDateTime(Time.now, "ddd"); color: Ink.text; font.pixelSize: 11 }
                            LLabel { text: Qt.formatDateTime(Time.now, "d MMM"); font.pixelSize: 11 }
                        }
                    }
                    MouseArea {
                        id: clockMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: GlobalStates.toggleCalendar(win.screenName)
                    }
                }
            }

            // ── Centre: launcher + apps ────────────────────────────────
            Row {
                id: centre
                anchors.horizontalCenter: parent.horizontalCenter
                opacity: win.stage(win.enter, 0.35, 0.85)
                transform: Translate { y: (1 - win.stage(win.enter, 0.35, 1)) * 20 }
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                Item {
                    width: 58; height: 58
                    readonly property bool open: GlobalStates.launcherOpen && GlobalStates.isOn(win.screenName)

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 1
                        radius: 10
                        color: parent.open ? Ink.tint(0.16) : "transparent"
                        Behavior on color { ColorAnimation { duration: Ink.fast } }
                    }
                    Image {
                        anchors.centerIn: parent
                        source: Ink.logo
                        sourceSize: Qt.size(38, 38)
                        rotation: parent.open ? -20 : 0
                        scale: logoMouse.pressed ? 0.86 : 1
                        Behavior on rotation { NumberAnimation { duration: Ink.slow; easing.type: Easing.OutBack } }
                        Behavior on scale { NumberAnimation { duration: Ink.fast } }
                    }
                    MouseArea {
                        id: logoMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onContainsMouseChanged: win.hint(containsMouse ? parent : null, "Index")
                        onClicked: {
                            Launcher.query = "";
                            Launcher.picker = "";
                            GlobalStates.toggleLauncher(win.screenName);
                        }
                    }
                }

                Rectangle {
                    width: 2; height: 30; radius: 1
                    anchors.verticalCenter: parent.verticalCenter
                    color: Ink.separator
                    visible: win.appKeys.length > 0
                }

                Item { width: 6; height: 1; visible: win.appKeys.length > 0 }

                Repeater {
                    model: win.appKeys
                    AppButton {
                        screenName: win.screenName
                        onHint: (target, text) => win.hint(target, text)
                    }
                }
            }

            // ── Right: tray, media, notifications, status ──────────────
            Row {
                id: right
                anchors.right: parent.right
                anchors.rightMargin: 14 - (1 - win.stage(win.enter, 0.4, 1)) * 60
                opacity: win.stage(win.enter, 0.4, 0.9)
                anchors.verticalCenter: parent.verticalCenter
                spacing: 12

                Repeater {
                    model: SystemTray.items

                    Item {
                        id: trayItem
                        required property SystemTrayItem modelData
                        width: 38; height: 38
                        anchors.verticalCenter: parent.verticalCenter

                        Rectangle {
                            anchors.fill: parent
                            radius: 6
                            color: trayMouse.containsMouse ? Ink.glassHover : "transparent"
                        }
                        IconImage {
                            anchors.centerIn: parent
                            implicitSize: 22
                            source: trayItem.modelData.icon
                        }
                        MouseArea {
                            id: trayMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                            onContainsMouseChanged: win.hint(containsMouse ? trayItem : null, trayItem.modelData.tooltipTitle || trayItem.modelData.title || trayItem.modelData.id)
                            onClicked: m => {
                                const it = trayItem.modelData;
                                if (m.button === Qt.MiddleButton) it.secondaryActivate();
                                else if (m.button === Qt.RightButton || it.onlyMenu) {
                                    if (it.hasMenu) {
                                        const p = trayItem.mapToItem(win.contentItem, 0, 0);
                                        it.display(win, p.x, p.y);
                                    }
                                } else it.activate();
                            }
                        }
                    }
                }

                // Missed notifications, only while there are some
                LButton {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: Notifications.missedCount > 0
                    width: 42; height: 42
                    icon: "notifications"
                    iconSize: 24
                    onClicked: GlobalStates.toggleGalaxy(win.screenName)

                    Rectangle {
                        x: parent.width - 13; y: 3
                        width: Math.max(14, countText.implicitWidth + 6); height: 14; radius: 7
                        color: Ink.accent
                        LText {
                            id: countText
                            anchors.centerIn: parent
                            text: Notifications.missedCount > 99 ? "99+" : Notifications.missedCount
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            color: Ink.textOnAccent
                        }
                    }
                }

                ActivityCapsule {
                    screenName: win.screenName
                    maxWidth: Math.max(160, Math.min(320, (bar.width - centre.width) / 2 - 360))
                }

                StatusCapsule {
                    anchors.verticalCenter: parent.verticalCenter
                    screenName: win.screenName
                }

            }
        }

        // Hover label, floating above the bar like nex-dots's app names
        Rectangle {
            id: tip
            y: bar.y - height - 10
            width: tipLabel.implicitWidth + 22
            height: 34
            radius: 7
            color: Ink.glassStrong
            border.width: 1
            border.color: Ink.stroke
            opacity: win.tipTarget && win.tipText !== "" ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: Ink.fast } }
            Behavior on x { enabled: tip.opacity > 0.5; NumberAnimation { duration: Ink.medium; easing.type: Easing.BezierSpline; easing.bezierCurve: Ink.glide } }

            LText {
                id: tipLabel
                anchors.centerIn: parent
                text: win.tipText
                font.pixelSize: 14
                font.weight: Font.Medium
            }
        }
    }
}

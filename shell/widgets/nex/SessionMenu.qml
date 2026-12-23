import QtQuick
import Quickshell
import qs.services
import qs.theme

// Session menu (SUPER+M): Lock, Sleep, Log out, Restart, Shut down.
// ←/→ (or Tab) to choose, Enter or click to do it, Esc to cancel.
// The menu itself is the confirmation, so nothing asks twice.
Item {
    id: root

    property bool open: false
    signal done()

    width: row.implicitWidth
    height: 300

    readonly property var actions: [
        { key: "lock", icon: "lock", label: "Lock", run: () => Lock.lock() },
        { key: "sleep", icon: "bedtime", label: "Sleep", run: () => Power.suspend() },
        { key: "logout", icon: "logout", label: "Log out", run: () => Power.logout() },
        { key: "reboot", icon: "restart_alt", label: "Restart", run: () => Power.reboot() },
        { key: "off", icon: "power_settings_new", label: "Shut down", run: () => Power.shutdown() }
    ]
    property int current: 0

    function act(i) {
        const a = actions[i];
        root.done();
        // let the menu fade before the screen changes
        Qt.callLater(() => runTimer.go(a));
    }
    Timer {
        id: runTimer
        property var action: null
        interval: Ink.medium
        function go(a) { action = a; restart(); }
        onTriggered: if (action) action.run()
    }

    onOpenChanged: if (open) { current = 0; Qt.callLater(() => keys.forceActiveFocus()); }

    Item {
        id: keys
        focus: true
        Keys.onPressed: ev => {
            if (ev.key === Qt.Key_Right || ev.key === Qt.Key_Tab) root.current = (root.current + 1) % root.actions.length;
            else if (ev.key === Qt.Key_Left || ev.key === Qt.Key_Backtab) root.current = (root.current + root.actions.length - 1) % root.actions.length;
            else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter || ev.key === Qt.Key_Space) root.act(root.current);
            else if (ev.key === Qt.Key_Escape) root.done();
            ev.accepted = true;
        }
    }

    Column {
        anchors.centerIn: parent
        spacing: 34

        Column {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 6
            DotText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatTime(Time.now, Time.use24h ? "HH:mm" : "h:mm")
                font.pixelSize: 64
                color: "white"
            }
            LText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "See you soon, " + Quickshell.env("USER")
                font.pixelSize: 15
                color: Qt.rgba(1, 1, 1, 0.75)
            }
        }

        Row {
            id: row
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 26
            Repeater {
                model: root.actions
                Column {
                    id: btn
                    required property var modelData
                    required property int index
                    readonly property bool sel: index === root.current
                    readonly property bool danger: modelData.key === "off" || modelData.key === "reboot"
                    spacing: 12
                    // pop in one after another
                    opacity: root.open ? 1 : 0
                    property real lift: root.open ? 0 : 18
                    transform: Translate { y: btn.lift }
                    Behavior on opacity { NumberAnimation { duration: Ink.medium + btn.index * 40; easing.type: Easing.BezierSpline; easing.bezierCurve: Ink.glide } }
                    Behavior on lift { NumberAnimation { duration: Ink.medium + btn.index * 50; easing.type: Easing.OutBack } }

                    Rectangle {
                        width: 84; height: 84; radius: 16      // dot-pixel: square-ish
                        anchors.horizontalCenter: parent.horizontalCenter
                        color: btn.sel ? (btn.danger ? Ink.danger : Ink.accent) : Qt.rgba(1, 1, 1, mouse.containsMouse ? 0.2 : 0.12)
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, 0.18)
                        scale: mouse.pressed ? 0.92 : btn.sel ? 1.08 : 1
                        Behavior on color { ColorAnimation { duration: Ink.fast } }
                        Behavior on scale { NumberAnimation { duration: Ink.fast; easing.type: Easing.OutBack } }
                        // on the white (selected) disc the icon turns black; on red (shut down) it stays white
                        LIcon { anchors.centerIn: parent; name: btn.modelData.icon; size: 34; color: btn.sel && !btn.danger ? "#0a0a0a" : "white" }
                        MouseArea {
                            id: mouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: root.current = btn.index
                            onClicked: root.act(btn.index)
                        }
                    }
                    LText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: btn.modelData.label
                        font.pixelSize: 14
                        font.weight: btn.sel ? Font.DemiBold : Font.Normal
                        color: "white"
                    }
                }
            }
        }

        LText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "← → to choose · Enter · Esc to cancel"
            font.pixelSize: 12
            color: Qt.rgba(1, 1, 1, 0.55)
        }
    }
}

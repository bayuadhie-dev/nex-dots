import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services
import qs.theme
import qs.widgets.nex

// Cheatsheet (SUPER+/): every shortcut on one card, in four columns.
// A bind is [keys, label] or [keys, label, note]. Keys are separated by spaces: SUPER, SHIFT, CTRL
// and ALT are drawn as quiet outlines, the key itself is filled. New bind: add its line here too.
PanelWindow {
    id: window

    required property ShellScreen modelData
    screen: modelData
    readonly property bool open: GlobalStates.cheatsheetOpen && GlobalStates.isOn(modelData.name)
    property real t: open ? 1 : 0
    Behavior on t {
        NumberAnimation { duration: window.open ? Ink.enter : Ink.leave; easing.type: Easing.BezierSpline; easing.bezierCurve: window.open ? Ink.glide : Ink.exit }
    }

    visible: open || t > 0
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell:nex-cheatsheet"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    onOpenChanged: if (open) Qt.callLater(() => keys.forceActiveFocus())

    readonly property var mods: ["SUPER", "SHIFT", "CTRL", "ALT"]
    readonly property var columns: [
        [
            { title: "Apps", binds: [
                ["SUPER", "Search and launch"],
                ["SUPER ↵", "Terminal"],
                ["SUPER W", "Browser"],
                ["SUPER E", "Files"],
                ["SUPER C", "Editor"],
            ] },
            { title: "Send to Claude", binds: [
                ["SUPER SHIFT A", "Screenshot"],
                ["SUPER SHIFT X", "Selected text"],
                ["SUPER SHIFT F", "Files"],
            ] },
            { title: "Session", binds: [
                ["SUPER L", "Lock"],
                ["SUPER M", "Sleep, log out, shut down"],
                ["SUPER /", "This card"],
            ] },
        ],
        [
            { title: "Windows", binds: [
                ["ALT Tab", "Switch window"],
                ["SUPER Q", "Close"],
                ["SUPER F", "Fullscreen"],
                ["SUPER V", "Float or tile"],
                ["SUPER J", "Turn the split"],
                ["SUPER ALT ←↑↓→", "Move focus"],
                ["SUPER drag", "Move"],
                ["SUPER right-drag", "Resize"],
            ] },
            { title: "Snap", binds: [
                ["SUPER ← →", "Left or right half"],
                ["SUPER ↑", "Maximize, or quarter up"],
                ["SUPER ↓", "Restore, or minimize"],
                ["SUPER Z", "Snap layouts"],
            ] },
        ],
        [
            { title: "Desktops", binds: [
                ["SUPER Tab", "Overview"],
                ["SUPER 0–9", "Go to desktop"],
                ["SUPER ALT 0–9", "Move window there"],
                ["SUPER CTRL ← →", "Previous or next"],
                ["SUPER G", "Sort windows by desktop"],
                ["SUPER S", "Scratchpad"],
                ["SUPER ALT S", "Move window to it"],
            ] },
            { title: "Panels", binds: [
                ["SUPER N", "Notifications"],
                ["SUPER SHIFT N", "Now playing"],
                ["SUPER SHIFT V", "Clipboard history"],
            ] },
            { title: "Capture", binds: [
                ["Print", "Screenshot"],
                ["SUPER SHIFT S", "Screenshot region"],
                ["SUPER SHIFT R", "Record screen"],
                ["SUPER SHIFT ALT R", "Record region"],
            ] },
        ],
        [
            { title: "Only here", binds: [
                ["SUPER Space", "Nexus", "everything, connected"],
                ["SUPER T", "Rewind", "the day so far"],
                ["SUPER I", "X-Ray", "behind each window"],
                ["SUPER O", "Cutout", "pin a live piece"],
                ["SUPER U", "Faders", "volume per window"],
                ["SUPER B", "Beam", "swap with a phone"],
                ["SUPER D", "Versus", "compare two copies"],
                ["SUPER A", "Strata", "desktops as floors"],
                ["SUPER H", "Singularity", "swallow windows"],
                ["SUPER K", "Melt", "liquid desktop"],
                ["SUPER Y", "Atrium", "windows in a hall"],
                ["SUPER SHIFT M", "Metropolis", "apps as a city"],
                ["SUPER SHIFT D", "Cosmos", "what fills the disk"],
            ] },
        ],
    ]

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.6 * window.t)
        MouseArea {
            anchors.fill: parent
            onClicked: GlobalStates.cheatsheetOpen = false
        }
    }

    Item {
        id: keys
        focus: true
        Keys.onEscapePressed: GlobalStates.cheatsheetOpen = false
    }

    GlassCard {
        id: card
        readonly property real fit: Math.min(1, (window.width - 64) / width, (window.height - 64) / height)
        anchors.centerIn: parent
        width: body.width + 80
        height: body.height + 72
        opacity: window.t
        scale: fit * (0.97 + 0.03 * window.t)

        // a click on the card is not a click outside
        MouseArea { anchors.fill: parent }

        Column {
            id: body
            anchors.centerIn: parent
            spacing: 28

            Item {
                width: grid.width
                height: 40
                DotText { anchors.verticalCenter: parent.verticalCenter; text: "SHORTCUTS"; font.pixelSize: 36 }
                LLabel { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: "Esc to close" }
            }

            Row {
                id: grid
                spacing: 48

                Repeater {
                    model: window.columns

                    Column {
                        id: column
                        required property var modelData
                        required property int index
                        width: index === 3 ? 384 : 340
                        spacing: 26

                        Repeater {
                            model: column.modelData

                            Column {
                                id: group
                                required property var modelData
                                width: column.width

                                LLabel { text: group.modelData.title; height: 24; verticalAlignment: Text.AlignTop }
                                Rectangle { width: parent.width; height: 1; color: Ink.separator }
                                Item { width: 1; height: 6 }

                                Repeater {
                                    model: group.modelData.binds

                                    Item {
                                        id: line
                                        required property var modelData
                                        width: group.width
                                        height: 34

                                        LText {
                                            id: label
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: line.modelData[1]
                                        }
                                        LText {
                                            anchors { left: label.right; leftMargin: 10; right: caps.left; rightMargin: 10; baseline: label.baseline }
                                            text: line.modelData[2] ?? ""
                                            font.pixelSize: Ink.small
                                            color: Ink.textDim
                                        }

                                        Row {
                                            id: caps
                                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                            spacing: 4
                                            Repeater {
                                                model: line.modelData[0].split(" ")
                                                Rectangle {
                                                    id: cap
                                                    required property string modelData
                                                    // SUPER alone is the key itself
                                                    readonly property bool mod: window.mods.includes(modelData) && line.modelData[0] !== modelData
                                                    width: Math.max(26, capText.implicitWidth + 14)
                                                    height: 24
                                                    radius: 5
                                                    color: mod ? "transparent" : Ink.tint(0.16)
                                                    border.width: mod ? 1 : 0
                                                    border.color: Ink.stroke
                                                    Text {
                                                        id: capText
                                                        anchors.centerIn: parent
                                                        text: cap.modelData
                                                        font.family: Ink.mono
                                                        font.pixelSize: cap.mod ? 10 : 12
                                                        font.weight: cap.mod ? Font.Normal : Font.DemiBold
                                                        color: cap.mod ? Ink.textDim : Ink.text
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
            }
        }
    }
}

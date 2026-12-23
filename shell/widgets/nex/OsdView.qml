import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.services
import qs.theme

// Volume / brightness feedback: a small capsule that rises above the taskbar.
PanelWindow {
    id: win

    readonly property string kind: Events.current === "volume" || Events.current === "brightness" ? Events.current : ""
    property string shownKind: "volume"
    readonly property real value: shownKind === "volume" ? (Audio.muted ? 0 : Audio.volume) : Brightness.level
    readonly property string glyph: shownKind === "volume" ? Audio.icon
        : Brightness.level > 0.66 ? "brightness_high" : Brightness.level > 0.33 ? "brightness_medium" : "brightness_low"

    onKindChanged: if (kind !== "") shownKind = kind

    screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
    visible: pill.opacity > 0
    anchors.bottom: true
    margins.bottom: Ink.reserve
    implicitWidth: 300
    implicitHeight: 76
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    mask: Region {}

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell:nex-osd"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Item {
        id: pill
        width: 248; height: 48
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: win.kind !== "" ? 12 : 0
        opacity: win.kind !== "" && !Lock.wanted && !Settings.notch.enabled ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Ink.medium } }
        Behavior on anchors.bottomMargin { NumberAnimation { duration: Ink.medium; easing.type: Easing.BezierSpline; easing.bezierCurve: Ink.glide } }

        RectangularShadow {
            anchors.fill: bg
            radius: bg.radius
            blur: 18
            offset.y: 3
            color: Qt.rgba(0, 0, 0, 0.25)
        }
        Rectangle {
            id: bg
            anchors.fill: parent
            radius: 10
            color: Ink.glassStrong
            border.width: 1
            border.color: Ink.stroke
        }

        LIcon {
            id: icon
            anchors.left: parent.left
            anchors.leftMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            name: win.glyph
            size: 21
            filled: true
        }

        Rectangle {
            id: track
            anchors.left: icon.right
            anchors.leftMargin: 12
            anchors.right: pct.left
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            height: 6
            radius: 3
            color: Ink.field
            Rectangle {
                width: parent.width * Math.max(0, Math.min(1, win.value))
                height: parent.height
                radius: 3
                color: Ink.text
                Behavior on width { NumberAnimation { duration: Ink.fast } }
            }
        }

        LText {
            id: pct
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            width: 34
            horizontalAlignment: Text.AlignRight
            text: Math.round(win.value * 100)
            font.family: Ink.mono
            font.pixelSize: 13
            font.weight: Font.Medium
            font.features: ({ "tnum": 1 })
        }
    }
}

import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.services
import qs.theme

// The Activity Bar: one capsule beside the status capsule that shows whatever is
// happening right now — a passing event ("Connected to …"), a screen recording,
// a running timer, or the song that's playing. Media grows into the Activity card.
Rectangle {
    id: root

    property string screenName: ""
    property real maxWidth: 300
    readonly property bool cardOpen: GlobalStates.mediaExpanded && GlobalStates.isOn(screenName)

    readonly property string kind: Look.flash !== "" ? "flash"
        : Recorder.recording ? "record"
        : Pomodoro.running ? "timer"
        : Media.active ? "media" : ""

    // With the notch on, live activities live there instead (no doubles)
    readonly property bool shown: kind !== "" && !Settings.notch.enabled
    readonly property color pillColor: kind === "timer" ? Ink.accent
        : kind === "record" ? Qt.rgba(1, 0.27, 0.25, 0.9)
        : Ink.tint(0.10)

    function publish() {
        const w = QsWindow.window;
        if (!w) return;
        const p = root.mapToItem(w.contentItem, 0, 0);
        const screenH = w.screen?.height ?? 0;
        Look.setCapsule(screenName, { x: p.x, y: screenH - w.height + p.y, w: root.width, h: root.height });
    }

    height: 44
    width: shown ? Math.min(maxWidth, row.implicitWidth + 22) : 0
    radius: 10
    color: mouse.containsMouse && !cardOpen ? Qt.lighter(pillColor, 1.25) : pillColor
    border.width: kind === "media" || kind === "flash" ? 1 : 0
    border.color: Ink.strokeStrong
    // While the card is open it has grown out of the capsule, so the capsule steps aside
    opacity: shown && !cardOpen ? 1 : 0
    visible: width > 1
    clip: true
    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
    Behavior on width { NumberAnimation { duration: Ink.slow; easing.type: Easing.OutBack; easing.overshoot: 0.8 } }
    Behavior on opacity { NumberAnimation { duration: Ink.fast } }
    Behavior on color { ColorAnimation { duration: Ink.medium } }

    onXChanged: publish()
    onWidthChanged: publish()

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            if (root.kind === "media") { root.publish(); GlobalStates.toggleMedia(root.screenName); }
            else if (root.kind === "timer") Pomodoro.toggle();
            else if (root.kind === "record") Recorder.stop();
        }
    }

    Row {
        id: row
        anchors.left: parent.left
        anchors.leftMargin: root.kind === "media" ? 6 : 14
        anchors.verticalCenter: parent.verticalCenter
        spacing: 9

        // Media: spinning art
        ClippingRectangle {
            visible: root.kind === "media"
            width: 32; height: 32
            radius: 6
            color: Ink.field
            anchors.verticalCenter: parent.verticalCenter
            Image {
                anchors.fill: parent
                source: Media.artUrl
                fillMode: Image.PreserveAspectCrop
                sourceSize: Qt.size(64, 64)
                asynchronous: true
            }
            LIcon { anchors.centerIn: parent; visible: Media.artUrl === ""; name: "music_note"; size: 18 }
        }

        // Everything else: an icon
        LIcon {
            visible: root.kind !== "media"
            anchors.verticalCenter: parent.verticalCenter
            name: root.kind === "flash" ? Look.flashIcon
                : root.kind === "record" ? "radio_button_checked"
                : "timer"
            size: 22
            filled: true
            color: root.kind === "timer" || root.kind === "record" ? "white" : Ink.text
            SequentialAnimation on opacity {
                running: root.kind === "record"
                loops: Animation.Infinite
                NumberAnimation { to: 0.35; duration: 600 }
                NumberAnimation { to: 1; duration: 600 }
            }
        }

        LText {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, root.maxWidth - 70)
            text: root.kind === "flash" ? Look.flash
                : root.kind === "record" ? Recorder.elapsedText
                : root.kind === "timer" ? Pomodoro.remainingText
                : Media.title
            font.pixelSize: root.kind === "timer" || root.kind === "record" ? 18 : 15
            font.weight: Font.DemiBold
            color: root.kind === "timer" || root.kind === "record" ? "white" : Ink.text
            font.features: ({ "tnum": 1 })
        }
    }
}

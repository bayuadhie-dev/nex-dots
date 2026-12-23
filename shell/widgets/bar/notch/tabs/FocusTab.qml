import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import qs.components
import qs.services
import qs.theme

// The focus timer, with the controls it never had. The pill already showed
// a running timer — it just had no way to start one, so the only way in was
// a desktop widget you had to uncover a window to reach.
ColumnLayout {
    id: root

    property bool active: false

    readonly property bool work: Pomodoro.phase === "work"
    // durationFor already answers in seconds; multiplying by sixty here
    // made a full session read as 1.7% and the ring drew a dot.
    readonly property real total: Pomodoro.durationFor(Pomodoro.phase)
    // Counts down, so the ring empties as the session runs out.
    readonly property real ringLeft: total > 0
        ? Math.max(0, Math.min(1, Pomodoro.remaining / total)) : 0

    // A session that just ends is a session you don't notice ending. The
    // ring swells and settles, and the creature is told — he lives in the
    // same pill and has a celebration already.
    property real finish: 0

    Connections {
        target: Pomodoro

        function onPhaseChanged() {
            // Work -> break is a session completed. Break -> work is just
            // the next one starting, and deserves no fanfare.
            if (Pomodoro.phase === "break") {
                if (!Settings.theme.reduceMotion) bell.restart();
            }
        }
    }

    SequentialAnimation {
        id: bell

        NumberAnimation {
            target: root; property: "finish"; to: 1
            duration: Theme.anim.fast
            easing.type: Easing.OutQuad
        }
        NumberAnimation {
            target: root; property: "finish"; to: 0
            duration: Theme.anim.slow * 2
            easing.type: Easing.OutQuad
        }
    }

    spacing: Theme.spacing.md

    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true

        Item {
            id: dial
            anchors.centerIn: parent
            width: Math.min(parent.width, parent.height, 150)
            height: width
            scale: 1 + root.finish * 0.08

            readonly property real thickness: 9
            readonly property real radius: (width - thickness) / 2

            Rectangle {
                anchors.centerIn: parent
                width: dial.width * (1 + root.finish * 0.5)
                height: width
                radius: width / 2
                color: "transparent"
                border.width: 2
                border.color: Qt.alpha(Colors.tertiary, root.finish * 0.7)
                visible: root.finish > 0.01
            }

            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer

                // The track, so an almost-finished session still reads as a
                // ring rather than as a stray arc.
                ShapePath {
                    strokeColor: Colors.surfaceContainerHigh
                    strokeWidth: dial.thickness
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap

                    PathAngleArc {
                        centerX: dial.width / 2
                        centerY: dial.height / 2
                        radiusX: dial.radius
                        radiusY: dial.radius
                        startAngle: -90
                        sweepAngle: 360
                    }
                }

                ShapePath {
                    strokeColor: root.work ? Colors.primary : Colors.tertiary
                    strokeWidth: dial.thickness
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap

                    PathAngleArc {
                        centerX: dial.width / 2
                        centerY: dial.height / 2
                        radiusX: dial.radius
                        radiusY: dial.radius
                        startAngle: -90
                        // Never exactly zero: a sweep of 0 with a round cap
                        // still paints a dot, and a dot at twelve o'clock
                        // looks like a bug rather than an empty timer.
                        sweepAngle: root.ringLeft <= 0.001 ? 0 : 360 * root.ringLeft

                        Behavior on sweepAngle {
                            NumberAnimation { duration: Theme.anim.medium }
                        }
                    }
                }
            }

            ColumnLayout {
                anchors.centerIn: parent
                spacing: 0

                Words {
                    Layout.alignment: Qt.AlignHCenter
                    text: Pomodoro.remainingText
                    // A pulse on each tick, so a running timer is obviously
                    // running even when you are not watching the ring.
                    scale: tick
                    property real tick: 1

                    SequentialAnimation on tick {
                        running: Pomodoro.running && root.active
                            && !Settings.theme.reduceMotion
                        loops: Animation.Infinite
                        NumberAnimation { to: 1.035; duration: 160; easing.type: Easing.OutQuad }
                        NumberAnimation { to: 1; duration: 640; easing.type: Easing.OutQuad }
                        PauseAnimation { duration: 200 }
                    }

                    font.pixelSize: 30
                    font.weight: Font.DemiBold
                    // Tabular figures, or the whole number shuffles sideways
                    // every time a digit changes width.
                    font.features: ({ "tnum": 1 })
                }

                Words {
                    quiet: true
                    Layout.alignment: Qt.AlignHCenter
                    text: !Pomodoro.running ? (root.work ? "ready" : "break, paused")
                        : root.work ? "focus" : "break"
                }
            }
        }
    }

    // Presets, not a number field: the point of a focus timer is starting
    // it in one tap. The chip you are already on is the current length.
    RowLayout {
        Layout.alignment: Qt.AlignHCenter
        spacing: Theme.spacing.xs

        Repeater {
            model: [15, 25, 50]

            Rectangle {
                id: chip

                required property int modelData
                readonly property bool current: Pomodoro.workMinutes === modelData

                implicitWidth: 48
                implicitHeight: 30
                radius: height / 2
                color: current ? Colors.primaryContainer
                    : chipMouse.containsMouse ? Colors.surfaceContainerHigh
                    : Colors.surfaceContainer

                Behavior on color {
                    ColorAnimation { duration: Theme.anim.fast }
                }

                Words {
                    anchors.centerIn: parent
                    text: chip.modelData
                    font.pixelSize: Theme.font.small
                    font.weight: chip.current ? Font.DemiBold : Font.Normal
                    color: chip.current ? Colors.textOnPrimaryContainer
                        : Colors.textOnSurfaceVariant
                }

                MouseArea {
                    id: chipMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        Settings.pomodoro.workMinutes = chip.modelData;
                        // Changing the length mid-session would leave the
                        // ring describing a session that no longer exists,
                        // so re-seed from the new number.
                        Pomodoro.reset();
                    }
                }
            }
        }
    }

    RowLayout {
        Layout.alignment: Qt.AlignHCenter
        spacing: Theme.spacing.md

        IconButton {
            icon: "restart_alt"
            enabled: Pomodoro.running || Pomodoro.remaining < root.total
            onClicked: Pomodoro.reset()
        }

        PlayButton {
            playing: Pomodoro.running
            size: Theme.button.playSizeSmall
            iconSize: Theme.button.playIconSizeSmall
            color: root.work ? Colors.primaryContainer : Colors.tertiaryContainer
            iconColor: root.work ? Colors.textOnPrimaryContainer : Colors.textOnTertiaryContainer
            onClicked: Pomodoro.toggle()
        }

        IconButton {
            icon: "skip_next"
            onClicked: Pomodoro.advance()
        }
    }
}


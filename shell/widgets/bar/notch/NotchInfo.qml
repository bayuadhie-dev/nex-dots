import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import qs.components
import qs.services
import qs.theme

// The notch's hover face: what Claude Code is doing, what's playing, the
// ambient readouts, and the date/time.
//
// Grouping is done with spacing and type weight rather than rules — the
// shell's other surfaces don't draw dividers either. The badge uses the
// same shapes as the rest of the shell so this reads as
// part of the shell rather than a generic card.
ColumnLayout {
    id: root

    // 0..1, handed down from the island and tied to its real geometry.
    property real reveal: 1

    // Width kept clear along the bottom-right for whoever is standing
    // there. Only the last two rows reach that far, so only they give way.
    property real reserveRight: 0

    // Sections don't arrive together — each one starts a little after the
    // one above it, so the panel reads top-to-bottom instead of flashing in
    // as a single block. The last section is fully in by the time the box
    // stops moving (the tail of the stagger is inside the box animation).
    function stage(index) {
        const start = Math.min(0.55, index * 0.13);
        const t = Math.max(0, Math.min(1, (reveal - start) / (1 - start)));
        return t * t * (3 - 2 * t);
    }

    spacing: Theme.spacing.lg

    function formatDuration(seconds) {
        if (!seconds || seconds <= 0) return "";
        const m = Math.floor(seconds / 60);
        const h = Math.floor(m / 60);
        return h > 0 ? h + "h " + (m % 60) + "m" : m + "m";
    }

    function formatSpeed(bytes) {
        return bytes >= 1e6 ? (bytes / 1e6).toFixed(1) + " MB/s" : Math.round(bytes / 1e3) + " kB/s";
    }

    // ---- what Claude is doing ----
    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.spacing.md
        opacity: root.stage(0)
        transform: Translate { y: (1 - root.stage(0)) * 14 }

        Item {
            Layout.alignment: Qt.AlignTop
            implicitWidth: 36
            implicitHeight: 36

            Rectangle {
                anchors.fill: parent
                radius: Ink.pillRadius
                color: ClaudeWatch.live ? Colors.primaryContainer : Colors.surfaceContainerHigh
                // breathes while it works: the badge itself says so
                SequentialAnimation on opacity {
                    running: ClaudeWatch.state === "working" && !Settings.theme.reduceMotion
                    loops: Animation.Infinite
                    onStopped: parent.opacity = 1
                    NumberAnimation { to: 0.45; duration: 900; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 1; duration: 900; easing.type: Easing.InOutSine }
                }
            }

            Text {
                anchors.centerIn: parent
                text: ClaudeWatch.state === "working" && ClaudeWatch.toolIcon !== ""
                    ? ClaudeWatch.toolIcon : ClaudeWatch.icon
                font.family: Theme.font.icons
                font.pixelSize: Theme.button.iconSize
                color: ClaudeWatch.live ? Colors.textOnPrimaryContainer : Colors.textOnSurfaceVariant
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignTop
            spacing: 2

            Words {
                Layout.fillWidth: true
                text: ClaudeWatch.activityText
                elide: Text.ElideRight
                maximumLineCount: 1
                font.pixelSize: Theme.font.large
                font.weight: Font.DemiBold
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.spacing.xs

                Words {
                    quiet: true
                    Layout.fillWidth: true
                    text: ClaudeWatch.state === "off" ? "Claude Code"
                        : ClaudeWatch.project + (ClaudeWatch.procs > 1 ? " · " + ClaudeWatch.procs + " sessions" : "")
                    elide: Text.ElideRight
                }

                // Which plan the quota below is measured against. Only the
                // agent knows it — the status line never reported one — so
                // this is absent rather than wrong when it isn't running.
                Rectangle {
                    visible: ClaudeWatch.planShort !== ""
                    implicitWidth: planText.implicitWidth + Theme.spacing.sm * 2
                    implicitHeight: planText.implicitHeight + 4
                    radius: height / 2
                    color: Colors.secondaryContainer

                    Words {
                        id: planText
                        anchors.centerIn: parent
                        text: ClaudeWatch.planShort
                        font.pixelSize: Theme.font.small
                        font.weight: Font.DemiBold
                        color: Colors.textOnSecondaryContainer
                    }
                }
            }

            Words {
                Layout.fillWidth: true
                Layout.topMargin: 2
                visible: ClaudeWatch.usageKnown
                text: "Week " + ClaudeWatch.sevenDay + "%"
                    + (ClaudeWatch.sevenDayResetText !== "" ? " · resets " + ClaudeWatch.sevenDayResetText : "")
                elide: Text.ElideRight
                font.pixelSize: Theme.font.small
                color: Colors.outline
            }
        }

        // Real 5-hour quota, straight from Claude Code (see statusline.sh).
        // Fixed width so the row never shifts as the percentage or the reset
        // time changes width underneath it.
        ColumnLayout {
            Layout.alignment: Qt.AlignTop
            Layout.preferredWidth: 58
            visible: ClaudeWatch.usageKnown
            spacing: 2

            Item {
                id: gauge
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: 42
                implicitHeight: 42

                // The arc is never bound straight to the live value: it is
                // drawn on from empty each time the panel opens, and the
                // number counts along the same curve, so the metric arrives
                // instead of just being there. One source drives both.
                property real drawn: 0

                readonly property bool onScreen: root.reveal > 0.05
                readonly property color ring: ClaudeWatch.usage >= 0.9 ? Colors.errorColor
                    : ClaudeWatch.usage >= 0.7 ? Colors.tertiary
                    : Colors.primary

                property bool animateDraw: true

                onOnScreenChanged: {
                    if (onScreen) {
                        drawn = ClaudeWatch.usage;
                    } else {
                        // Snap back to empty, unanimated, so the next open
                        // always draws on from zero rather than from wherever
                        // the fade-out happened to leave it.
                        animateDraw = false;
                        drawn = 0;
                        animateDraw = true;
                    }
                }

                Connections {
                    target: ClaudeWatch
                    function onUsageChanged() { if (gauge.onScreen) gauge.drawn = ClaudeWatch.usage; }
                }

                Behavior on drawn {
                    enabled: gauge.animateDraw
                    NumberAnimation {
                        duration: Theme.anim.slow + Theme.anim.medium
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.anim.emphasizedDecel
                    }
                }

                scale: ringHover.hovered ? 1.07 : 1

                Behavior on scale {
                    NumberAnimation {
                        duration: Theme.anim.medium
                        easing.type: Easing.OutBack
                        easing.overshoot: Theme.anim.overshoot
                    }
                }

                HoverHandler { id: ringHover }

                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer

                    ShapePath {
                        strokeWidth: 3
                        strokeColor: Qt.alpha(Colors.textOnSurface, ringHover.hovered ? 0.26 : 0.15)
                        fillColor: "transparent"

                        PathAngleArc {
                            centerX: 21; centerY: 21; radiusX: 17; radiusY: 17
                            startAngle: -90; sweepAngle: 360
                        }
                    }

                    ShapePath {
                        strokeWidth: ringHover.hovered ? 4 : 3
                        strokeColor: gauge.ring
                        fillColor: "transparent"
                        capStyle: ShapePath.RoundCap

                        PathAngleArc {
                            centerX: 21; centerY: 21; radiusX: 17; radiusY: 17
                            startAngle: -90
                            sweepAngle: Math.max(gauge.drawn > 0 ? 2 : 0, 360 * gauge.drawn)
                        }
                    }
                }

                Words {
                    anchors.centerIn: parent
                    text: Math.round(gauge.drawn * 100)
                    font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                }
            }

            Words {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                visible: ClaudeWatch.fiveHourResetText !== ""
                text: ClaudeWatch.fiveHourResetText
                font.pixelSize: Theme.font.small - 1
                font.features: { "tnum": 1 }
                color: Colors.outline
            }
        }
    }

    // ---- what's playing ----
    ColumnLayout {
        Layout.fillWidth: true
        visible: Media.active
        spacing: Theme.spacing.xs
        opacity: root.stage(1)
        transform: Translate { y: (1 - root.stage(1)) * 14 }

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.spacing.md

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Words {
                    Layout.fillWidth: true
                    text: Media.title
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    font.weight: Font.DemiBold
                }

                Words {
                    quiet: true
                    Layout.fillWidth: true
                    text: Media.artist
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }
            }

            IconButton {
                implicitWidth: 30
                implicitHeight: 30
                icon: "skip_previous"
                onClicked: Media.previous()
            }

            IconButton {
                implicitWidth: 34
                implicitHeight: 34
                icon: Media.playing ? "pause" : "play_arrow"
                onClicked: Media.togglePlaying()
            }

            IconButton {
                implicitWidth: 30
                implicitHeight: 30
                icon: "skip_next"
                onClicked: Media.next()
            }
        }

        // The synced line, when the track has lyrics.
        Words {
            Layout.fillWidth: true
            visible: Lyrics.synced && Lyrics.currentIndex >= 0
            text: Lyrics.currentIndex >= 0 && Lyrics.currentIndex < Lyrics.lines.length
                ? (Lyrics.lines[Lyrics.currentIndex].text || "♪")
                : ""
            elide: Text.ElideRight
            maximumLineCount: 1
            font.pixelSize: Theme.font.small
            font.weight: Font.DemiBold
            color: Colors.primary
        }

        Words {
            Layout.fillWidth: true
            visible: Lyrics.status === "instrumental"
            text: "Instrumental"
            font.pixelSize: Theme.font.small
            color: Colors.outline
        }
    }

    // ---- ambient readouts + clock, sharing one baseline ----
    RowLayout {
        Layout.fillWidth: true
        Layout.rightMargin: root.reserveRight
        spacing: Theme.spacing.lg
        opacity: root.stage(2)
        transform: Translate { y: (1 - root.stage(2)) * 14 }

        MiniStat {
            icon: "schedule"
            value: SystemInfo.uptime
            valueWidth: 60
            iconSize: Theme.button.iconSize
            valueSize: Theme.font.normal
            muted: false
        }

        MiniStat {
            icon: "swap_vert"
            value: root.formatSpeed(SystemStats.netDown)
            valueWidth: 68
            iconSize: Theme.button.iconSize
            valueSize: Theme.font.normal
            muted: false
        }

        Item { Layout.fillWidth: true }

        MiniStat {
            visible: Battery.available
            icon: Battery.pluggedIn ? "bolt" : "battery_std"
            value: Battery.pluggedIn
                ? (root.formatDuration(Battery.timeToFull) || "Full")
                : root.formatDuration(Battery.timeToEmpty)
            valueWidth: 52
            iconSize: Theme.button.iconSize
            valueSize: Theme.font.normal
            muted: false
        }
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.rightMargin: root.reserveRight
        spacing: Theme.spacing.sm
        opacity: root.stage(3)
        transform: Translate { y: (1 - root.stage(3)) * 14 }

        Words {
            text: Time.time
            font.pixelSize: Theme.font.large
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }

        Words {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignBaseline
            text: Time.date
            elide: Text.ElideRight
            font.pixelSize: Theme.font.small
            color: Colors.outline
        }

        // Weather lives here rather than in the row above: four stats plus
        // the reserved right column came to more than the panel is
        // wide, and the overflow pushed everything right-aligned — the
        // quota ring and the transport controls — clean off the edge.
        MiniStat {
            visible: Weather.enabled && Weather.current !== null
            icon: Weather.current
                ? Weather.describe(Weather.current.code, Weather.current.day).icon
                : "cloud_off"
            value: (Weather.current?.temp ?? "—") + "°"
            valueWidth: 36
            iconSize: Theme.button.iconSize
            valueSize: Theme.font.small
            muted: false
        }
    }
}

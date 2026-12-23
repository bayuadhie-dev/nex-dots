import QtQuick
import QtQuick.Layouts
import qs.components
import qs.services
import qs.theme

// What is playing, in full. The Hub only ever had room for one line and
// three buttons; this is the rest of it — art, a scrubber you can drag,
// the lyrics in step with the track, and which speaker it is coming out of.
ColumnLayout {
    id: root

    property bool active: false

    // Dragging the scrubber has to win over the position updates coming
    // from the player, or the handle fights your thumb all the way.
    property bool scrubbing: false
    property real scrubAt: 0

    readonly property bool hasLyrics: Lyrics.lines.length > 0

    // Lyrics scroll rather than swap. Replacing three strings in place is
    // the cheapest thing to write and the hardest thing to follow — the
    // eye cannot tell a line that advanced from a line that was corrected.
    property real lyricShift: 0

    Connections {
        target: Lyrics

        function onCurrentIndexChanged() {
            if (!root.active || Settings.theme.reduceMotion) return;
            lyricRoll.restart();
        }
    }

    NumberAnimation {
        id: lyricRoll
        target: root
        property: "lyricShift"
        from: 20
        to: 0
        duration: Theme.anim.medium
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Theme.anim.emphasizedDecel
    }

    // A new track gets a beat of its own: the art lands rather than
    // appearing, which is the difference between "it changed" and "it
    // skipped and I missed it".
    property real artPop: 1

    Connections {
        target: Media

        function onTitleChanged() {
            if (Settings.theme.reduceMotion) return;
            artLand.restart();
        }
    }

    NumberAnimation {
        id: artLand
        target: root
        property: "artPop"
        from: 0.84
        to: 1
        duration: Theme.anim.slow
        easing.type: Easing.OutBack
        easing.overshoot: Theme.anim.overshoot
    }

    spacing: Theme.spacing.md

    // ---- nothing playing ----
    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: !Media.active

        ColumnLayout {
            anchors.centerIn: parent
            spacing: Theme.spacing.xs

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: "music_note"
                font.family: Theme.font.icons
                font.pixelSize: 32
                color: Qt.alpha(Colors.textOnSurfaceVariant, 0.45)
            }

            Words {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: Theme.spacing.xs
                text: "Nothing playing"
                font.weight: Font.DemiBold
            }
        }
    }

    // ---- the track ----
    RowLayout {
        Layout.fillWidth: true
        visible: Media.active
        spacing: Theme.spacing.md

        Item {
            implicitWidth: 84
            implicitHeight: 84
            scale: root.artPop

            Cover { anchors.fill: parent; source: Media.artUrl }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            Words {
                Layout.fillWidth: true
                text: Media.title
                elide: Text.ElideRight
                font.pixelSize: Theme.font.large
                font.weight: Font.DemiBold
            }

            Words {
                quiet: true
                Layout.fillWidth: true
                text: Media.artist
                elide: Text.ElideRight
            }

            // Which speaker, and a way to change it without leaving. The
            // row is a button: tapping cycles to the next output, because
            // on this machine the list is laptop, dock, and whatever
            // bluetooth thing is awake.
            Rectangle {
                Layout.topMargin: Theme.spacing.xs
                implicitWidth: outRow.implicitWidth + Theme.spacing.md * 2
                implicitHeight: 28
                radius: height / 2
                visible: Audio.ready && Audio.outputs.length > 0
                color: outMouse.containsMouse ? Colors.surfaceContainerHigh : Colors.surfaceContainer

                Behavior on color {
                    ColorAnimation { duration: Theme.anim.fast }
                }

                RowLayout {
                    id: outRow
                    anchors.centerIn: parent
                    spacing: Theme.spacing.xs

                    Text {
                        text: Audio.outputIcon
                        font.family: Theme.font.icons
                        font.pixelSize: Theme.font.large
                        color: Colors.textOnSurfaceVariant
                    }

                    Words {
                        quiet: true
                        text: Audio.outputName
                        elide: Text.ElideRight
                        Layout.maximumWidth: 150
                    }
                }

                MouseArea {
                    id: outMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        const list = Audio.outputs;
                        if (list.length < 2) return;
                        const at = list.findIndex(n => n === Audio.sink);
                        Audio.setOutput(list[(at + 1) % list.length]);
                    }
                }
            }
        }
    }

    // ---- scrubber ----
    ColumnLayout {
        Layout.fillWidth: true
        visible: Media.active && Media.length > 0
        spacing: 0

        Slider {
            id: seek
            Layout.fillWidth: true
            trackHeight: 6
            // While you drag, the handle follows you; the rest of the time
            // it follows the player.
            value: root.scrubbing ? root.scrubAt : Media.progress
            animated: !root.scrubbing

            onPressedChanged: {
                if (pressed) {
                    root.scrubAt = value;
                    root.scrubbing = true;
                } else {
                    Media.seekTo(value);
                    root.scrubbing = false;
                }
            }
            onMoved: if (root.scrubbing) root.scrubAt = value;
        }

        RowLayout {
            Layout.fillWidth: true

            Words {
                quiet: true
                text: Media.formatTime((root.scrubbing ? root.scrubAt : Media.progress) * Media.length)
            }

            Item { Layout.fillWidth: true }

            Words {
                text: Media.formatTime(Media.length)
                font.pixelSize: Theme.font.small
                color: Colors.outline
            }
        }
    }

    // ---- lyrics ----
    //
    // Three lines, not a scrolling wall: the one you are on, and one either
    // side for context. A full lyric sheet belongs in a lyrics app; what a
    // notch is for is knowing where you are in the song at a glance.
    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: Media.active
        clip: true

        ColumnLayout {
            anchors.centerIn: parent
            width: parent.width
            spacing: Theme.spacing.xs
            transform: Translate { y: root.lyricShift }

            Repeater {
                model: 3

                Words {
                    id: lyric

                    required property int index

                    readonly property int line: Lyrics.currentIndex + index - 1
                    readonly property bool now: index === 1
                    readonly property bool real: line >= 0
                        && line < Lyrics.lines.length

                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    visible: root.hasLyrics
                    text: Lyrics.lines[line]?.text ?? ""
                    font.pixelSize: now ? Theme.font.normal : Theme.font.small
                    font.weight: now ? Font.DemiBold : Font.Normal
                    // The line arriving from below is still catching up, so
                    // it comes in dimmer than the one it is replacing.
                    opacity: now ? 1 : 1 - root.lyricShift / 30
                    color: now ? Colors.textOnSurface
                        : Qt.alpha(Colors.textOnSurfaceVariant,
                            lyricSeek.containsMouse ? 0.9 : 0.55)

                    Behavior on font.pixelSize {
                        NumberAnimation { duration: Theme.anim.fast }
                    }

                    Behavior on color {
                        ColorAnimation { duration: Theme.anim.fast }
                    }

                    // Lyrics you can steer by: the service already knows
                    // each line's timestamp, so a line is a seek target and
                    // there was no reason for it to be dead text.
                    MouseArea {
                        id: lyricSeek
                        anchors.fill: parent
                        anchors.topMargin: -3
                        anchors.bottomMargin: -3
                        enabled: lyric.real && Lyrics.synced
                        hoverEnabled: true
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: Lyrics.seekToLine(lyric.line)
                    }
                }
            }

            // Says which of the three silences this is: no match found, a
            // lookup still running, or a track with no timings.
            Words {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                visible: !root.hasLyrics
                text: Lyrics.status === "loading" ? "Looking for lyrics…"
                    : Lyrics.status === "none" ? "No lyrics for this one"
                    : "Lyrics aren't timed for this track"
                font.pixelSize: Theme.font.small
                color: Qt.alpha(Colors.textOnSurfaceVariant, 0.7)
            }
        }
    }

    // ---- transport ----
    RowLayout {
        Layout.fillWidth: true
        visible: Media.active
        spacing: Theme.spacing.sm

        Text {
            text: Audio.icon
            font.family: Theme.font.icons
            font.pixelSize: Theme.button.iconSize
            color: Colors.textOnSurfaceVariant

            MouseArea {
                anchors.fill: parent
                anchors.margins: -6
                cursorShape: Qt.PointingHandCursor
                onClicked: Audio.toggleMute()
            }
        }

        Slider {
            Layout.preferredWidth: 90
            trackHeight: 6
            value: Audio.volume
            onMoved: Audio.setVolume(value)
        }

        Item { Layout.fillWidth: true }

        IconButton {
            icon: "skip_previous"
            enabled: Media.player?.canGoPrevious ?? false
            onClicked: Media.previous()
        }

        PlayButton {
            playing: Media.playing
            size: Theme.button.playSizeSmall
            iconSize: Theme.button.playIconSizeSmall
            onClicked: Media.togglePlaying()
        }

        IconButton {
            icon: "skip_next"
            enabled: Media.player?.canGoNext ?? false
            onClicked: Media.next()
        }
    }
}

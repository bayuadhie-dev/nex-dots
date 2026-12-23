import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.services
import qs.theme

// The Activity Bar, opened: a glass media card tinted with the album art's colour.
Item {
    id: root

    readonly property color tint: {
        const cs = quant.colors;
        if (!cs || cs.length === 0) return "#2b3038";   // no readable art: the dark card
        // Pick the most saturated swatch that isn't near-black or near-white
        let best = cs[0], score = -1;
        for (const c of cs) {
            const s = c.hsvSaturation * (1 - Math.abs(c.hsvValue - 0.62));
            if (s > score) { score = s; best = c; }
        }
        return best;
    }
    readonly property color tintTop: Qt.hsva(tint.hsvHue, Math.min(1, tint.hsvSaturation * 0.85 + (tint.hsvSaturation > 0.25 ? 0.1 : 0)), Math.min(1, Math.max(tint.hsvSaturation > 0.25 ? 0.55 : 0.2, tint.hsvValue * 1.12)), 0.94)
    readonly property color tintBottom: Qt.hsva(tint.hsvHue, Math.min(1, tint.hsvSaturation + (tint.hsvSaturation > 0.25 ? 0.1 : 0)), Math.max(0.12, tint.hsvValue * 0.55), 0.96)
    property bool dragging: false
    property real dragFraction: 0
    property real morph: 1               // 0 = still the capsule, 1 = the full card
    property real cornerRadius: 28
    readonly property real reveal: Math.max(0, Math.min(1, (morph - 0.45) / 0.55))

    implicitWidth: 440
    implicitHeight: 212

    // Players like mpv hand over the cover as a data: URL, which the quantizer can't
    // read; decode those to a cache file first so the card can still take its colour.
    property string artFile: ""
    readonly property string artSource: Media.artUrl.startsWith("data:") ? artFile : Media.artUrl
    Connections {
        target: Media
        function onArtUrlChanged() { root.decodeArt(); }
    }
    Component.onCompleted: decodeArt()
    function decodeArt() {
        if (!Media.artUrl.startsWith("data:")) return;
        const out = Quickshell.cacheDir + "/luna-art-" + Media.artUrl.length + ".img";
        decoder.out = out;
        decoder.command = ["sh", "-c", "printf %s \"$1\" | cut -d, -f2- | base64 -d > \"$2\"", "sh", Media.artUrl, out];
        decoder.running = true;
    }
    Process {
        id: decoder
        property string out: ""
        onExited: code => { if (code === 0) root.artFile = "file://" + out; }
    }

    ColorQuantizer {
        id: quant
        source: root.artSource
        depth: 3
        rescaleSize: 64
    }

    RectangularShadow {
        anchors.fill: card
        radius: card.radius
        blur: 34
        offset.y: 8
        color: Qt.rgba(0, 0, 0, 0.35)
    }

    Rectangle {
        id: card
        anchors.fill: parent
        radius: root.cornerRadius
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.28)
        gradient: Gradient {
            GradientStop { position: 0; color: root.tintTop; Behavior on color { ColorAnimation { duration: 700 } } }
            GradientStop { position: 1; color: root.tintBottom; Behavior on color { ColorAnimation { duration: 700 } } }
        }

        // Inner rim, the "glass edge" of the original
        Rectangle {
            anchors.fill: parent
            anchors.margins: 6
            radius: Math.max(0, parent.radius - 6)
            opacity: root.reveal
            color: "transparent"
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.14)
        }
    }

    // Content keeps its full size and is revealed from the capsule's corner,
    // coming out of a blur as the card finishes growing
    Item {
        id: content
        width: root.implicitWidth
        height: root.implicitHeight
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        opacity: root.reveal
        visible: opacity > 0
        layer.enabled: root.reveal < 1
        layer.effect: MultiEffect {
            blurEnabled: true
            blurMax: 40
            blur: 1 - root.reveal
        }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 22
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            spacing: 16

            ClippingRectangle {
                Layout.preferredWidth: 84
                Layout.preferredHeight: 84
                radius: 10
                color: Qt.rgba(0, 0, 0, 0.2)
                Image {
                    anchors.fill: parent
                    source: Media.artUrl
                    fillMode: Image.PreserveAspectCrop
                    sourceSize: Qt.size(256, 256)
                    asynchronous: true
                }
                LIcon {
                    anchors.centerIn: parent
                    visible: Media.artUrl === ""
                    name: "music_note"; size: 36; color: Qt.rgba(1, 1, 1, 0.7)
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                LText {
                    Layout.fillWidth: true
                    text: Media.title
                    font.pixelSize: 22
                    font.weight: Font.Bold
                }
                LText {
                    Layout.fillWidth: true
                    text: Media.artist
                    color: Qt.rgba(1, 1, 1, 0.72)
                    font.pixelSize: 15
                }
                LText {
                    Layout.fillWidth: true
                    text: Media.player?.identity ?? ""
                    color: Qt.rgba(1, 1, 1, 0.5)
                    font.pixelSize: 12
                    visible: text !== ""
                }
            }

            LButton {
                Layout.alignment: Qt.AlignTop
                width: 30; height: 30
                icon: "open_in_new"; iconSize: 16
                tint: Qt.rgba(1, 1, 1, 0.8)
                onClicked: { GlobalStates.closePopups(); Media.raise(); }
            }
        }

        // Progress: seekable, with times either side
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            LText {
                text: Media.formatTime(root.dragging ? root.dragFraction * Media.length : Media.position)
                font.pixelSize: 12
                font.features: ({ "tnum": 1 })
                color: Qt.rgba(1, 1, 1, 0.8)
            }

            Item {
                Layout.fillWidth: true
                height: 18
                readonly property real frac: root.dragging ? root.dragFraction : Media.progress

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width; height: 6; radius: 3
                    color: Qt.rgba(0, 0, 0, 0.25)
                    Rectangle {
                        width: parent.width * Math.max(0, Math.min(1, parent.parent.frac))
                        height: parent.height; radius: 3
                        color: "white"
                    }
                }
                Rectangle {
                    x: parent.width * Math.max(0, Math.min(1, parent.frac)) - width / 2
                    anchors.verticalCenter: parent.verticalCenter
                    width: seek.containsMouse || root.dragging ? 16 : 12
                    height: width; radius: width / 2
                    color: "white"
                    border.width: 3
                    border.color: Qt.rgba(1, 1, 1, 0.5)
                    Behavior on width { NumberAnimation { duration: Ink.fast } }
                }
                MouseArea {
                    id: seek
                    anchors.fill: parent
                    anchors.margins: -6
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    enabled: Media.player?.canSeek ?? false
                    function frac(x) { return Math.max(0, Math.min(1, (x - 6) / (width - 12))); }
                    onPressed: m => { root.dragging = true; root.dragFraction = frac(m.x); }
                    onPositionChanged: m => { if (pressed) root.dragFraction = frac(m.x); }
                    onReleased: { Media.seekTo(root.dragFraction); root.dragging = false; }
                }
            }

            LText {
                text: Media.formatTime(Media.length)
                font.pixelSize: 12
                font.features: ({ "tnum": 1 })
                color: Qt.rgba(1, 1, 1, 0.8)
            }
        }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 26
            LButton { width: 44; height: 44; icon: "skip_previous"; iconSize: 32; filled: true; onClicked: Media.previous() }
            LButton {
                width: 54; height: 54
                icon: Media.playing ? "pause" : "play_arrow"
                iconSize: 38; filled: true
                base: Qt.rgba(1, 1, 1, 0.16)
                onClicked: Media.togglePlaying()
            }
            LButton { width: 44; height: 44; icon: "skip_next"; iconSize: 32; filled: true; onClicked: Media.next() }
        }
    }
    }
}

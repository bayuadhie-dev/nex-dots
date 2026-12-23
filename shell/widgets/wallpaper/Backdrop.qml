import QtQuick
import QtMultimedia
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.services
import qs.theme

// The wallpaper: two layers that take turns. The new one is loaded under cover of the
// old and then uncovered by a mask, so a slow picture never shows as a black screen.
Variants {
    model: Quickshell.screens

    PanelWindow {
        id: win
        required property ShellScreen modelData

        screen: modelData
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "black"
        WlrLayershell.layer: WlrLayer.Background
        WlrLayershell.namespace: "quickshell:backdrop"

        // clicks go through to the desktop, except on the eye while there is one
        mask: Region { item: eye.active ? hit : null }

        readonly property bool covered: Settings.wallpaper.pauseOnFullscreen && (Hyprland.monitorFor(modelData)?.activeWorkspace?.hasFullscreen ?? false)
        readonly property bool awake: !Settings.wallpaper.paused && !Lock.wanted && !covered && !(Settings.wallpaper.pauseOnBattery && Battery.available && !Battery.pluggedIn)

        // ── changing ──
        property var top_: one
        property var under: two
        property real shown: 1                  // how far the top one has been uncovered
        readonly property string want: Settings.ready ? Wallpaper.current : ""
        onWantChanged: load(want)
        function load(path) {
            if (path === "" || (top_.path === path && shown === 1)) return;
            if (shown < 1) { uncover.stop(); shown = 1; }
            const next = under;
            under = top_;
            top_ = next;
            shown = 0;
            top_.path = "";
            top_.path = path;
        }
        function start() {
            if (shown > 0 || uncover.running) return;
            if (Settings.wallpaper.transition === "none" || Settings.theme.reduceMotion || under.path === "") { shown = 1; under.path = ""; }
            else uncover.restart();
        }
        NumberAnimation {
            id: uncover
            target: win; property: "shown"; from: 0; to: 1
            duration: Settings.wallpaper.transition === "fade" ? 700 : 1200
            easing.type: Easing.InOutCubic
            onFinished: win.under.path = ""
        }
        Connections { target: Wallpaper; function onReplayRequested() { const p = win.top_.path; win.under.path = p; win.shown = 0; uncover.restart(); } }

        component Layer: Item {
            id: layer
            property string path: ""
            readonly property bool film: Wallpaper.isVideo(path)
            anchors.fill: parent
            visible: path !== ""
            z: win.top_ === layer ? 1 : 0
            layer.enabled: win.top_ === layer && win.shown < 1
            layer.effect: ShaderEffect {
                property real shown: win.shown
                property int kind: Math.max(0, ["fade", "wipe", "circle", "blinds"].indexOf(Settings.wallpaper.transition))
                property real aspect: win.width / win.height
                fragmentShader: Qt.resolvedUrl("../../shaders/uncover.frag.qsb")
            }
            Image {
                anchors.fill: parent
                source: layer.film ? "" : Wallpaper.url(layer.path)
                sourceSize: Qt.size(win.width * (win.modelData?.devicePixelRatio ?? 1), 0)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                onStatusChanged: if (win.top_ === layer && (status === Image.Ready || status === Image.Error)) win.start()
            }
            Loader {
                anchors.fill: parent
                active: layer.film
                sourceComponent: Video {
                    source: Wallpaper.url(layer.path)
                    loops: MediaPlayer.Infinite
                    fillMode: VideoOutput.PreserveAspectCrop
                    muted: true
                    readonly property bool go: win.awake
                    onGoChanged: if (go) play(); else pause()
                    Component.onCompleted: play()
                    onPlaybackStateChanged: if (playbackState === MediaPlayer.PlayingState) { if (win.top_ === layer) win.start(); if (!go) pause(); }
                    onErrorOccurred: if (win.top_ === layer) win.start()
                }
            }
        }
        Layer { id: one }
        Layer { id: two }

        // ── the living eye ──
        Loader {
            id: eye
            anchors.fill: parent
            z: 2
            active: Settings.wallpaper.liveEye && win.awake
            sourceComponent: AsciiEye {
                screenX: win.modelData?.x ?? 0
                screenY: win.modelData?.y ?? 0
                live: win.awake
                stage: Settings.wallpaper.eyeStage
            }
        }
        // a click goes to the next stage, three quick ones let it storm
        MouseArea {
            id: hit
            anchors.centerIn: parent
            z: 3
            enabled: eye.active
            width: Math.min(win.width, win.height) * 0.9; height: width * 0.88
            property int quick: 0
            Timer { id: pause; interval: 480; onTriggered: hit.quick = 0 }
            onClicked: {
                pause.restart();
                if (++quick >= 3) { quick = 0; eye.item?.stormNow(); }
                Settings.wallpaper.eyeStage = Settings.wallpaper.eyeStage % 6 + 1;
            }
        }
    }
}

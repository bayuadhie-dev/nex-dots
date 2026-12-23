//@ pragma UseQApplication
import QtQuick
import Quickshell
import Quickshell.Wayland

// Draws every heavy shader once, on a few pixels nobody sees, then leaves. The graphics driver
// keeps what it built on disk, so the shell doesn't have to stand still for it later.
// Its own process on purpose: the driver blocks whoever asks. Started by services/Warmup.qml.
ShellRoot {
    PanelWindow {
        id: win
        readonly property var all: Quickshell.env("NEX_WARM") === "cosmos" ? ["cosmos", "city", "nexus"] : ["atrium/trace", "atrium/smooth", "atrium/show", "hole"]
        property int at: 0
        property int frames: 0
        property real since: Date.now()

        implicitWidth: 2
        implicitHeight: 2
        anchors { left: true; bottom: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        mask: Region {}
        WlrLayershell.layer: WlrLayer.Background
        WlrLayershell.namespace: "quickshell:nex-warm"

        ShaderEffectSource { id: none; sourceItem: Rectangle { width: 4; height: 4; color: "black" } width: 1; height: 1; visible: false }
        ShaderEffect {
            id: one
            anchors.fill: parent
            // the pictures the shaders look at; what is in them doesn't matter here
            property var light: none
            property var scene: none
            property var atlas: none
            property var digits: none
            property var src: none
            property var source: none
            fragmentShader: Quickshell.shellDir + "/shaders/" + win.all[win.at] + ".frag.qsb"
        }
        FrameAnimation {
            running: true
            onTriggered: {
                if (++win.frames < 4) return;
                console.info("warm: " + win.all[win.at] + " " + (Date.now() - win.since) + " ms");
                win.since = Date.now();
                win.frames = 0;
                if (win.at + 1 < win.all.length) win.at++;
                else Qt.quit();
            }
        }
    }
}

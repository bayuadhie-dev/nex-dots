import QtQuick
import QtQuick.Shapes
import Quickshell.Widgets
import qs.components
import qs.services
import qs.theme

// A bead of the notch's own surface pulls out sideways, carries something
// worth a glance, and falls back in. Used for the weekly quota (to the
// right) and for app notifications (to the left).
//
// The motion is deliberately not one tween: a drop under surface tension
// resists, breaks, overshoots, then is pulled home. Each of those is its own
// segment below, which is what keeps it from reading as a sliding circle.
Item {
    id: root

    // -1 leaves from the left cap, +1 from the right.
    property int direction: 1
    property int holdDuration: Theme.notch.dropletHold

    // The pill's end cap — a true semicircle, so the neck can meet it
    // exactly (see Metaball).
    property real pillWidth: 0
    property real pillHeight: Theme.bar.height
    property color surface: "white"
    // Suppressed while the notch is open; it belongs to the collapsed state.
    property bool allowed: true

    readonly property real anchorRadius: pillHeight / 2
    readonly property real headroom: Theme.notch.dropletReach + Theme.notch.dropletRadius * 2
    // Local origin sits `headroom` left of the pill when leaving leftward.
    readonly property real pillLeft: direction < 0 ? headroom : 0
    readonly property real anchorX: direction < 0 ? pillLeft + anchorRadius
                                                  : pillLeft + pillWidth - anchorRadius
    readonly property real centerY: pillHeight / 2

    // Warning light in the end cap, lit before anything leaves.
    property color accent: Colors.errorColor
    property real glow: 0

    // Carries either a figure or an app icon, depending on who sent it out.
    property string label: ""
    property string iconSource: ""
    property real travel: 0        // 0 = merged, 1 = furthest out
    property real dropScale: 0
    property real squash: 1        // >1 stretched along travel, <1 flattened

    readonly property real reach: anchorRadius + Theme.notch.dropletReach
    readonly property real dropRadius: Theme.notch.dropletRadius * dropScale
    readonly property bool busy: timeline.running

    function play(text, icon) {
        label = text ?? "";
        iconSource = icon ?? "";
        timeline.restart();
    }

    visible: busy
    implicitHeight: pillHeight

    // A lit strip that follows the pill's own edge: around this end's cap,
    // then along the bottom rim, fading out before it reaches the other end's
    // light. Drawn as a band between the pill outline and an inset copy of
    // it, so it traces the oval exactly rather than washing across the face.
    Shape {
        id: rim
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        opacity: root.glow
        visible: opacity > 0.01

        // Cap geometry for this end, and how far along the bottom to run.
        readonly property real r: root.anchorRadius
        readonly property real cx: root.anchorX
        readonly property real bottomY: root.pillHeight
        readonly property real runEnd: cx - root.direction * Math.max(0, root.pillWidth * Theme.notch.glowSpread - r)
        // Outer arc starts at the tip and sweeps down to the lowest point.
        readonly property real startAngle: root.direction < 0 ? 180 : 0
        readonly property real sweep: root.direction < 0 ? -90 : 90

        ShapePath {
            strokeWidth: -1
            fillRule: ShapePath.WindingFill

            fillGradient: RadialGradient {
                centerX: rim.cx
                centerY: rim.bottomY
                centerRadius: Math.max(rim.r * 1.2, Math.abs(rim.runEnd - rim.cx) + rim.r)
                focalX: centerX
                focalY: centerY
                focalRadius: 0

                GradientStop { position: 0.00; color: Qt.alpha(root.accent, 0.95) }
                GradientStop { position: 0.28; color: Qt.alpha(root.accent, 0.80) }
                GradientStop { position: 0.52; color: Qt.alpha(root.accent, 0.55) }
                GradientStop { position: 0.72; color: Qt.alpha(root.accent, 0.30) }
                GradientStop { position: 0.88; color: Qt.alpha(root.accent, 0.12) }
                GradientStop { position: 1.00; color: Qt.alpha(root.accent, 0) }
            }

            // Outer edge: the pill's own outline.
            startX: rim.cx + root.direction * rim.r
            startY: rim.r

            PathAngleArc {
                centerX: rim.cx
                centerY: rim.r
                radiusX: rim.r
                radiusY: rim.r
                startAngle: rim.startAngle
                sweepAngle: rim.sweep
            }
            PathLine { x: rim.runEnd; y: rim.bottomY }

            // Step inward and come back, giving the strip its thickness.
            PathLine { x: rim.runEnd; y: rim.bottomY - Theme.notch.glowThickness }
            PathLine { x: rim.cx; y: rim.bottomY - Theme.notch.glowThickness }

            PathAngleArc {
                centerX: rim.cx
                centerY: rim.r
                radiusX: rim.r - Theme.notch.glowThickness
                radiusY: rim.r - Theme.notch.glowThickness
                startAngle: 90
                sweepAngle: -rim.sweep
            }
            PathLine {
                x: rim.cx + root.direction * rim.r
                y: rim.r
            }
        }
    }

    Metaball {
        anchors.fill: parent
        color: root.surface

        anchorX: root.anchorX
        anchorY: root.centerY
        anchorRadius: root.anchorRadius

        dropX: root.anchorX + root.direction * root.reach * root.travel
        dropY: root.centerY
        // Squash is applied as a radius wobble; a real drop is never a
        // perfect circle while it is still moving.
        dropRadius: root.dropRadius * root.squash
    }

    // Contents only appear once the bead is clear of the neck, otherwise
    // they would be drawn over a shape that is still half pill.
    Item {
        x: root.anchorX + root.direction * root.reach * root.travel - width / 2
        y: root.centerY - height / 2
        width: Theme.notch.dropletRadius * 2
        height: width
        opacity: Math.max(0, Math.min(1, (root.travel - 0.35) / 0.3))

        Words {
            anchors.centerIn: parent
            visible: root.iconSource === ""
            text: root.label
            font.pixelSize: Theme.font.small
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }

        IconImage {
            anchors.centerIn: parent
            visible: root.iconSource !== ""
            implicitSize: Theme.button.iconSize
            source: root.iconSource
        }
    }

    SequentialAnimation {
        id: timeline

        // 0 — the end cap lights and blinks: something is coming. Nothing
        // moves yet, which is what makes the drop feel announced rather
        // than sprung on you.
        NumberAnimation {
            target: root; property: "glow"; from: 0; to: 1
            duration: 200
            easing.type: Easing.OutSine
        }

        SequentialAnimation {
            loops: 3
            NumberAnimation { target: root; property: "glow"; to: 0.18; duration: 250; easing.type: Easing.InOutSine }
            NumberAnimation { target: root; property: "glow"; to: 1; duration: 250; easing.type: Easing.InOutSine }
        }

        // Settle to a steady burn for the flight itself.
        ParallelAnimation {
            NumberAnimation { target: root; property: "glow"; to: 0.75; duration: 180; easing.type: Easing.InOutSine }
            PauseAnimation { duration: 180 }
        }

        // 1 — the surface bulges before anything leaves it.
        ParallelAnimation {
            NumberAnimation {
                target: root; property: "dropScale"; from: 0.35; to: 0.78
                duration: 150
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.anim.emphasizedDecel
            }
            NumberAnimation {
                target: root; property: "travel"; from: 0; to: 0.22
                duration: 150
                easing.type: Easing.OutSine
            }
            NumberAnimation {
                target: root; property: "squash"; from: 1; to: 1.18
                duration: 150
            }
        }

        // 2 — tension resists: it stretches out slowly, the neck thinning.
        ParallelAnimation {
            NumberAnimation {
                target: root; property: "travel"; to: 0.74
                duration: 260
                easing.type: Easing.InOutSine
            }
            NumberAnimation {
                target: root; property: "dropScale"; to: 1
                duration: 260
            }
            NumberAnimation {
                target: root; property: "squash"; to: 0.9
                duration: 260
            }
        }

        // 3 — snap: the neck lets go and the freed drop springs onward.
        ParallelAnimation {
            NumberAnimation {
                target: root; property: "travel"; to: 1
                duration: 190
                easing.type: Easing.OutBack
                easing.overshoot: 2.1
            }
            SequentialAnimation {
                NumberAnimation { target: root; property: "squash"; to: 1.14; duration: 90; easing.type: Easing.OutSine }
                NumberAnimation { target: root; property: "squash"; to: 0.95; duration: 100; easing.type: Easing.InOutSine }
            }
        }

        // 4 — it rings out, the way a freed drop settles into a sphere.
        SequentialAnimation {
            NumberAnimation { target: root; property: "squash"; to: 1.05; duration: 110; easing.type: Easing.InOutSine }
            NumberAnimation { target: root; property: "squash"; to: 0.98; duration: 95; easing.type: Easing.InOutSine }
            NumberAnimation { target: root; property: "squash"; to: 1; duration: 80; easing.type: Easing.InOutSine }
        }

        // 5 — held out just long enough to be read.
        PauseAnimation { duration: root.holdDuration }

        // 6 — drawn back; the neck reforms on contact and it is absorbed.
        ParallelAnimation {
            NumberAnimation {
                target: root; property: "travel"; to: 0
                duration: 360
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.anim.emphasizedAccel
            }
            NumberAnimation {
                target: root; property: "squash"; to: 1.12
                duration: 360
                easing.type: Easing.InSine
            }
            SequentialAnimation {
                PauseAnimation { duration: 190 }
                NumberAnimation {
                    target: root; property: "dropScale"; to: 0
                    duration: 170
                    easing.type: Easing.InSine
                }
            }
        }

        // 7 — the pill takes the impact and the light goes out.
        ParallelAnimation {
            NumberAnimation { target: root; property: "squash"; to: 1; duration: 220 }
            NumberAnimation {
                target: root; property: "glow"; to: 0
                duration: 320
                easing.type: Easing.InSine
            }
        }

        ScriptAction { script: root.landed() }
    }

    signal landed()

    // Hovering mid-flight means the panel is taking over — stand down.
    onAllowedChanged: if (!allowed && timeline.running) {
        timeline.stop();
        travel = 0;
        dropScale = 0;
        squash = 1;
        glow = 0;
    }
}

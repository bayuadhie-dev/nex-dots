import QtQuick
import Quickshell
import qs.services

// The live wallpaper: a procedural eyeball drawn entirely in ASCII, looking
// at wherever the pointer actually is.
//
// The film version of this scene renders at about 4.6 fps in Python, which
// is why it ships as a fixed MP4 with a scripted cursor path. Moving the
// whole thing into a fragment shader is what makes it answer the real
// pointer at frame rate.
Item {
    id: root

    // Compositor coordinates of this screen, so the global pointer can be
    // brought into item space.
    property real screenX: 0
    property real screenY: 0
    property bool live: true

    // Character cell. Smaller is denser and costs more fill.
    //
    // At 8x16 the eye spanned about 97 cells, which left the iris roughly
    // 25 across — too few for radial fibres to read as anything but noise.
    // The reference render gets ~154 columns across a narrower picture.
    property int cellW: 6
    property int cellH: 12

    // 0 plain crimson, 1..3 tomoe, 4 Mangekyo. The fifth Sharingan stage
    // is not a fifth pattern — it is two Mangekyo eyes at once, so it is
    // handled a level up by instantiating two of these.
    property int stage: 4
    // Kakashi's pinwheel and Obito's are mirror images of each other.
    property real mirror: 1

    // The eye itself reacts: a hard swell as the power lands, settling
    // back over the length of the awakening. A pattern that changes while
    // the eye holds perfectly still reads as a texture swap.
    property real punch: 0
    readonly property real eyeRadius:
        Math.min(width, height) * 0.60 * (1 + punch * 0.16)

    // Only ask the compositor for pointer readings while actually visible.
    onLiveChanged: live ? Pointer.watch() : Pointer.unwatch()
    // One handler each: QML takes a single Component.onCompleted per
    // object, and a second declaration costs you the first.
    Component.onCompleted: {
        bleed = bleedTarget;          // tanpa transisi saat mata pertama muncul
        if (live) Pointer.watch();
        SystemStats.users++;          // wakes the stats poller
    }
    Component.onDestruction: {
        if (live) Pointer.unwatch();
        SystemStats.users--;
    }

    // ---- blinking --------------------------------------------------------
    //
    // Driven in QML rather than in the shader: a blink is an event with a
    // rhythm, and a shader has no memory to hold one.
    //
    // When two of these are shown together the pair must blink as one
    // face. Each instance used to run its own randomised timer, so the two
    // eyes blinked seconds apart — which is the single most unsettling
    // thing a pair of eyes can do. Set `ownBlink` false and drive `blink`
    // from the parent to tie them together.
    property bool ownBlink: true
    property real blink: 0

    SequentialAnimation {
        id: blinkOnce
        // Shutting is quicker than opening, as it is in life, and the whole
        // thing stays well under a third of a second.
        NumberAnimation { target: root; property: "blink"; to: 1; duration: 85; easing.type: Easing.InQuad }
        NumberAnimation { target: root; property: "blink"; to: 0; duration: 165; easing.type: Easing.OutQuad }
        // Blinks are not always singles.
        ScriptAction {
            script: {
                root.sinceBlink = 0;
                if (Math.random() < 0.18) blinkTwice.restart();
            }
        }
    }

    SequentialAnimation {
        id: blinkTwice
        PauseAnimation { duration: 90 }
        NumberAnimation { target: root; property: "blink"; to: 1; duration: 80; easing.type: Easing.InQuad }
        NumberAnimation { target: root; property: "blink"; to: 0; duration: 160; easing.type: Easing.OutQuad }
    }

    Timer {
        running: root.live && root.visible && root.ownBlink
        repeat: true
        // Never on a fixed beat — a metronome blink reads as a broken loop.
        interval: 2600 + Math.random() * 5200
        onTriggered: {
            blinkOnce.restart();
            interval = 2600 + Math.random() * 5200;
        }
    }

    // Lets a parent fire the shared blink on both eyes at once.
    function blinkNow() { blinkOnce.restart(); }

    // --- tears -----------------------------------------------------------
    //
    // The eye waters. Not decoration: a real eye waters when it is tired
    // and when it has held too long without a blink, both of which this
    // one already tracks. Slow — a bead takes seconds to well up, break,
    // and run — so it stays an event you notice rather than a loop.
    property real tear: 0

    SequentialAnimation {
        id: tearRun
        NumberAnimation {
            target: root; property: "tear"
            from: 0; to: 0.2
            duration: 1400                       // welling at the lid margin
            easing.type: Easing.OutQuad
        }
        // A tear does not fall until it is heavy enough, so it sits.
        PauseAnimation { duration: 700 }
        NumberAnimation {
            target: root; property: "tear"
            to: 1
            duration: 2600                       // breaking and running down
            easing.type: Easing.InQuad
        }
        ScriptAction { script: root.tear = 0; }
    }

    Timer {
        running: root.live && root.visible
        repeat: true
        interval: 9000
        onTriggered: {
            if (tearRun.running) return;
            // Tired eyes water, and so do eyes that have stared. Both
            // readings are already on hand, so the trigger costs nothing.
            const stared = Math.min(1, root.sinceBlink / 9000);
            // An open Mangekyo bleeds on its own, not only when it changes.
            const strain = root.stage >= 4 ? 0.26 : 0.0;
            if (Math.random() < 0.10 + root.fatigue * 0.22 + stared * 0.12 + strain)
                tearRun.restart();
        }
    }

    // How long since the last blink — feeds the tear trigger above.
    property real sinceBlink: 0

    // --- bleeding ---------------------------------------------------------
    //
    // The Rinnegan does not stop. This is a held state rather than another
    // one-shot like `tear`, because a one-shot always ends by going back to
    // zero and the streak would wipe itself off every few seconds. It runs
    // down over a few seconds when the eye opens, and dries back up if the
    // eye is stepped down again.
    property real bleed: 0
    readonly property real bleedTarget: stage >= 6 ? 1 : 0
    Behavior on bleed {
        NumberAnimation {
            duration: root.bleedTarget > 0 ? 3400 : 1600
            easing.type: root.bleedTarget > 0 ? Easing.OutCubic : Easing.InCubic
        }
    }
    onBleedTargetChanged: bleed = bleedTarget

    // The pattern turns slowly, and faster for a beat whenever the stage
    // changes — a Sharingan that spins up is the whole tell of it waking.
    // Base turn plus a burst. They are separate so the burst can be
    // thrown away afterwards without the steady rotation jumping: it ends
    // on a whole number of turns, which lands exactly where it started.
    property real baseSpin: 0
    property real spinExtra: 0
    readonly property real spin: baseSpin + spinExtra
    property real evolve: 0
    property real glitch: 0
    property real spinRate: 0.22

    // The vortex storm. Hits hard and decays slowly, because a glitch that
    // fades at the same rate it arrived reads as a dissolve, not a fault.
    SequentialAnimation {
        id: storm

        NumberAnimation {
            target: root; property: "glitch"; to: 1
            duration: 70
            easing.type: Easing.OutQuad
        }
        NumberAnimation {
            target: root; property: "glitch"; to: 0
            duration: 1700
            easing.type: Easing.OutQuad
        }
    }

    function stormNow() { if (!Settings.theme.reduceMotion) storm.restart(); }

    // The awakening: the pattern spins up, a ring of light travels out
    // through the iris, and it settles into the new stage.
    SequentialAnimation {
        id: awaken

        ParallelAnimation {
            NumberAnimation {
                target: root; property: "spinExtra"; from: 0; to: 12.566370
                duration: 1100
                easing.type: Easing.OutCubic
            }
            SequentialAnimation {
                NumberAnimation {
                    target: root; property: "punch"; from: 0; to: 1
                    duration: 150
                    easing.type: Easing.OutQuad
                }
                NumberAnimation {
                    target: root; property: "punch"; to: 0
                    duration: root.stage >= 6 ? 2050 : 900
                    easing.type: Easing.OutElastic
                    easing.amplitude: 0.6
                    easing.period: 0.9
                }
            }
            NumberAnimation {
                target: root; property: "evolve"; from: 0.02; to: 0.99
                // The Rinnegan gets a longer wake: its awakening is rings
                // spreading over the whole eyeball, and three of them need
                // room to cross it one after another.
                duration: root.stage >= 6 ? 2200 : 850
                easing.type: root.stage >= 6 ? Easing.Linear : Easing.OutQuad
            }
        }
        // Two whole turns, so dropping the burst is invisible.
        ScriptAction { script: { root.spinExtra = 0; root.evolve = 0; } }
    }

    onStageChanged: {
        if (!live || Settings.theme.reduceMotion)
            return;
        awaken.restart();
        // Every awakening costs the eye something. From the Mangekyo up
        // that debt is paid in blood, which is the one thing everybody
        // remembers about those eyes -- and waiting on the idle timer to
        // roll it meant you could watch for a minute and never see one.
        bleedAfter.restart();
    }

    Timer {
        id: bleedAfter
        interval: 900
        onTriggered: if (root.stage >= 1 && !tearRun.running) tearRun.restart()
    }

    NumberAnimation on baseSpin {
        running: root.live && root.visible
        loops: Animation.Infinite
        from: 0
        to: 6.2831853
        duration: Math.round(6.2831853 / root.spinRate * 1000)
    }

    // ---- how an eye actually moves ---------------------------------------
    //
    // Real numbers, not invented ones. Smooth pursuit tops out around
    // 25-30 deg/s; past that the eye cannot keep up and throws a saccade
    // instead — 30-80 ms, up to 500 deg/s. Between movements it fixates for
    // 200-600 ms, and even then it is never still: microsaccades at 1-2 Hz
    // and a tremor of about a hundredth of a degree. It also starts late,
    // 120-250 ms after the target moves.
    //
    // Gliding smoothly to the pointer at any speed is the one thing an eye
    // never does, and it is why this read as animation rather than sight.
    readonly property real deg: Math.PI / 180

    // ---- what the machine is doing, read as a state of mind --------------
    //
    // Not decoration: these are the mappings the pupillometry literature
    // actually supports. Pupil diameter is the most consistent marker of
    // cognitive effort, saccade velocity tracks arousal, and fixation
    // length tracks load. So the machine's load becomes the eye's effort,
    // and the eye reports it the way a person would.
    //
    // Everything is smoothed; a pupil does not step.
    property real effort: 0      // 0 calm .. 1 working hard
    property real fatigue: 0     // 0 fresh .. 1 tired

    // Measured, then corrected. The first version added memory (which
    // sits near 0.69 all day) and ClaudeWatch.live (which is true nearly
    // all day here), so effort never fell below 0.73 and the pupil had no
    // room left to dilate. Those are constants wearing the costume of
    // signals. What is left is CPU, read from its own idle floor, and
    // Claude only while it is actually mid-turn.
    readonly property real effortRaw: Math.min(1,
        Math.max(0, (SystemStats.cpu - 0.12) / 0.55) * 0.72
        + (ClaudeWatch.state === "working" ? 0.28 : 0))

    readonly property real fatigueRaw: {
        // Uptime was the wrong clock: a laptop that sleeps rather than
        // shuts down sat at 54 hours, so fatigue was pinned at 1.0 and
        // never moved. The hour of the day is what actually tires an eye,
        // so that is what it reads — deep night worst, mid-morning best.
        const h = Time.now.getHours() + Time.now.getMinutes() / 60;
        const fromClock = 0.5 - 0.5 * Math.cos((h - 4) / 24 * 2 * Math.PI);
        const flat = Battery.available && !Battery.charging
            ? Math.max(0, 1 - Battery.level / 0.4) * 0.45 : 0;
        return Math.min(1, Math.max(0, 1 - fromClock) * 0.8 + flat);
    }

    Behavior on effort { NumberAnimation { duration: 1400; easing.type: Easing.OutQuad } }
    Behavior on fatigue { NumberAnimation { duration: 4000 } }

    Timer {
        interval: 1500
        repeat: true
        running: root.live && root.visible
        triggeredOnStart: true
        onTriggered: {
            root.effort = root.effortRaw;
            root.fatigue = root.fatigueRaw;
        }
    }



    // Where the eye is pointing now, radians.
    property real gazeX: 0
    property real gazeY: 0

    // Where it would like to point, from the pointer.
    readonly property real wantLen: {
        const dx = (Pointer.x - screenX - width / 2) / eyeRadius;
        const dy = (Pointer.y - screenY - height / 2) / eyeRadius;
        return Math.hypot(dx, dy);
    }
    readonly property real wantX: {
        const dx = (Pointer.x - screenX - width / 2) / eyeRadius;
        const t = 0.40 * (1 - Math.exp(-wantLen * 0.8));
        return wantLen > 0.001 ? dx / wantLen * t : 0;
    }
    readonly property real wantY: {
        const dy = (Pointer.y - screenY - height / 2) / eyeRadius;
        const t = 0.40 * (1 - Math.exp(-wantLen * 0.8));
        return wantLen > 0.001 ? -dy / wantLen * t : 0;
    }

    // Saccade in flight.
    property real sacLeft: 0
    property real sacDur: 0
    property real sacFromX: 0
    property real sacFromY: 0
    property real sacToX: 0
    property real sacToY: 0

    // Ocular drift: the second component of fixation, alongside
    // microsaccades. A slow aimless wander that never stops, damped so it
    // never runs away — without it a "still" eye is mathematically still,
    // which no eye has ever been.
    property real driftVX: 0
    property real driftVY: 0

    property real settleFor: 0      // ms left of the reaction delay
    property real holdFor: 0        // ms left of the current fixation
    property real tremorT: 0

    function eyeStep(dt) {
        tremorT += dt;
        sinceBlink += dt;

        // --- a saccade already under way: nothing interrupts it ---------
        if (sacLeft > 0) {
            sacLeft = Math.max(0, sacLeft - dt);
            const u = sacDur > 0 ? 1 - sacLeft / sacDur : 1;
            // A raised cosine, not a quadratic ease. The quadratic peaks at
            // twice its average speed, which drove a 30-degree jump to
            // 741 deg/s — well past the 500 a real eye reaches. This peaks
            // at pi/2 times the average and lands at 542.
            const e = 0.5 - 0.5 * Math.cos(Math.PI * u);
            gazeX = sacFromX + (sacToX - sacFromX) * e;
            gazeY = sacFromY + (sacToY - sacFromY) * e;
            // Fixations lengthen under load — a loaded mind dwells.
            if (sacLeft === 0)
                holdFor = (200 + Math.random() * 400) * (1 + effort * 0.8);
            return;
        }

        const ex = wantX - gazeX;
        const ey = wantY - gazeY;
        const errDeg = Math.hypot(ex, ey) / deg;

        // --- fixation: hold still, but never perfectly still -------------
        // Fixational movement runs whenever the eye is not mid-saccade —
        // not only inside the post-saccade hold. Trapped in that window it
        // stopped after 200-600 ms and the gaze froze dead still for as
        // long as the pointer stayed put, which is exactly the thing this
        // was written to prevent.
        if (Math.random() < dt / 700) {           // microsaccade, 1-2 Hz
            gazeX += (Math.random() - 0.5) * 0.4 * deg;
            gazeY += (Math.random() - 0.5) * 0.4 * deg;
        }
        // Drift rides underneath, a few arcminutes at a time, damped so it
        // wanders without ever running away.
        driftVX = driftVX * 0.90 + (Math.random() - 0.5) * 0.0009;
        driftVY = driftVY * 0.90 + (Math.random() - 0.5) * 0.0007;
        gazeX += driftVX;
        gazeY += driftVY;

        if (holdFor > 0) {
            holdFor = Math.max(0, holdFor - dt);
            if (errDeg < 2.5) return;      // target still where we left it
            holdFor = 0;
        }

        // --- the eye is late ---------------------------------------------
        if (settleFor > 0) {
            settleFor = Math.max(0, settleFor - dt);
            return;
        }

        // Nothing has moved for a while: the eye stops staring at the
        // pointer and starts wandering, which is what idle eyes do.
        if (Date.now() - Pointer.lastMoveAt > 4000 && Math.random() < dt / 2600) {
            sacFromX = gazeX;
            sacFromY = gazeY;
            sacToX = (Math.random() - 0.5) * 0.44;
            sacToY = (Math.random() - 0.5) * 0.26;
            sacDur = 45;
            sacLeft = sacDur;
            return;
        }

        if (errDeg < 0.35) return;          // close enough; do nothing

        // --- too far or too fast to follow: jump -------------------------
        if (errDeg > 5.0) {
            sacFromX = gazeX;
            sacFromY = gazeY;
            sacToX = wantX;
            sacToY = wantY;
            // The main sequence: measured saccade duration rises roughly
            // as 21 + 2.2 x amplitude in degrees. Guessing a flat 30-80 ms
            // made large jumps far too quick.
            // Saccade velocity rises with arousal, so the same jump is
            // made faster when the machine is busy.
            sacDur = Math.min(100, (21 + errDeg * 2.2) * (1 - effort * 0.28));
            sacLeft = sacDur;
            return;
        }

        // --- slow enough to track smoothly, capped at 28 deg/s -----------
        const step = 28 * deg * dt / 1000;
        const len = Math.hypot(ex, ey);
        const k = Math.min(1, step / Math.max(len, 1e-6));
        gazeX += ex * k;
        gazeY += ey * k;
    }

    // Watches for the target moving, so the reaction delay is charged once
    // per movement rather than continuously.
    property real lastWantX: 0
    property real lastWantY: 0

    Timer {
        interval: 16
        repeat: true
        running: root.live && root.visible
        onTriggered: {
            if (Math.hypot(root.wantX - root.lastWantX,
                           root.wantY - root.lastWantY) / root.deg > 2.0) {
                root.settleFor = 120 + Math.random() * 130;
                root.lastWantX = root.wantX;
                root.lastWantY = root.wantY;
            }
            root.eyeStep(16);
        }
    }

    property real clock: 0

    NumberAnimation on clock {
        running: root.live && root.visible
        loops: Animation.Infinite
        from: 0
        to: 3600
        duration: 3600000
    }

    Image {
        id: atlas
        source: Quickshell.shellPath("assets/ascii-atlas.png")
        visible: false
        smooth: false
    }

    ShaderEffect {
        anchors.fill: parent
        blending: true

        property vector2d itemSize: Qt.vector2d(root.width, root.height)
        // The pointer arrives in compositor space; the shader works in item
        // space, so the screen's own origin has to come off first.
        property vector2d cursor: Qt.vector2d(Pointer.x - root.screenX,
                                              Pointer.y - root.screenY)
        // Tremor rides on top: about a hundredth of a degree, far too small
        // to see as movement and exactly why a still eye still looks alive.
        // Blink-linked movement. A spontaneous blink carries the eye about
        // 1.5 degrees down and nasally during the closing phase — not up.
        // Bell's phenomenon, the upward roll everyone draws, belongs to
        // forceful closure and happens in only about half of people.
        property vector2d gaze: Qt.vector2d(
            root.gazeX + Math.sin(root.tremorT * 0.42) * 0.012 * root.deg
                - root.blink * 1.1 * root.deg,
            root.gazeY + Math.cos(root.tremorT * 0.55) * 0.012 * root.deg
                - root.blink * 1.6 * root.deg)
        property vector2d cellSize: Qt.vector2d(root.cellW, root.cellH)
        property real time: root.clock
        property real blink: root.blink
        property real radius: root.eyeRadius
        property real saturation: 1.25
        property real glow: 0.30
        property real stage: root.stage
        property real spin: root.spin
        property real mirror: root.mirror
        property real evolve: root.evolve
        property real glitch: root.glitch
        property real effort: root.effort
        property real fatigue: root.fatigue
        property real tear: root.tear
        property real bleed: root.bleed

        property variant atlas: atlas

        fragmentShader: "file://" + Quickshell.shellPath("shaders/asciieye.frag.qsb")
    }
}



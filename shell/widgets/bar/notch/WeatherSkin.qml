import QtQuick
import Quickshell
import QtQuick.Effects
import QtQuick.Shapes
import qs.theme

// What the weather looks like from inside the notch.
//
// The pill is the only piece of glass on this desktop, so it is the only
// place the weather can be *seen* rather than read off a number. One scene
// per sky: sun, stars, heat haze, partly cloudy, overcast, mist, drizzle,
// rain, heavy rain, snow, and a storm that flashes.
//
// Two rules hold the whole thing together:
//
//   - Every seed comes from the particle index through the golden ratio,
//     never Math.random() in a binding. The scene is identical across
//     reloads and no frame recomputes randomness.
//   - Only the current sky exists. Each scene is a Loader, so an overcast
//     afternoon is not quietly animating eighteen raindrops behind an
//     invisible layer.
Item {
    id: root

    // WMO weather code, as Open-Meteo reports it. -1 means "no reading yet".
    property int code: -1
    property bool day: true
    property real temp: NaN
    // km/h. Tilts everything that falls.
    property real wind: 0
    // Off kills the moving layers; the still ones — veil, cloud bank — stay,
    // because "overcast" with nothing drawn is just a blank pill.
    property bool motion: true
    // The island's own corners, so the scene can be masked to the pill
    // instead of painting squares into its rounded ends.
    property real radiusTop: 0
    property real radiusBottom: 0

    // Lightning struck. The caller decides who reacts — the creature lives
    // on every monitor, and only one of them is being looked at.
    signal struck()

    // Real-world colours, not theme tokens: tinting every sky with the
    // accent made all of them look like the same weather. But "real" still
    // has to be visible — pale blue rain on a pale pill is nothing at all,
    // so each ink has a light-surface twin and the whole scene is pushed
    // harder when the island is light.
    readonly property bool onDark:
        (0.299 * Colors.surface.r + 0.587 * Colors.surface.g + 0.114 * Colors.surface.b) < 0.5
    readonly property real punch: onDark ? 1 : 1.5

    readonly property color wetInk: onDark ? "#a9c8e8" : "#2f6496"
    readonly property color cloudInk: onDark ? "#9ba6b3" : "#67727f"
    readonly property color stormInk: onDark ? "#5f6d7e" : "#3b4654"
    readonly property color warmInk: onDark ? "#ffb166" : "#e07b12"
    // Snow is white, and white is invisible on a light pill. There it has
    // to borrow the colour of the sky behind it instead.
    readonly property color snowInk: onDark ? "#eef3fb" : "#7f9bbd"
    readonly property color boltInk: onDark ? "#fff6c8" : "#d99a00"
    // White over a near-white pill is not a flash. On a light island the
    // glare has to shift hue, not just brightness.
    readonly property color glareInk: onDark ? "#fff6c8" : "#ffd24a"
    readonly property color nightInk: onDark ? "#1b2440" : "#36456b"
    readonly property color starInk: onDark ? "#e8eeff" : "#495f85"
    readonly property color moonInk: onDark ? "#dfe6f7" : "#5b6f92"

    // Opacity, not just hue: a drop painted the right blue still vanishes
    // if it is drawn at a third of itself.
    readonly property real beadA: Math.min(1, 0.72 * punch)
    readonly property real tailA: Math.min(1, 0.4 * punch)

    // ---- what sky this is ----------------------------------------------

    // Hot is its own sky: 36°C under a clear sun does not look like 18°C
    // under the same code, and the code alone cannot tell you which.
    readonly property string kind: {
        if (code < 0) return "";
        if (code <= 1 && day && temp >= 33) return "heat";
        if (code >= 95) return "storm";
        if (code >= 85) return "snow";
        if (code >= 80) return "rain";
        if (code >= 71) return "snow";
        if (code >= 61) return "rain";
        if (code >= 51) return "drizzle";
        if (code >= 45) return "fog";
        if (code === 3) return "overcast";
        if (code >= 1) return "fair";
        return day ? "sun" : "stars";
    }

    // How much of its own kind this is: light drizzle against dense,
    // slight rain against violent showers, a rumble against hail.
    readonly property real strength: {
        switch (code) {
        case 51: case 56: return 0.3;
        case 53: return 0.55;
        case 55: case 57: return 0.85;
        case 61: case 66: case 80: return 0.35;
        case 63: case 81: return 0.68;
        case 65: case 67: case 82: return 1;
        case 71: case 77: return 0.3;
        case 73: case 85: return 0.6;
        case 75: case 86: return 1;
        case 95: return 0.7;
        case 96: return 0.9;
        case 99: return 1;
        }
        return 0.5;
    }

    readonly property real heatT: isNaN(temp) ? 0
        : Math.max(0, Math.min(1, (temp - 32) / 10))
    // Ice on the glass, from a couple of degrees above freezing down.
    readonly property bool frosty: !isNaN(temp) && temp <= 2

    readonly property bool wet: kind === "rain" || kind === "storm"
    readonly property bool sunUp: day && (kind === "sun" || kind === "heat" || kind === "fair")
    readonly property bool starsUp: !day && (kind === "stars" || kind === "fair")
    readonly property bool cloudsUp: kind === "fair" || kind === "overcast"
        || kind === "drizzle" || kind === "rain" || kind === "storm" || kind === "snow"

    // ---- how it falls ---------------------------------------------------

    readonly property int dropCount: {
        if (!motion) return 0;
        switch (kind) {
        case "drizzle": return 22;
        case "rain": return Math.round(10 + strength * 12);
        case "storm": return 22;
        case "snow": return Math.round(9 + strength * 9);
        }
        return 0;
    }

    readonly property int fallMs: kind === "snow" ? 4600
        : kind === "drizzle" ? 2800
        : Math.round(1600 - strength * 800)

    // Heavy rain is a sheet, not a sequence: the gap between a drop
    // landing and the next one starting closes as it gets harder.
    readonly property int gapMs: kind === "snow" ? 0
        : Math.round(520 * (1 - strength))

    // Wind only ever arrives as a speed, so everything leans the same way.
    // Snow is light enough to hang in the air, so it leans less and sways
    // instead.
    // ---- time ------------------------------------------------------------

    // Everything here moves by one clock, in step with the screen. Slower clocks (20 and 60 steps
    // a second) looked choppy. It stands still while the skin cannot be seen.
    property real now: Date.now() % 86400000
    FrameAnimation {
        running: root.motion && root.visible && root.kind !== ""
        onTriggered: root.now += Math.min(0.1, frameTime) * 1000
    }
    // 0 to 1, again and again
    function lap(ms, offset) { return ((now + offset) % ms) / ms; }
    // 0 to 1, then waiting at 1
    function once(ms, gap, offset) { return Math.min(1, ((now + offset) % (ms + gap)) / ms); }
    // from lo to hi and back, softly
    function swing(lo, hi, up, down, offset) {
        const t = (now + offset) % (up + down);
        return lo + (hi - lo) * (t < up ? 0.5 - 0.5 * Math.cos(Math.PI * t / up) : 0.5 + 0.5 * Math.cos(Math.PI * (t - up) / down));
    }

    property real gust: motion && kind === "storm" ? swing(0.8, 1.5, 2600, 3400, 0) : 1
    readonly property real slant: {
        const w = Math.max(0, Math.min(0.65, wind / 45)) * gust;
        return kind === "snow" ? w * 0.45 : w;
    }


    // Lanes stay clear of the rounded ends, or a drop pokes out of the
    // corner the mask has already cut away.
    readonly property real lanePad: Math.min(root.width * 0.3, Math.max(4, radiusBottom * 0.45))

    // ---- the veil -------------------------------------------------------

    readonly property color veilInk: kind === "storm" ? stormInk
        : kind === "overcast" ? cloudInk
        : kind === "fog" || kind === "snow" ? snowInk
        : kind === "heat" ? warmInk
        : kind === "stars" ? nightInk
        : wetInk

    readonly property real veilAlpha: punch * (kind === "storm" ? 0.3
        : kind === "overcast" ? 0.24
        : kind === "fog" ? 0.22
        : kind === "snow" ? 0.12
        : kind === "rain" ? 0.08 + strength * 0.1
        : kind === "drizzle" ? 0.09
        : kind === "stars" ? 0.1
        // Heat is the one sky you are *in*, not looking at. Washing the
        // whole pill orange turned it into a warning light.
        : kind === "heat" ? 0.03 + heatT * 0.04
        : 0)

    // ---- clouds ---------------------------------------------------------

    readonly property int cloudCount: kind === "fair" ? 2
        : kind === "overcast" || kind === "storm" ? 5 : 3
    readonly property real cloudAlpha: punch * (kind === "fair" ? 0.17
        : kind === "overcast" ? 0.3
        : kind === "storm" ? 0.34
        : kind === "snow" ? 0.2 : 0.22)
    readonly property color cloudColor: kind === "storm" ? stormInk
        : kind === "snow" ? snowInk : cloudInk

    // ---- the scene ------------------------------------------------------

    // Drawn into a layer and masked to the island's own corners. Without
    // this the veil and the cloud bank paint square corners over a pill.
    Item {
        id: scene
        anchors.fill: parent
        visible: false
        layer.enabled: true

        Rectangle {
            anchors.fill: parent
            visible: root.veilAlpha > 0.002
            opacity: root.veilAlpha
            gradient: Gradient {
                GradientStop { position: 0; color: root.veilInk }
                GradientStop { position: 0.8; color: "transparent" }
            }
        }

        // Heat rises off the ground, so its haze comes from the bottom.
        Rectangle {
            anchors.fill: parent
            visible: root.kind === "heat"
            opacity: (0.06 + root.heatT * 0.1) * root.punch
            gradient: Gradient {
                GradientStop { position: 0.35; color: "transparent" }
                GradientStop { position: 1; color: root.warmInk }
            }
        }

        Loader { anchors.fill: parent; active: root.sunUp; sourceComponent: sunScene }
        Loader { anchors.fill: parent; active: root.starsUp; sourceComponent: starScene }
        Loader { anchors.fill: parent; active: root.cloudsUp; sourceComponent: cloudScene }
        Loader { anchors.fill: parent; active: root.kind === "fog"; sourceComponent: fogScene }
        Loader {
            anchors.fill: parent
            active: root.kind === "heat" && root.motion
            sourceComponent: shimmerScene
        }
        Loader { anchors.fill: parent; active: root.dropCount > 0; sourceComponent: root.kind === "snow" ? fallScene : rainScene }
        Loader {
            anchors.fill: parent
            active: root.wet && root.strength > 0.5 && root.motion
            sourceComponent: splashScene
        }
        Loader {
            anchors.fill: parent
            active: root.kind === "storm" && root.motion
            sourceComponent: stormScene
        }

        // Frost creeps in from the corners, where the glass is coldest.
        Item {
            anchors.fill: parent
            visible: root.frosty
            opacity: 0.4

            Rectangle {
                width: parent.width * 0.4
                height: parent.height
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: Qt.alpha(root.snowInk, 0.55) }
                    GradientStop { position: 1; color: "transparent" }
                }
            }

            Rectangle {
                x: parent.width * 0.6
                width: parent.width * 0.4
                height: parent.height
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: "transparent" }
                    GradientStop { position: 1; color: Qt.alpha(root.snowInk, 0.55) }
                }
            }
        }
    }

    Rectangle {
        id: pillMask
        anchors.fill: parent
        visible: false
        layer.enabled: true
        color: "black"
        topLeftRadius: root.radiusTop
        topRightRadius: root.radiusTop
        bottomLeftRadius: root.radiusBottom
        bottomRightRadius: root.radiusBottom
    }

    MultiEffect {
        anchors.fill: parent
        source: scene
        maskEnabled: true
        maskSource: pillMask
    }

    // ---- sun ------------------------------------------------------------

    Component {
        id: sunScene

        Item {
            id: sunLayer
            anchors.fill: parent

            // Low and to the left. The right end of the collapsed pill is
            // where the creature stands, and a sun behind him just read as
            // a halo on a crab.
            readonly property real cx: root.height * 0.46
            readonly property real cy: root.height * 0.4
            readonly property real r: root.height * (root.kind === "heat" ? 0.26 : 0.24)
            readonly property real alpha: (root.kind === "heat" ? 0.2 + root.heatT * 0.1
                : root.kind === "fair" ? 0.12 : 0.17) * root.punch
            // Rays belong to a sun you can see. Behind cloud there is only
            // the glow.
            readonly property bool bare: root.kind === "sun" || root.kind === "heat"

            property real breathe: root.motion ? root.swing(1, 1.09, 3400, 3800, 0) : 1


            Item {
                id: rays
                width: sunLayer.r * 5
                height: width
                x: sunLayer.cx - width / 2
                y: sunLayer.cy - height / 2
                visible: sunLayer.bare

                property real spin: root.motion && sunLayer.bare ? 360 * root.lap(52000, 0) : 0
                rotation: spin


                Repeater {
                    model: 8

                    Rectangle {
                        required property int index

                        width: 1.8
                        height: sunLayer.r * 0.8
                        radius: 1
                        x: rays.width / 2 - width / 2
                        y: rays.height * 0.06
                        color: Qt.alpha(root.warmInk, sunLayer.alpha * 0.7)
                        transform: Rotation {
                            origin.x: 0.9
                            origin.y: rays.height * 0.44
                            angle: index * 45
                        }
                    }
                }
            }

            // Three rings instead of a radial gradient: a gradient needs a
            // Shape and a fill of its own, and at this size the rings are
            // indistinguishable from one.
            Repeater {
                model: 3

                Rectangle {
                    required property int index

                    readonly property real reach: [2.7, 1.9, 1.35][index]
                    width: sunLayer.r * 2 * reach * sunLayer.breathe
                    height: width
                    radius: width / 2
                    x: sunLayer.cx - width / 2
                    y: sunLayer.cy - height / 2
                    color: Qt.alpha(root.warmInk, sunLayer.alpha * [0.1, 0.16, 0.26][index])
                }
            }

            Rectangle {
                width: sunLayer.r * 2
                height: width
                radius: width / 2
                x: sunLayer.cx - width / 2
                y: sunLayer.cy - height / 2
                color: Qt.alpha(root.warmInk, Math.min(0.55, sunLayer.alpha * 1.5))
            }
        }
    }

    // ---- stars ----------------------------------------------------------

    Component {
        id: starScene

        Item {
            anchors.fill: parent
            opacity: root.kind === "fair" ? 0.65 : 1

            Repeater {
                model: 9

                Rectangle {
                    id: star

                    required property int index

                    readonly property real s1: (index * 0.6180339887) % 1
                    readonly property real s2: (index * 0.2360679775) % 1

                    width: 1.6 + s2 * 1.6
                    height: width
                    radius: width / 2
                    x: Math.round(root.lanePad + (root.width - root.lanePad * 2) * s1)
                    y: Math.round(root.height * (0.1 + 0.55 * s2))
                    color: root.starInk
                    opacity: root.motion ? root.swing(0.25, 0.95, 900 + star.s2 * 900, 1100 + star.s1 * 1200, star.s1 * 2600) : 0.3

                    // Staggered once, then looping: a pause inside the loop
                    // would re-offset every cycle and they would drift into
                    // blinking together.
                }
            }

            // A crescent, built the honest way: one arc out and a flatter
            // one back. Carving a circle with a second circle needs the
            // surface colour, and the island's surface is translucent.
            Shape {
                id: moon

                width: root.height * 0.4
                height: width
                x: root.height * 0.3
                y: root.height * 0.16
                opacity: 0.7
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                    fillColor: root.moonInk
                    strokeWidth: -1
                    startX: moon.width * 0.6
                    startY: 0
                    PathArc {
                        x: moon.width * 0.6
                        y: moon.height
                        radiusX: moon.width * 0.5
                        radiusY: moon.height * 0.5
                    }
                    PathArc {
                        x: moon.width * 0.6
                        y: 0
                        radiusX: moon.width * 0.85
                        radiusY: moon.height * 0.85
                        direction: PathArc.Counterclockwise
                    }
                }
            }
        }
    }

    // ---- clouds ---------------------------------------------------------

    Component {
        id: cloudScene

        Item {
            anchors.fill: parent

            Repeater {
                model: root.cloudCount

                Item {
                    id: puff

                    required property int index

                    readonly property real s1: (index * 0.6180339887) % 1
                    readonly property real s2: (index * 0.2360679775) % 1
                    readonly property real bulk: 0.8 + s1 * 0.7

                    // Wide and shallow, and hung far enough off the top
                    // that only the bumpy underside shows. Narrow puffs
                    // showing half their outline read as a row of circles
                    // rather than as cloud.
                    width: root.height * 2.2 * bulk
                    height: root.height * 0.8 * bulk
                    y: -height * (0.5 + s2 * 0.16)
                    opacity: root.cloudAlpha * (0.72 + s2 * 0.28)

                    property real drift: root.motion ? (root.width + puff.width) * root.lap((34000 + s2 * 26000) / root.cloudCount * 2, s1 * 60000) - puff.width
                        : root.width * (0.08 + s1 * 0.72)
                    x: drift


                    // Three overlapping lobes read as a cloud at this size.
                    // One rounded box reads as a bar.
                    Rectangle {
                        x: 0
                        y: puff.height * 0.34
                        width: puff.width * 0.56
                        height: puff.height * 0.52
                        radius: height / 2
                        color: root.cloudColor
                    }

                    Rectangle {
                        x: puff.width * 0.2
                        y: 0
                        width: puff.width * 0.58
                        height: puff.height * 0.8
                        radius: height / 2
                        color: root.cloudColor
                    }

                    Rectangle {
                        x: puff.width * 0.46
                        y: puff.height * 0.28
                        width: puff.width * 0.54
                        height: puff.height * 0.58
                        radius: height / 2
                        color: root.cloudColor
                    }
                }
            }
        }
    }

    // ---- fog ------------------------------------------------------------

    Component {
        id: fogScene

        Item {
            anchors.fill: parent

            Repeater {
                model: 5

                Item {
                    id: band

                    required property int index

                    readonly property real s1: (index * 0.6180339887) % 1
                    readonly property real s2: (index * 0.2360679775) % 1

                    width: root.width * 1.3
                    height: 7 + s1 * 9
                    y: root.height * (0.08 + 0.74 * s2)
                    opacity: (0.5 + s1 * 0.4) * root.punch

                    property real drift: root.motion ? root.width * root.swing(-0.1, 0.22, 8000 + index * 2600, 9000 + index * 2200, 0) : 0
                    x: -root.width * 0.15 + drift

                    // Mist does not travel; it breathes back and forth.

                    Rectangle {
                        anchors.fill: parent
                        radius: height / 2
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: "transparent" }
                            GradientStop { position: 0.45; color: Qt.alpha(root.snowInk, 0.75) }
                            GradientStop { position: 1; color: "transparent" }
                        }
                    }
                }
            }
        }
    }

    // ---- heat shimmer ---------------------------------------------------

    Component {
        id: shimmerScene

        Item {
            anchors.fill: parent

            Repeater {
                model: 7

                Item {
                    id: wave

                    required property int index

                    readonly property real s1: (index * 0.6180339887) % 1
                    readonly property real s2: (index * 0.2360679775) % 1

                    property real t: root.motion ? root.lap(2600 + s2 * 1600, s1 * 2600) : 0

                    // Short ticks. Bars the width of half the pill read as
                    // scan lines across a screen, not as air off hot ground.
                    width: 11 + s1 * 15
                    height: 2.5
                    x: root.lanePad + (root.width - root.lanePad * 2 - width) * s2
                        + Math.sin(t * 7 + s1 * 6.283) * 6
                    // Only the lower half: heat rises off the ground and is
                    // spent well before the top of the glass.
                    y: root.height * (1 - t * 0.62)
                    opacity: Math.sin(t * Math.PI)
                        * (0.22 + root.heatT * 0.22) * root.punch


                    Rectangle {
                        anchors.fill: parent
                        radius: height / 2
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: "transparent" }
                            GradientStop { position: 0.5; color: root.warmInk }
                            GradientStop { position: 1; color: "transparent" }
                        }
                    }
                }
            }
        }
    }

    // ---- rain -----------------------------------------------------------

    Component {
        id: rainScene

        ShaderEffect {
            anchors.fill: parent
            property real time: (root.now / 1000) % 512
            property real slant: root.slant * 0.6
            property real amount: root.kind === "drizzle" ? 0.35 + root.strength * 0.3 : 0.4 + root.strength * 0.45
            property real soft: root.kind === "drizzle" ? 1 : 0
            property size size: Qt.size(width, height)
            property color ink: root.onDark ? "#d3e6fb" : "#1f5488"
            fragmentShader: Quickshell.shellDir + "/shaders/rain.frag.qsb"
        }
    }

    // ---- snow -----------------------------------------------------------

    Component {
        id: fallScene

        Item {
            anchors.fill: parent
            opacity: root.kind === "drizzle" ? 0.75 : 0.9

            Repeater {
                model: root.dropCount

                Item {
                    id: bead

                    required property int index

                    readonly property real s1: (index * 0.6180339887) % 1
                    readonly property real s2: (index * 0.2360679775) % 1
                    readonly property real s3: (index * 0.3819660113) % 1
                    readonly property bool flake: root.kind === "snow"

                    readonly property real girth: flake ? 2.6 + s2 * 3.2
                        : root.kind === "drizzle" ? 1.3 : 1.5 + s2 * 1.6

                    property real drop: {
                        const time = root.fallMs * (1 + s2 * 0.45);
                        const f = root.once(time, root.gapMs + s2 * 280, s1 * 1500);
                        return -height * 2 + (root.height + 6 + height * 2) * (flake ? f : f * f);
                    }

                    width: girth
                    height: flake ? girth
                        : girth * (root.kind === "drizzle" ? 3 : 4.2)
                    y: drop

                    // One animation, a true diagonal: the sideways travel is
                    // derived from how far it has already fallen rather than
                    // run as a second tween that would drift out of step.
                    // Snow adds a sway on top, from the same number.
                    // Not rounded to whole pixels: slanted rain then came down like a staircase
                    x: root.lanePad
                        + (root.width - root.lanePad * 2) * s3
                        + drop * root.slant
                        + (flake ? Math.sin(drop / 9 + s1 * 6.283) * 4.5 : 0)


                    // The trail is what makes it water running down glass
                    // rather than a dot falling through air. Drizzle has no
                    // weight to leave one, and snow does not run.
                    Rectangle {
                        visible: !bead.flake && root.kind !== "drizzle"
                        x: bead.width / 2 - width / 2
                        width: Math.max(1, bead.girth * 0.45)
                        height: bead.girth * 7
                        y: -height
                        rotation: -Math.atan(root.slant) * 180 / Math.PI
                        transformOrigin: Item.Bottom
                        gradient: Gradient {
                            GradientStop { position: 0; color: "transparent" }
                            GradientStop { position: 1; color: Qt.alpha(root.wetInk, root.tailA) }
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: width / 2
                        color: bead.flake ? Qt.alpha(root.snowInk, Math.min(1, 0.9 * root.punch))
                            : Qt.alpha(root.wetInk, root.beadA)

                        // A lit edge, the way a bead of water catches light.
                        Rectangle {
                            visible: !bead.flake
                            x: parent.width * 0.2
                            y: parent.height * 0.18
                            width: Math.max(1, parent.width * 0.3)
                            height: parent.height * 0.3
                            radius: width / 2
                            color: Qt.alpha("white", 0.5)
                        }
                    }
                }
            }
        }
    }

    // ---- splashes -------------------------------------------------------

    Component {
        id: splashScene

        Item {
            anchors.fill: parent

            Repeater {
                model: 4

                Item {
                    id: pop

                    required property int index

                    readonly property real s1: (index * 0.6180339887) % 1
                    readonly property real s2: (index * 0.2360679775) % 1

                    property real t: { const f = 1 - root.once(480, 700 + s1 * 1400, s2 * 1800); return 1 - f * f; }

                    x: root.lanePad + (root.width - root.lanePad * 2) * s1
                    y: root.height - 4
                    width: 11
                    height: 4


                    // A rim that widens and thins: the ring a drop throws
                    // out when it lands, not a dot that blinks.
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: parent.height - height
                        width: parent.width * (0.25 + pop.t * 0.9)
                        height: 1.6
                        radius: 1
                        color: Qt.alpha(root.wetInk, Math.min(1, 0.7 * root.punch) * (1 - pop.t))
                    }

                    // One flick of water thrown back up.
                    Rectangle {
                        x: parent.width * 0.5 + pop.t * 4
                        y: parent.height - 2 - Math.sin(pop.t * Math.PI) * 6
                        width: 1.6
                        height: 1.6
                        radius: 0.8
                        color: Qt.alpha(root.wetInk, Math.min(1, 0.8 * root.punch) * (1 - pop.t))
                    }
                }
            }
        }
    }

    // ---- storm ----------------------------------------------------------

    Component {
        id: stormScene

        Item {
            id: storm
            anchors.fill: parent

            property real flashA: 0
            property real boltA: 0
            property real boltX: 0.5

            Rectangle {
                anchors.fill: parent
                color: root.glareInk
                opacity: storm.flashA
            }

            Shape {
                id: bolt

                x: root.width * storm.boltX
                y: -2
                width: 16
                height: root.height
                opacity: storm.boltA
                visible: opacity > 0.01
                preferredRendererType: Shape.CurveRenderer

                // Drawn twice: a wide soft stroke for the air around it and
                // a thin bright one for the strike itself.
                // Every point inside the Shape's own geometry: the curve
                // renderer clips to it, and the first version — drawn from
                // zero out to negative x — was cut away entirely.
                ShapePath {
                    strokeColor: Qt.alpha(root.boltInk, 0.3)
                    strokeWidth: 6
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin
                    fillColor: "transparent"
                    startX: 11
                    startY: 0
                    PathLine { x: 5; y: bolt.height * 0.36 }
                    PathLine { x: 12; y: bolt.height * 0.36 }
                    PathLine { x: 4; y: bolt.height }
                }

                ShapePath {
                    strokeColor: root.boltInk
                    strokeWidth: 2.4
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin
                    fillColor: "transparent"
                    startX: 11
                    startY: 0
                    PathLine { x: 5; y: bolt.height * 0.36 }
                    PathLine { x: 12; y: bolt.height * 0.36 }
                    PathLine { x: 4; y: bolt.height }
                }
            }

            // Lightning is not periodic, so neither is this: the interval
            // is redrawn after every strike.
            Timer {
                id: clock
                running: root.motion
                repeat: true
                interval: 5200
                onTriggered: {
                    storm.boltX = 0.14 + Math.random() * 0.7;
                    interval = 4200 + Math.round(Math.random() * 7000);
                    strike.restart();
                    root.struck();
                }
            }

            // It does not fade in. It is there, gone, and back once more —
            // the double beat is the whole tell.
            //
            // The bolt leads and the sky follows, a beat apart: struck
            // together, an amber bolt sat on an amber wash and vanished
            // into it. And each beat is held ~70ms, because 30 was over
            // before the eye had found it.
            SequentialAnimation {
                id: strike

                ParallelAnimation {
                    NumberAnimation { target: storm; property: "boltA"; to: 1; duration: 25 }
                    NumberAnimation { target: storm; property: "flashA"; to: 0.16; duration: 25 }
                }
                PauseAnimation { duration: 70 }
                ParallelAnimation {
                    NumberAnimation { target: storm; property: "flashA"; to: 0.5; duration: 60 }
                    NumberAnimation { target: storm; property: "boltA"; to: 0.4; duration: 60 }
                }
                ParallelAnimation {
                    NumberAnimation { target: storm; property: "flashA"; to: 0.06; duration: 80 }
                    NumberAnimation { target: storm; property: "boltA"; to: 0.1; duration: 80 }
                }
                ParallelAnimation {
                    NumberAnimation { target: storm; property: "boltA"; to: 0.9; duration: 40 }
                    NumberAnimation { target: storm; property: "flashA"; to: 0.3; duration: 40 }
                }
                PauseAnimation { duration: 60 }
                ParallelAnimation {
                    NumberAnimation {
                        target: storm
                        property: "flashA"
                        to: 0
                        duration: 340
                        easing.type: Easing.OutQuad
                    }
                    NumberAnimation { target: storm; property: "boltA"; to: 0; duration: 240 }
                }
            }
        }
    }
}

import QtQuick
import QtQuick.Shapes

// A liquid bridge between two circles — the classic metaball construction:
// four tangent points joined by cubics whose handles grow with the gap, so
// the neck necks in and finally snaps instead of just stretching thinner.
//
// Only the part OUTSIDE the anchor circle is filled. The path closes along
// the anchor's own arc, so when the anchor is already painted (the notch's
// pill cap) the two meet exactly edge-to-edge: no overlap, and therefore no
// double-blended seam where two translucent surfaces would otherwise stack.
Item {
    id: root

    // Anchor circle — the shape the drop is leaving.
    property real anchorX: 0
    property real anchorY: 0
    property real anchorRadius: 20

    // The travelling drop.
    property real dropX: 0
    property real dropY: 0
    property real dropRadius: 14

    property color color: "white"

    // How far the neck is allowed to reach before it lets go, as a multiple
    // of the summed radii.
    property real breakAt: 1.55
    property real handleRate: 2.2

    readonly property real _dx: dropX - anchorX
    readonly property real _dy: dropY - anchorY
    readonly property real distance: Math.hypot(_dx, _dy)
    readonly property real _sumR: anchorRadius + dropRadius
    readonly property real _breakDistance: _sumR * breakAt

    // Surface tension: full while the blobs are close, easing to nothing as
    // the neck approaches its breaking point.
    readonly property real tension: {
        if (_sumR <= 0) return 0;
        const slack = Math.max(0.0001, _breakDistance - _sumR * 0.55);
        const t = Math.max(0, Math.min(1, (distance - _sumR * 0.55) / slack));
        return (1 - t * t) * 0.62;
    }

    readonly property bool bridged: distance < _breakDistance && distance > 0.001

    function _clampAcos(v) {
        return Math.acos(Math.max(-1, Math.min(1, v)));
    }

    // The four tangent points and their bezier handles, in one pass so the
    // Shape below is pure declaration.
    readonly property var geom: {
        const r1 = anchorRadius;
        const r2 = dropRadius;
        const d = distance;
        if (!bridged || r1 <= 0 || r2 <= 0) return null;

        const v = tension;
        const base = Math.atan2(_dy, _dx);

        // Half-angles of the lens where the circles overlap; zero once they
        // have separated, which is what lets the neck thin out on its own.
        const u1 = d < r1 + r2 ? _clampAcos((r1 * r1 + d * d - r2 * r2) / (2 * r1 * d)) : 0;
        const u2 = d < r1 + r2 ? _clampAcos((r2 * r2 + d * d - r1 * r1) / (2 * r2 * d)) : 0;
        const spread = _clampAcos((r1 - r2) / d);

        const a1a = base + u1 + (spread - u1) * v;
        const a1b = base - u1 - (spread - u1) * v;
        const a2a = base + Math.PI - u2 - (Math.PI - u2 - spread) * v;
        const a2b = base - Math.PI + u2 + (Math.PI - u2 - spread) * v;

        const p = (cx, cy, r, a) => ({ x: cx + r * Math.cos(a), y: cy + r * Math.sin(a) });

        const p1a = p(anchorX, anchorY, r1, a1a);
        const p1b = p(anchorX, anchorY, r1, a1b);
        const p2a = p(dropX, dropY, r2, a2a);
        const p2b = p(dropX, dropY, r2, a2b);

        let k = Math.min(v * handleRate, Math.hypot(p2a.x - p1a.x, p2a.y - p1a.y) / _sumR);
        k *= Math.min(1, (d * 2) / _sumR);
        const h1 = r1 * k;
        const h2 = r2 * k;

        return {
            p1a: p1a, p1b: p1b, p2a: p2a, p2b: p2b,
            c1: p(p1a.x, p1a.y, h1, a1a - Math.PI / 2),
            c2: p(p2a.x, p2a.y, h2, a2a + Math.PI / 2),
            c3: p(p2b.x, p2b.y, h2, a2b - Math.PI / 2),
            c4: p(p1b.x, p1b.y, h1, a1b + Math.PI / 2),
            // Degrees, for the two PathAngleArcs.
            a1aDeg: a1a * 180 / Math.PI,
            a1bDeg: a1b * 180 / Math.PI,
            a2aDeg: a2a * 180 / Math.PI,
            a2bDeg: a2b * 180 / Math.PI
        };
    }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        asynchronous: false

        // Detached: just the drop, on its own.
        ShapePath {
            strokeWidth: -1
            fillColor: root.bridged ? "transparent" : root.color

            PathAngleArc {
                centerX: root.dropX
                centerY: root.dropY
                radiusX: root.dropRadius
                radiusY: root.dropRadius
                startAngle: 0
                sweepAngle: 360
            }
        }

        // Bridged: drop + neck, closed along the anchor's own edge.
        ShapePath {
            strokeWidth: -1
            fillColor: root.bridged ? root.color : "transparent"

            startX: root.geom ? root.geom.p1a.x : 0
            startY: root.geom ? root.geom.p1a.y : 0

            PathCubic {
                control1X: root.geom ? root.geom.c1.x : 0
                control1Y: root.geom ? root.geom.c1.y : 0
                control2X: root.geom ? root.geom.c2.x : 0
                control2Y: root.geom ? root.geom.c2.y : 0
                x: root.geom ? root.geom.p2a.x : 0
                y: root.geom ? root.geom.p2a.y : 0
            }

            // Around the drop, the long way (through its far side).
            PathAngleArc {
                centerX: root.dropX
                centerY: root.dropY
                radiusX: root.dropRadius
                radiusY: root.dropRadius
                startAngle: root.geom ? root.geom.a2aDeg : 0
                sweepAngle: root.geom ? root.geom.a2bDeg - root.geom.a2aDeg : 0
            }

            PathCubic {
                control1X: root.geom ? root.geom.c3.x : 0
                control1Y: root.geom ? root.geom.c3.y : 0
                control2X: root.geom ? root.geom.c4.x : 0
                control2Y: root.geom ? root.geom.c4.y : 0
                x: root.geom ? root.geom.p1b.x : 0
                y: root.geom ? root.geom.p1b.y : 0
            }

            // Back along the anchor's rim — the short way, hugging the side
            // the drop left from, so nothing is painted inside the anchor.
            PathAngleArc {
                centerX: root.anchorX
                centerY: root.anchorY
                radiusX: root.anchorRadius
                radiusY: root.anchorRadius
                startAngle: root.geom ? root.geom.a1bDeg : 0
                sweepAngle: root.geom ? root.geom.a1aDeg - root.geom.a1bDeg : 0
            }
        }
    }
}

#version 440

// Crimson Eye, live. A procedural eyeball quantised to an ASCII grid and
// drawn from a glyph atlas, so it tracks the real pointer at frame rate
// rather than replaying a scripted path.
//
// The atlas is a grid: one row per material (skin, sclera, veins, iris,
// lashes), 24 columns of rising ink. Every material indexes the same way,
// so choosing a character is a single texture fetch.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;
    vec2 cursor;
    vec2 gaze;      // where the eye is actually looking, radians yaw/pitch
    vec2 cellSize;
    float time;
    float blink;
    float radius;
    float saturation;
    float glow;
    float stage;    // 0 plain, 1..3 tomoe, 4 MS, 5 EMS, 6 Rinnegan
    float spin;     // pattern rotation, radians
    float mirror;   // +1 Kakashi, -1 Obito (the two spiral opposite ways)
    float evolve;   // 0 idle; 0->1 sweeps an awakening through the iris
    float glitch;   // 0 calm .. 1 full vortex storm
    float effort;   // machine load, read as cognitive effort
    float fatigue;  // hours awake, read as tiredness
    float tear;     // 0 dry; 0->1 runs one tear down the cheek
    float bleed;    // 0 clean; 1 a standing blood streak down the cheek
};
layout(binding = 1) uniform sampler2D atlas;

const float LEVELS = 24.0;
const float MATS   = 5.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float noise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x),
               mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float fbm(vec2 p) {
    float v = 0.0, a = 0.5;
    for (int i = 0; i < 5; i++) { v += a * noise(p); p *= 2.03; a *= 0.5; }
    return v;
}

// Ridged noise: the thin bright crests read as vessels, where plain fbm
// would only ever look like cloud.
// A tomoe: a round head on the iris ring with a tail curling inward.
// Sampled along the tail rather than solved, because seven discs is both
// shorter and steadier than a closed form at this size.
// A comma whose tail sweeps along a ring: head at `ang0` on a circle of
// radius rr, tail trailing behind it and thinning to a point. Both the
// Sharingan's tomoe and the Rinnegan's are this same mark at different
// sizes, so they are drawn by the same function.
float ringTomoeD(vec2 q, float rr, float ang0, float hr, float sweep, float curl) {
    // Everything this mark covers lies in one annulus. Pixels outside it
    // skip the loop entirely, which is what pays for the step count below.
    float rq = length(q);
    if (rq > rr + hr + 0.12 || rq < rr * (1.0 - curl) - hr - 0.12)
        return 1e9;

    vec2 c = rr * vec2(cos(ang0), sin(ang0));
    float d = length(q - c) - hr;
    // The tail is a row of circles along a spiral, and at seven of them
    // the spacing between centres was 0.126 while the circles at the tip
    // had a radius of 0.02 -- six times smaller than the gap. So the tail
    // did not taper, it broke into a string of separate beads. Rendering
    // the mark on its own and looking at it is the only way this shows.
    const int N = 22;
    for (int i = 1; i <= N; i++) {
        float t = float(i) / float(N);
        float a = ang0 + t * sweep;
        float r = rr * (1.0 - t * curl);
        // The tail used to start at 0.82 of the head radius -- almost as
        // thick as the head itself -- so there was no head to speak of and
        // the whole mark read as a uniform crescent. A magatama is a fat
        // round head with a tail that thins away from it immediately.
        d = min(d, length(q - r * vec2(cos(a), sin(a))) - mix(hr * 0.58, hr * 0.07, t));
    }
    return d;
}

float ringTomoe(vec2 q, float rr, float ang0, float hr, float sweep) {
    return ringTomoeD(q, rr, ang0, hr, sweep, 0.42) < 0.0 ? 1.0 : 0.0;
}

float tomoe(vec2 p, float th) {
    // Head radius was 0.155 against an orbit of 0.60 -- about a quarter.
    // On screen that came to a mark eleven cells across, drawn in a glyph
    // level four steps off the iris, which is not enough contrast or
    // enough area to read as a shape at all. Bigger, and pulled inward,
    // because the lids cut away the top and bottom of the iris and a
    // tomoe orbiting at 0.60 spends much of its turn behind one of them.
    // Orbit pushed out from 0.52 and the tail's inward curl cut from
    // 0.42 to 0.26. At the old numbers the tomoe reached in to u = 0.30
    // against a pupil edge at 0.23 -- the two touched, and since both are
    // drawn at the same near-black glyph level they merged into one
    // shapeless blot with no red between them. The gap is the whole
    // reason the mark reads as three commas and not as a stain.
    return ringTomoeD(p, 0.58, th, 0.235, 1.85, 0.40) < 0.0 ? 1.0 : 0.0;
}

// Same comma, but handing back the distance so the caller can light a rim
// just outside it.
float tomoeD(vec2 p, float th) {
    return ringTomoeD(p, 0.58, th, 0.235, 1.85, 0.40);
}

// Kakashi's Mangekyo: three stretched triangles, narrow at the pupil and
// widening outwards, each swept round by an angle that grows with radius —
// that sweep is what turns three spokes into a pinwheel. The tips meet a
// thin rim, which is the circle the blades "curve at the top" to form.
float pinwheel(float u, float phi, float sp, float mir) {
    if (u < 0.19 || u > 0.97) return 0.0;
    if (u > 0.88) return 1.0;                       // the joining rim
    float a = phi - sp - mir * 1.15 * u;
    a = mod(a + 3.14159265, 2.09439510) - 1.04719755;
    float halfW = mix(0.05, 0.40, smoothstep(0.19, 0.88, u));
    return abs(a) < halfW ? 1.0 : 0.0;
}

// Sasuke's Mangekyo is three overlapping ellipses, which is where its six
// points come from — it is the only Mangekyo that is not built on three.
// Tapering spokes were the wrong read entirely: those make a pinwheel,
// which is Itachi's and Kakashi's shape, not his.
// The fine black linework in Sasuke's eternal pattern: three circles set
// off from the middle, so their arcs cross the star's petals.
float emsArcs(vec2 p, float sp) {
    for (int k = 0; k < 3; k++) {
        float th = sp + float(k) * 2.09439510;
        vec2 c = 0.30 * vec2(cos(th), sin(th));
        if (abs(length(p - c) - 0.62) < 0.016) return 1.0;
    }
    return 0.0;
}

float ellipses(vec2 p, float sp) {
    for (int k = 0; k < 3; k++) {
        float th = sp + float(k) * 1.04719755;      // 60 degrees apart
        float c = cos(-th), si = sin(-th);
        vec2 q = vec2(c * p.x - si * p.y, si * p.x + c * p.y);
        if (q.x * q.x / 0.774 + q.y * q.y / 0.0484 < 1.0) return 1.0;
    }
    return 0.0;
}

// Rinnegan. Two things the first version got wrong: the ripples cover
// the whole eyeball rather than sitting inside an iris, and the six tomoe
// are three on each of the two innermost rings, not six on one.
//
// `w` runs 0 at the pupil to 1 at the silhouette, measured on the sphere,
// so the rings stay evenly spaced as the eye turns.
// Distance to the nearest of the six tomoe on the Rinnegan's inner rings.
// Shared with the ring mask below so the fill and its rim can never drift
// apart.
float rinTomoeD(vec2 q, float sp) {
    float d = 1e9;
    for (int ring = 0; ring < 2; ring++) {
        float rr = 0.30 + float(ring) * 0.22;
        float off = sp + float(ring) * 1.04719755;
        for (int k = 0; k < 3; k++)
            // sweep and curl are angles, so the same numbers mean
            // different shapes on different rings: what makes a fat
            // magatama orbiting at 0.58 makes a long thin crescent at
            // 0.21. Arc length and inward wrap are the things that have
            // to stay fixed relative to the head, so they are given in
            // absolute units here and divided by the ring radius.
            d = min(d, ringTomoeD(q, rr, off + float(k) * 2.09439510,
                                  0.070, 0.145 / rr, 0.075 / rr));
    }
    return d;
}

float rinnegan(float w, float phi, float sp) {
    if (w > 0.99) return 0.0;
    // fract(w * 5.0) gave five thick bands that filled the eye like a
    // maze. The reference is three fine black circles on a light ground.
    float m = 0.0;
    for (int r = 0; r < 3; r++)
        if (abs(w - (0.30 + float(r) * 0.22)) < 0.012) m = 1.0;
    // The heavy black rim around the whole thing.
    if (w > 0.95) m = 1.0;
    // These were plain dots -- length(q - c) < 0.062 -- so the Rinnegan
    // carried six circles on its rings and never had a tomoe on it at all.
    // They are commas, like every other tomoe, with the tail following the
    // ring it sits on.
    vec2 q = w * vec2(cos(phi), sin(phi));
    if (rinTomoeD(q, sp) < 0.0) m = 1.0;
    return m;
}

float veinField(vec2 p) {
    float n = fbm(p * 3.1);
    return pow(clamp(1.0 - abs(n * 2.0 - 1.0), 0.0, 1.0), 7.0);
}

void main() {
    vec2 px = qt_TexCoord0 * itemSize;

    // --- the storm, part one: where each cell reads from ----------------
    //
    // Warping and tearing are done to the sampling position rather than to
    // the finished picture, so the grid itself twists and slips. Distorting
    // afterwards would only smear a picture that is still sitting straight.
    if (glitch > 0.001) {
        vec2 rel = px - itemSize * 0.5;
        float rr = length(rel) / max(radius, 1.0);
        // Spiral: tightest at the centre, unwinding outwards.
        float sa = glitch * 1.5 * exp(-rr * 0.75);
        float cs = cos(sa), sn = sin(sa);
        rel = vec2(cs * rel.x - sn * rel.y, sn * rel.x + cs * rel.y);
        px = itemSize * 0.5 + rel;

        // Horizontal tears: whole bands of rows slip sideways, re-rolled
        // several times a second so the picture never settles.
        float band = floor(px.y / (cellSize.y * 3.0));
        float r = hash(vec2(band, floor(time * 17.0)));
        if (r > 0.70) px.x += (r - 0.85) * 300.0 * glitch;
    }

    // --- the Rinnegan's wake: rings that move what they pass over -------
    //
    // Until now the rings were only light, and light alone reads as a
    // flicker. Water is recognised by what it does to things behind it, so
    // these push the sampling position out and back as they travel —
    // the ASCII grid itself bulges, right across the screen, not only
    // inside the eye.
    float rinWake = 0.0;
    if (evolve > 0.001 && evolve < 0.999 && stage >= 5.5) {
        vec2 rel = px - itemSize * 0.5;
        float len = max(length(rel), 0.001);
        float rr = len / max(radius, 1.0);
        vec2 dir = rel / len;

        // One travelling packet, not five repeating rings.
        //
        // The old version placed each ring with fract(), which snaps from
        // one back to zero — so every ring teleported from the far edge to
        // the centre within a single frame, five times a cycle. That was
        // the stutter: not a dropped frame, a genuine discontinuity in the
        // maths. A packet is what a ripple actually is — several crests
        // under one envelope, moving outward together, continuous from
        // start to finish.
        float front = evolve * 3.4;
        float band  = rr - front;
        float env   = exp(-band * band * 1.3);
        float disp  = sin(band * 9.5) * env;
        rinWake     = env;

        px += dir * disp * cellSize.y * 3.4 * (1.0 - evolve * 0.4);
    }

    // Decided once per character cell, so the whole cell shares one glyph
    // and one colour. That is what makes it read as text and not as a
    // blurred picture.
    vec2 cell   = floor(px / cellSize);
    vec2 centre = (cell + 0.5) * cellSize;
    vec2 inCell = (px - cell * cellSize) / cellSize;

    vec2 eye = itemSize * 0.5;
    vec2 d   = (centre - eye) / radius;
    float r2 = dot(d, d);

    // --- gaze ---------------------------------------------------------
    // Where the eye is pointing is decided in QML, not here. An eye does
    // not glide to wherever the pointer is: it lags, jumps, holds still and
    // trembles, and none of that can be computed from the current frame
    // alone — a shader has no memory of where it was looking a moment ago.
    // This value arrives already modelled.
    vec2 toCur = (cursor - eye) / radius;
    float curLen = length(toCur);
    // How close the pointer is, 1 on the eye and falling away fast. The
    // pupil tightens against it, the lids narrow, and the pupil draws out
    // into a vertical slit — the way a cat's does when something is near.
    float near = exp(-curLen * 1.15);

    float yaw = gaze.x;
    // Negated: item space counts y downwards, but the rotation below puts
    // the iris where n.y = -sin(pitch). Taking aim.y straight made the eye
    // look up when the pointer went down. Only y is affected — x already
    // lands on the same side it came from.
    float pitch = gaze.y;

    float material = 0.0;
    float v = 0.0;
    vec3 tint = vec3(1.0);

    if (r2 < 1.0) {
        float sz = sqrt(max(1.0 - r2, 0.002));
        vec3 n = vec3(d, sz);

        // Bring the normal back into the eyeball's own frame by undoing
        // the gaze. In that frame the iris is always at the pole, so it
        // stays a circle at any angle — the first version measured the
        // angle in screen space and tore it into a crescent.
        float cy = cos(-yaw),  sy = sin(-yaw);
        float cp = cos(-pitch), sp = sin(-pitch);
        vec3 ry = vec3(cy * n.x + sy * n.z, n.y, -sy * n.x + cy * n.z);
        vec3 nl = vec3(ry.x, cp * ry.y - sp * ry.z, sp * ry.y + cp * ry.z);

        float ang = acos(clamp(nl.z, -1.0, 1.0));
        // A pupil at 0.26 against an iris of 0.60 swallowed 43% of the
        // iris radius; with the lids covering top and bottom, all that was
        // left of the iris was two crescents either side of a dark middle.
        // The iris has to dominate: at 0.52 rad it projected to barely
        // half the eyeball, leaving the Sharingan pattern too few cells to
        // read at all. The pattern is the whole point of this eye.
        // A 12 mm iris in a 24 mm eyeball is 0.52 rad. Held a little wider
        // than life so the Sharingan still has cells to be drawn in, but
        // nowhere near the 0.80 it was, which projected to a 17 mm iris.
        float irisR  = 0.62;
        // Pupil diameter is the most consistent marker of cognitive
        // effort there is, so the machine's load is read straight into it.
        // Roughly a third again at full load, which is the order of change
        // a hard task actually produces.
        // Hippus: a real pupil never holds a diameter. It oscillates
        // continuously at roughly half to two cycles a second even under
        // perfectly steady light, and it is always visible. Three
        // incommensurate terms so it never repeats on a beat.
        float hippus = 0.020 * sin(time * 1.7)
                     + 0.013 * sin(time * 0.61 + 1.3)
                     + 0.007 * sin(time * 4.3  + 2.1);
        float pupilR = (0.125 + hippus)
                     * (1.0 - 0.42 * near)
                     * (1.0 + effort * 0.34);

        float lamb = clamp(dot(n, normalize(vec3(-0.45, -0.55, 0.75))), 0.0, 1.0);
        // Was 0.34 + 0.62: the sclera came out so bright and dense that
        // it read as a solid slab and swallowed the pattern beside it.
        // Thinner than it was, but not so thin that the eye stops
        // reading as a lit sphere.
        v = 0.46 + 0.50 * lamb;
        v *= 1.0 - 0.30 * smoothstep(0.80, 1.0, r2);
        material = 1.0;
        tint = vec3(1.0, 0.95, 0.94);

        // Capillaries live in the eyeball frame too, so they travel with
        // the surface instead of sliding across it.
        float vn = veinField(nl.xy * 2.4 + vec2(0.0, time * 0.01));
        // Keyed to the angle away from the iris, not to r2. With the
        // opening now wide and flat, nearly every visible sclera cell sits
        // at high r2, so the old test turned the whole white of the eye
        // into vessels.
        // Tired eyes are red eyes: the vessels reach further in as the
        // hours add up.
        float vm = vn * smoothstep(irisR + 0.12 - fatigue * 0.10,
                                   1.35 - fatigue * 0.25, ang);
        if (vm > 0.22) {
            material = 2.0;
            v = 0.40 + 0.60 * vm;
            tint = vec3(1.0, 0.17, 0.15);
        }

        // The Rinnegan takes the whole sphere: light purple ground, rings
        // from pupil to rim. It never enters the iris branch below.
        if (stage >= 5.5) {
            float w = clamp(ang / 1.5707963, 0.0, 1.0);
            // The reference ground is a light, nearly flat lavender --
            // the rings read as black lines drawn on it. Shading it down
            // to 0.24 turned the whole eye into a dark maze where the
            // linework and the ground were the same weight.
            tint = mix(vec3(0.86, 0.76, 0.98), vec3(0.66, 0.52, 0.86),
                       smoothstep(0.0, 1.0, w));
            // 0.74 put the ground on the densest glyphs in the atlas,
            // where every cell is a solid block and the picture turns into
            // bars. Light, but still inside the part of the ramp that has
            // characters to vary.
            v = 0.58 + 0.18 * lamb;

            // Water rings spreading out, over and over, while the eye
            // wakes — this is what the awakening actually looks like.
            if (evolve > 0.001 && evolve < 0.999) {
                // Five rings, not three, and wider — at three thin rings
                // the whole awakening moved the picture by under two per
                // cent and simply was not there to see.
                // The same packet, measured on the sphere so the crests
                // stay evenly spaced as the eye turns. Continuous, so the
                // light inside the eye no longer jumps either.
                float fb = w - evolve * 1.25;
                float eb = exp(-fb * fb * 9.0);
                float wave = (0.5 + 0.5 * sin(fb * 22.0)) * eb;
                float swell = (1.0 - abs(evolve - 0.4) * 1.8);
                v += wave * 0.95 + max(0.0, swell) * 0.10;
                tint = mix(tint, vec3(0.96, 0.90, 1.0),
                           clamp(wave, 0.0, 1.0));
            }

            float rphi = atan(nl.y, nl.x);
            // A slightly ragged writing edge, so the pattern does not
            // arrive as one clean expanding circle.
            float reveal = evolve <= 0.001 ? 1.0 : evolve * 1.12;
            if (rinnegan(w, rphi, spin) > 0.5
                && w <= reveal + 0.04 * sin(rphi * 9.0)) {
                v = 0.04;
                tint = vec3(0.10, 0.06, 0.20);
            }
            // No lit rim here any more. It existed because the ground
            // was dark and the tomoe vanished into the ringwork; against
            // a light lavender ground a black comma already stands on its
            // own, and a bright outline around it only reads as a halo.

            if (ang < pupilR) {
                v = 0.03;
                tint = vec3(0.26, 0.14, 0.42);
            }
        } else if (ang < irisR) {
            float u = ang / irisR;
            // Fibres measured around the pole of the eyeball's own frame.
            float phi = atan(nl.y, nl.x);
            // The fibres creep and the crypts breathe with the pupil —
            // the iris is muscle, and when it changes diameter the whole
            // stroma shifts. Keyed to hippus so the two move as one.
            // 44 stripes modulating v by +-0.14 put about three glyph
            // levels of noise across the whole iris, at the same spatial
            // frequency as the tomoe themselves -- the pattern had to
            // compete with the texture it was drawn on. Half the stripes,
            // half the swing.
            float fibre = 0.5 + 0.5 * sin(phi * 22.0
                                          + fbm(nl.xy * 6.0 + time * 0.04) * 4.5
                                          + hippus * 26.0);
            v = 0.26 + 0.62 * pow(u, 0.7) * (0.74 + 0.26 * fibre);
            v += 0.11 * exp(-pow((u - 0.88) * 10.0, 2.0));    // limbal caustic
            material = 3.0;
            // Crimson all the way out. The amber limbus suited a plain
            // eye but washed the Sharingan's red towards orange, and the
            // black pattern needs red behind it, not amber.
            tint = mix(vec3(1.0, 0.13, 0.09), vec3(1.0, 0.28, 0.13),
                       smoothstep(0.45, 1.0, u));

            // --- the Sharingan ---------------------------------------
            // Drawn in the iris plane, so it turns with the eyeball and
            // foreshortens with it instead of being pasted on flat.
            vec2 ip = u * vec2(cos(phi), sin(phi));
            // Every arm of this chain carries its own lower bound. Two of
            // them were written as bare upper bounds, so stage 0 -- the
            // plain eye, the default -- fell through the tomoe test and
            // was caught by whichever arm came next, stamping a pattern
            // across the resting iris in near-black. That is what made the
            // eye look like a dark hole with a lit rim.
            float mark = 0.0;

            float md = 1e9;                 // jarak ke tomoe terdekat
            if (stage >= 0.5 && stage < 3.5) {
                int n = int(stage + 0.5);
                for (int k = 0; k < 3; k++) {
                    if (k >= n) break;
                    md = min(md, tomoeD(ip, spin + float(k) * 2.09439510));
                }
                mark = md < 0.0 ? 1.0 : 0.0;
            } else if (stage >= 3.5 && stage < 4.5) {
                // The lower bound matters. Written as a bare `stage < 4.5`
                // this caught stage 0 as well -- the plain human eye, which
                // is the default -- because 0 fails the tomoe test above and
                // then falls straight through. So the resting eye had the
                // Mangekyo stamped across it in near-black, and what looked
                // like a dark iris was a mask that was never meant to be
                // drawn at all.
                mark = ellipses(ip, spin);                          // Mangekyo
            } else if (stage >= 4.5 && stage < 5.5) {
                // Eternal: his six-pointed star with Itachi's three
                // blades laid over it. This was max() of the two, which
                // adds the blades to the star in the same colour -- but
                // the blades are BLACK on the red star, the opposite
                // polarity. They have to cut into it, not join it. The
                // blades stop short of the rim so the star keeps its
                // points, and the dark hub in the middle is the pupil.
                float star  = ellipses(ip, spin);
                // Cut off at 0.72 the blades reached far enough out to
                // sever the star into separate scraps. In the reference
                // the three blades sit in the middle of the eye and the
                // star stays whole around them.
                float blade = u < 0.56 ? pinwheel(u, phi, spin * 0.6, mirror) : 0.0;
                mark = star * (1.0 - blade) * (1.0 - emsArcs(ip, spin));
            }

            // The pattern writes itself outward during an awakening, so a
            // stage change is something you watch happen rather than a
            // swap between two frames.
            // Sasuke's Mangekyo is the one that runs the other way round:
            // a red design on a black field, where every other Sharingan is
            // black on red. The ground goes dark for stages 4 and 5 and the
            // pattern becomes the bright part.
            bool inverted = stage > 3.5 && stage < 5.5;
            if (inverted) {
                // A flat dark field, not a dimmed one. Multiplying the lit
                // iris left a muddy gradient for the pattern to fight; the
                // design only reads when the ground is genuinely black.
                v = 0.05 + 0.03 * fibre;
                tint = vec3(0.22, 0.06, 0.06);
            }

            float reveal = evolve <= 0.001 ? 1.0 : evolve * 1.06;
            if (mark > 0.5 && u <= reveal) {
                if (inverted) {
                    v = 0.92 + 0.08 * fibre;
                    tint = vec3(1.0, 0.09, 0.05);
                } else {
                    v = 0.03 + 0.02 * fibre;
                    tint = vec3(0.26, 0.04, 0.04);
                }
            }

            // A lit edge hugging the outside of each tomoe. Without it the
            // mark and the pupil, both drawn near black, ran together into
            // one blot; with it the comma keeps its outline even where it
            // passes close to the pupil.
            if (!inverted && md > 0.0 && md < 0.072) {
                v = 0.97;
                tint = vec3(1.0, 0.46, 0.28);
            }

            // --- awakening -------------------------------------------
            // A ring of light travelling out from the pupil to the rim, so
            // a stage change reads as the eye turning over rather than as
            // one pattern being swapped for another between frames.
            if (evolve > 0.001 && evolve < 0.999) {
                float ring = exp(-pow((u - evolve) * 7.0, 2.0));
                v += ring * 1.1;
                tint = mix(tint, vec3(1.0, 0.92, 0.72), clamp(ring, 0.0, 1.0));
            }

            // Round at rest, a slit when something is close. Measured in
            // the iris plane so the shape foreshortens with the eyeball.
            float pu = pupilR / irisR;
            vec2 pe = ip / vec2(pu * mix(1.0, 0.34, near), pu * mix(1.0, 1.5, near));
            if (dot(pe, pe) < 1.0) {
                float p = length(pe);
                v = 0.03 + 0.10 * p * p;
                tint = vec3(0.5, 0.09, 0.09);
            }
        }

        vec3 h = normalize(normalize(vec3(-0.45, -0.55, 0.75)) + vec3(0, 0, 1));
        float spec = pow(clamp(dot(n, h), 0.0, 1.0), 48.0);
        v += spec * 0.75;
        if (spec > 0.25) tint = mix(tint, vec3(1.0), 0.75);
    } else {
        float fall = exp(-(r2 - 1.0) * 2.2);
        v = 0.26 * fall * (0.7 + 0.3 * fbm(d * 3.0));
        material = 0.0;
        tint = vec3(0.8, 0.40, 0.38);
    }

    // --- eyelids ------------------------------------------------------
    // Confined to the eye's own span. Unbounded parabolas kept rising with
    // x² until they crossed the middle of the screen, which is what turned
    // the lids into a diamond.
    // Both lids are the same arch scaled by how open the eye is, so they
    // meet exactly at the corners. Independent parabolas left a gap there
    // and the aperture came out as a hexagon with cut-off ends.
    // Built from measured anatomy rather than guessed. In eyeball radii:
    // the opening is +-1.21 wide, the upper margin sits 0.33 ABOVE centre
    // and the lower 0.50 below — a slot about 2.9 times wider than tall.
    // The previous shape was 1.25:1, very nearly a circle, and that is why
    // it never read as a human eye: an opening that round, with the whole
    // iris showing, is the shape a face makes when it is horrified.
    const float LID_W = 1.21;

    // The corners are not level. The upper lid peaks nasally and the lower
    // dips temporally, which is what gives a real eye its slant.
    float xn = d.x / LID_W;
    // One aperture for both lids. Giving them separate parabolas with
    // different offsets meant they reached zero at different x, leaving a
    // slice near each corner where the upper had closed and the lower had
    // not — the wings that kept appearing past the ends of the eye.
    float arch = clamp(1.0 - xn * xn, 0.0, 1.0);
    float archU = pow(arch, 1.15);
    float archL = pow(arch, 1.05);
    // The slant lives here instead: both margins tilt together, which is
    // what actually sets a human eye at an angle.
    float skew = 0.085 * xn;

    // The upper lid rides the gaze: look down and it comes down with you.
    float ride = clamp(-pitch * 0.55, -0.22, 0.22);

    // And tired eyes sit lower. A real lid droops before its owner
    // admits to being tired.
    float squint = (1.0 - 0.38 * near) * (1.0 - fatigue * 0.22);
    // An awakened eye is drawn wide open, and it has to be: the resting
    // fissure is 2.9:1, which clips away 28% of the iris height, and the
    // pattern lives exactly in the part that gets clipped.
    squint *= 1.0 + 0.32 * step(0.5, stage);
    // A blink is almost entirely the upper lid; the lower barely moves.
    float lidT = (-0.33 + ride + skew) * archU * squint * (1.0 - blink);
    float lidB = ( 0.50 + ride * 0.25 + skew) * archL * squint * (1.0 - blink * 0.18);
    // --- corneal catchlight -------------------------------------------
    //
    // The wet highlight, and the reason a drawn eye reads as wet instead
    // of matte. It belongs to the room, not to the eye, so it slides
    // across the cornea as the eyeball turns rather than travelling with
    // the iris. Two sources, because a real cornea catches more than one.
    if (r2 < 1.0) {
        vec2 lp = vec2(-0.40, -0.44) - vec2(yaw, pitch) * 0.34;
        float c1 = length((d - lp) * vec2(1.0, 1.12));
        // At 24 this blob reached 0.37 of an eyeball radius -- a third of
        // the eye, which washed straight over the iris and the pattern on
        // it. A real catchlight is a small bright point.
        float gl = exp(-c1 * c1 * 140.0);
        vec2 lp2 = vec2(0.31, 0.27) - vec2(yaw, pitch) * 0.24;
        float c2 = length(d - lp2);
        gl = max(gl, exp(-c2 * c2 * 320.0) * 0.6);
        // A wet eye flares, and a closing lid drags the highlight out.
        gl *= (1.0 + tear * 0.9) * (1.0 - blink * 0.85);
        if (gl > 0.04) {
            material = 1.0;
            v = max(v, gl * 1.08);
            tint = mix(tint, vec3(1.0), clamp(gl * 1.3, 0.0, 1.0));
        }
    }

    float edge = min(d.y - lidT, lidB - d.y);
    if (edge < 0.0) {
        v = 0.0; material = 0.0;
    } else if (edge < 0.028) {
        material = 4.0;
        v = 0.50 + 0.50 * (1.0 - edge / 0.045);
        tint = vec3(0.95, 0.33, 0.31);
    }

    // --- bleeding ------------------------------------------------------
    //
    // Not a tear. A tear is an event: it wells, runs, dries, and the state
    // goes back to zero, which is exactly why it could never be left on.
    // This is a standing streak -- once the Rinnegan is open the eye does
    // not stop -- with fresh beads running down inside the line it has
    // already laid.
    if (bleed > 0.001) {
        for (int k = 0; k < 2; k++) {
            // Two runs, the second thinner and set off from the first, the
            // way blood actually tracks down a face.
            float bx0   = k == 0 ? -0.26 : -0.44;
            float wob   = k == 0 ? 0.045 : 0.028;
            // Worked backwards from the cell count that reads as blood:
            // a trail about six cells across and a drop about twelve. The
            // threshold below cuts at |q| = 1.03 dry and 1.43 wet, so the
            // divisor is 1.03 / half-width.
            float thick = k == 0 ? 42.0  : 62.0;
            float lag   = k == 0 ? 1.0   : 0.72;

            // Over the 0.17 radii of cheek that is actually on screen a
            // frequency of 3.1 turns through half a radian -- a straight
            // line. Blood tracks down a face, it does not fall plumb.
            float bx    = bx0 + wob * sin(d.y * 15.0 + float(k) * 2.0);
            // Below the lower lid there is only about 0.17 of a radius of
            // screen left before the bottom edge. Reaching 1.25 meant the
            // streak's first seventh was all anyone ever saw, and the bead
            // running down it spent nearly all its time off-screen.
            float reach = lidB + bleed * 0.55 * lag;
            if (d.y < lidB - 0.02 || d.y > reach) continue;

            float along = (d.y - lidB) / max(reach - lidB, 1e-3);

            // Two drops on the way down rather than one, so the line is
            // never just a static mark waiting for something to happen.
            float drop = 0.0;
            for (int j = 0; j < 2; j++) {
                float hp = fract(time * 0.17 + float(k) * 0.37 + float(j) * 0.5) * 0.42;
                // Steeper above the drop than below it: a falling bead is
                // blunt at the bottom and drawn out into a neck behind.
                float dy = along - hp;
                float f  = dy > 0.0 ? dy * 9.0 : dy * 4.2;
                drop = max(drop, exp(-f * f));
            }

            // Width, not just brightness, is what makes this read as a
            // drip. The old line held one thickness from top to bottom and
            // the bead only brightened it, so it came out as a painted
            // band. Here the trail thins as it goes -- blood left behind
            // dries and narrows -- and swells out wherever a drop sits.
            float trailW = thick * (1.0 + along * 2.5);
            float wq     = mix(trailW, thick * 0.68, drop);
            float q      = (d.x - bx) * wq;
            // The trail behind is thin and dark; the drop itself is wet.
            float m      = exp(-q * q) * (0.38 + 0.62 * drop);

            if (m > 0.13) {
                material = 2.0;
                v = max(v, 0.22 + 0.70 * m);
                tint = mix(tint, vec3(0.74, 0.035, 0.025),
                           clamp(m * 3.4, 0.0, 1.0));
            }
        }
    }

    // --- tears ---------------------------------------------------------
    //
    // A bead wells at the lower lid margin, holds, breaks, and runs down
    // the cheek leaving a drying trail. Drawn out here, past the lids, so
    // it can leave the eye at all — anything inside that block is written
    // to zero the moment it crosses the lid line.
    if (tear > 0.001) {
        // Welling for the first fifth, then falling under gravity.
        float fall = tear < 0.2 ? 0.0 : pow((tear - 0.2) / 0.8, 1.7);
        float tx = -0.42 + 0.07 * sin(tear * 6.5);      // wanders as it runs
        // 1.05, not 1.6: below the lower lid there is only about half an
        // eyeball radius of screen left, so a longer fall spent its last
        // third below the bottom edge where nobody could see it.
        float ty = lidB + fall * 1.05;
        // Drawn at 8.5 this spread the bead across three quarters of an
        // eyeball radius -- a wedge the width of a cheek, which is the
        // cone that showed up on screen instead of a tear. A real bead is
        // two or three millimetres on a 24 mm eye, so about a tenth of a
        // radius.
        float bead = length((d - vec2(tx, ty)) * vec2(1.0, 0.72));
        // The trail is the stretch it has already crossed: between the lid
        // and the bead. Below the bead there is nothing yet, above the lid
        // there is eye, so both are pushed far out of range.
        float trail = abs(d.x - tx) * 9.0
                    + max(0.0, d.y - ty) * 9.0
                    + max(0.0, lidB - d.y) * 9.0;
        float wet = max(exp(-bead * 30.0), exp(-trail * 3.2) * 0.55)
                  * smoothstep(1.0, 0.72, tear);        // dries at the end
        if (wet > 0.10) {
            material = 1.0;
            v = max(v, 0.32 + 0.68 * wet);
            // Blood once the Mangekyo is open. That eye bleeds, and it is
            // the thing everyone remembers about it.
            // Mixed at 1.5 the trail kept most of whatever was under it
            // and came out a washed lavender. Blood has to arrive as
            // blood.
            tint = mix(tint, stage >= 3.5 ? vec3(1.0, 0.07, 0.05)
                                          : vec3(0.66, 0.85, 1.0),
                       clamp(wet * 3.2, 0.0, 1.0));
        }
    }

    // --- awakening, across the whole surface ---------------------------
    //
    // This used to live inside the iris branch, which is why the flash was
    // never seen: all of it happened inside a disc a few dozen cells wide,
    // and the eyelids wrote v to zero over everything around it. Out here
    // it crosses the orbit and the dark beyond, which is where an awakening
    // is supposed to be felt.
    if (evolve > 0.001 && evolve < 0.999) {
        float sr = length(d);                       // eyeball radii, unbounded
        float front = evolve * 3.4;
        float wave = exp(-pow((sr - front) * 2.6, 2.0));

        // The Rinnegan carries its own rings inside the eyeball. Letting
        // the global front cross the sphere as well flooded it with flat
        // purple and hid the very rings the awakening is about, so here it
        // only works on the orbit and the dark beyond — where it is joined
        // by the travelling wake.
        if (stage >= 5.5) {
            wave = sr < 1.0 ? 0.0 : max(wave * 0.4, clamp(rinWake, 0.0, 1.0) * 0.8);
        }

        v = max(v, wave * 0.95);
        // The Rinnegan's wake is its own colour; the amber front belongs
        // to the Sharingan stages.
        vec3 frontCol = stage >= 5.5 ? vec3(0.78, 0.62, 1.0)
                                     : vec3(1.0, 0.52, 0.26);
        tint = mix(tint, frontCol, clamp(wave, 0.0, 1.0));
        if (material < 0.5 && wave > 0.08) material = 2.0;

        if (evolve < 0.22) {                        // the flash
            float f = (1.0 - evolve / 0.22) * (stage >= 5.5 && sr < 1.0 ? 0.35 : 1.0);
            v = max(v, f * 0.92);
            tint = mix(tint, stage >= 5.5 ? vec3(0.88, 0.80, 1.0)
                                          : vec3(1.0, 0.88, 0.78), f * 0.85);
        }
    }

    // --- ink ----------------------------------------------------------
    v = clamp(v, 0.0, 1.0);
    // Animated dither. This was a plain hash of the cell, with no term in
    // time at all, which meant every flat region of the picture held one
    // frozen arrangement of characters forever. Only cells whose value
    // actually changed ever changed glyph, so the eye could be moving and
    // the image still read as a still. This is the single largest reason
    // the whole thing looked dead.
    //
    // Interpolated between two hashes rather than taken fresh each frame:
    // raw per-frame noise is a sandstorm, while a cell easing from one
    // level to the next reads as a surface that is alive.
    float tq = time * 8.0;
    float tf = floor(tq);
    float grain = mix(hash(cell + tf), hash(cell + tf + 1.0),
                      smoothstep(0.0, 1.0, tq - tf));
    float dith = (grain - 0.5) * (1.0 / LEVELS) * clamp(v * 2.6, 0.0, 1.0) * 1.5;
    // Was pow(v, 0.85), which is close to linear and pushed the whole
    // iris down to level 5 of 23 — a character so faint it read as empty
    // space, so the eye looked like a dark hole with a lit rim. The iris
    // is the subject of the picture; it has to sit in the middle of the
    // ramp, not at the bottom of it. At 0.62 the iris lands near 9 and
    // the sclera near 19, which is the spread the atlas was built for.
    float lvl = floor(clamp(pow(v, 0.62) + dith, 0.0, 1.0) * (LEVELS - 1.0) + 0.5);

    // Scrambled glyphs: the atlas is indexed, so corrupting a cell is
    // just handing it a different index — no second character set needed.
    if (glitch > 0.001) {
        float g = hash(cell + floor(time * 23.0));
        if (g < glitch * 0.42) {
            lvl = floor(hash(cell * 1.7 + time) * (LEVELS - 1.0));
            material = floor(hash(cell * 2.3 - time) * MATS);
        }
    }

    vec2 uv = vec2((lvl + inCell.x) / LEVELS, (material + inCell.y) / MATS);

    // Chromatic aberration, done on the glyph rather than the picture: the
    // three channels read the atlas a fraction of a cell apart, so the
    // letters themselves fringe red and blue.
    float ca = glitch * 0.013;
    vec3 ink = vec3(texture(atlas, uv + vec2(ca, 0.0)).r,
                    texture(atlas, uv).r,
                    texture(atlas, uv - vec2(ca, 0.0)).r);

    vec3 col = pow(max(tint, vec3(0.0001)), vec3(saturation)) * (0.30 + 1.00 * v);
    // The faint wash behind the glyph: lifted, because at 0.05 the gaps
    // between strokes were pure black and the characters floated with no
    // surface under them.
    vec3 rgb = col * ink + col * 0.10 * step(0.02, v);
    rgb += col * glow * v * v * 0.40;

    // Opaque, on its own near-black ground. Drawn as a transparent overlay
    // the wallpaper showed through every dark cell and the eye dissolved
    // into whatever photo was behind it.
    rgb += vec3(0.012, 0.004, 0.006);
    // Hard 1.0, not qt_Opacity: this is a wallpaper, it owns its ground.
    fragColor = vec4(rgb, 1.0);
}

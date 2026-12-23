#version 440
// Metropolis: every app a tower on an 8 x 8 grid of lots. A ray walks from lot to lot; in each it
// is tested against the tower's two boxes. Streets are wet and mirror the city once.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    float fov;
    float hot;        // lot under the pointer, -1 none
    float raze;       // 0-1, how far the hold to end it is
    float traffic;    // 0-1
    float rain;
    float peak;       // tallest tower
    vec2 size;
    vec3 eye;
    vec3 ex;
    vec3 ey;
    vec3 ez;
    vec4 beacon;      // x, top, z of the first to go; w: 1 when there is one
    mat4 h0; mat4 h1; mat4 h2; mat4 h3;   // heights, [i % 4][i / 4]
    mat4 a0; mat4 a1; mat4 a2; mat4 a3;   // light 0-1, + 2 x flags (1 first to go, 2 has a window, 4 system)
};
float hash(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}
float pick(mat4 a, mat4 b, mat4 c, mat4 d, int i) {
    int k = i & 15, q = i >> 4;
    mat4 m = q == 0 ? a : q == 1 ? b : q == 2 ? c : d;
    return m[k & 3][k >> 2];
}
struct Hit { float t; vec3 n; int lot; vec3 lo; vec3 hi; };
bool box(vec3 o, vec3 inv, vec3 lo, vec3 hi, inout Hit r, int lot) {
    vec3 a = (lo - o) * inv, b = (hi - o) * inv, mn = min(a, b), mx = max(a, b);
    float n = max(mn.x, max(mn.y, mn.z)), f = min(mx.x, min(mx.y, mx.z));
    if (n > f || n < 0.001 || n >= r.t) return false;
    r.t = n; r.lot = lot; r.lo = lo; r.hi = hi;
    r.n = -sign(inv) * step(mn.yzx, mn.xyz) * step(mn.zxy, mn.xyz);
    return true;
}
Hit walk(vec3 o, vec3 d) {
    Hit r; r.t = 1e5; r.lot = -1; r.n = vec3(0.0); r.lo = r.hi = vec3(0.0);
    d += vec3(equal(d, vec3(0.0))) * 1e-5;
    vec3 inv = 1.0 / d;
    vec3 a = (vec3(-4.0, 0.0, -4.0) - o) * inv, b = (vec3(4.0, peak + 0.01, 4.0) - o) * inv;
    vec3 mn = min(a, b), mx = max(a, b);
    float s = max(0.0, max(mn.x, max(mn.y, mn.z))), e = min(mx.x, min(mx.y, mx.z));
    if (s > e) return r;
    vec2 p = o.xz + d.xz * (s + 1e-4) + 4.0, c = clamp(floor(p), 0.0, 7.0), st = sign(d.xz);
    vec2 next = (c + max(st, 0.0) - 4.0 - o.xz) * inv.xz, dt = abs(inv.xz);
    for (int k = 0; k < 17; k++) {
        int i = int(c.y) * 8 + int(c.x);
        float h = pick(h0, h1, h2, h3, i);
        if (h > 0.002) {
            float w = 0.30 + 0.07 * hash(c + 3.1), cut = 0.55 + 0.3 * hash(c + 9.7);
            vec2 m = c - 3.5;
            bool two = h > 0.7;
            bool got = box(o, inv, vec3(m.x - w, 0.0, m.y - w), vec3(m.x + w, two ? h * cut : h, m.y + w), r, i);
            if (two) got = box(o, inv, vec3(m.x - w * 0.68, h * cut, m.y - w * 0.68), vec3(m.x + w * 0.68, h, m.y + w * 0.68), r, i) || got;
            if (got) return r;
        }
        if (min(next.x, next.y) > e) break;
        if (next.x < next.y) { c.x += st.x; next.x += dt.x; } else { c.y += st.y; next.y += dt.y; }
        if (c.x < 0.0 || c.y < 0.0 || c.x > 7.0 || c.y > 7.0) break;
    }
    return r;
}
vec3 sky(vec3 d) {
    vec3 c = vec3(0.012, 0.013, 0.016) + vec3(0.05, 0.052, 0.06) * exp(-max(d.y, 0.0) * 7.0);
    // stars and the moon, both in dots
    vec2 g = vec2(atan(d.x, d.z) * 60.0, d.y * 60.0), f = fract(g) - 0.5;
    float s = hash(floor(g));
    if (d.y > 0.02) c += step(0.985, s) * smoothstep(0.16, 0.06, length(f)) * (0.3 + 0.5 * hash(floor(g) + 5.0)) * (1.0 - 0.9 * rain);
    vec3 m = normalize(vec3(-0.55, 0.42, -0.72)), u = normalize(cross(vec3(0.0, 1.0, 0.0), m)), v = cross(m, u);
    vec2 q = vec2(dot(d, u), dot(d, v)) / 0.075;
    if (dot(d, m) > 0.0 && dot(q, q) < 1.0) {
        vec2 k = fract(q * 9.0) - 0.5;
        c += (1.0 - rain * 0.8) * smoothstep(0.42, 0.30, length(k)) * (0.35 + 0.6 * smoothstep(-0.7, 0.9, dot(q, vec2(0.8, 0.5))));
    }
    return c;
}
// what a tower looks like at p
vec3 tower(Hit r, vec3 p, vec3 d, float px) {
    float a = pick(a0, a1, a2, a3, r.lot), fl = floor(a * 0.5 + 0.001), lit = clamp(a - 2.0 * fl, 0.0, 1.0);
    bool doomed = mod(fl, 2.0) > 0.5, window = mod(floor(fl * 0.5), 2.0) > 0.5, sys = fl > 3.5;
    bool hot_ = abs(float(r.lot) - hot) < 0.5;
    vec2 cell = vec2(r.lot & 7, r.lot >> 3);
    vec3 moon = normalize(vec3(-0.55, 0.62, 0.5));
    vec3 c = vec3(0.022, 0.023, 0.027) + vec3(0.085, 0.087, 0.095) * max(0.0, dot(r.n, moon));
    c += vec3(0.05) * exp(-p.y * 3.5) * traffic;       // light from the street
    vec3 q = min(p - r.lo, r.hi - p);
    float side = abs(r.n.y) > 0.5 ? 0.0 : 1.0;
    if (side > 0.5) {
        float u = abs(r.n.x) > 0.5 ? p.z - r.lo.z : p.x - r.lo.x, w = abs(r.n.x) > 0.5 ? r.hi.z - r.lo.z : r.hi.x - r.lo.x;
        float n = floor(w / 0.075), pu = w / n, pv = 0.095;
        vec2 g = vec2(u / pu, p.y / pv), id = floor(g), f = (fract(g) - 0.5) * vec2(pu, pv);
        float face = r.n.x * 1.0 + r.n.z * 2.0 + 5.0;
        float s = hash(id + cell * 17.0 + face * 3.0), beat = floor(time * (0.15 + 0.5 * lit) + s * 9.0);
        float on = step(hash(id * 1.7 + cell * 31.0 + face + beat * 0.37), 0.05 + 0.9 * lit);
        float seen = 1.0 - smoothstep(0.35, 0.9, px / pu);         // far away the dots melt together
        float rad = 0.024, e = max(px * 0.8, 0.003);
        float dot_ = smoothstep(rad + e, rad - e, length(f));
        float glow = exp(-dot(f, f) * 700.0) * 0.22;
        float show = mix((0.05 + 0.9 * lit) * 0.20, on * (dot_ + glow) + (1.0 - on) * dot_ * 0.07, seen);
        vec3 ink = sys ? vec3(0.55, 0.57, 0.60) : vec3(1.0, 0.985, 0.95);
        if (doomed) ink = mix(ink, vec3(1.0, 0.32, 0.26), 0.75);
        c += ink * show * (0.55 + 0.45 * hash(id + 2.0)) * (hot_ ? 1.5 : 1.0) * step(p.y, r.hi.y - 0.03);
    } else {
        vec2 f = fract((p.xz - r.lo.xz) / 0.085) - 0.5;
        c += 0.05 * smoothstep(0.30, 0.18, length(f)) * (1.0 - smoothstep(0.02, 0.07, px));
    }
    // edges, like a drawing: brighter where the app has a window
    vec3 o = vec3(abs(r.n.x) > 0.5 ? 9.0 : q.x, abs(r.n.y) > 0.5 ? 9.0 : r.hi.y - p.y, abs(r.n.z) > 0.5 ? 9.0 : q.z);
    float edge = min(o.x, min(o.y, o.z)), wd = max(px * 0.9, 0.004);
    float line = 1.0 - smoothstep(wd * 0.6, wd * 1.6, edge);
    vec3 trim = doomed ? vec3(0.95, 0.22, 0.17) : vec3(window ? 0.80 : 0.24);
    c = mix(c, hot_ ? (doomed ? vec3(1.0, 0.4, 0.33) : vec3(1.0)) : trim, line * (hot_ ? 1.0 : 0.8));
    // held to end it: it goes dark and red from the top
    if (hot_ && raze > 0.0 && p.y > r.hi.y * (1.0 - raze)) c = mix(c * 0.2, vec3(0.9, 0.16, 0.12), 0.35 + 0.35 * step(0.5, fract(p.y * 18.0 + time * 2.0)));
    return c;
}
vec3 ground(vec3 p, float px) {
    vec3 c = vec3(0.012);
    vec2 g = p.xz + 4.0;
    float in_ = step(max(abs(p.x), abs(p.z)), 4.0);
    vec2 f = fract(g) - 0.5;
    float m = max(abs(f.x), abs(f.y));
    if (in_ > 0.5) {
        c = mix(vec3(0.010), vec3(0.030), smoothstep(0.42 + px, 0.42 - px, m));
        c += 0.09 * (1.0 - smoothstep(px * 0.6, px * 1.6, abs(m - 0.42)));
    } else {
        vec2 k = fract(p.xz * 2.0) - 0.5;
        c += 0.16 * smoothstep(0.09 + px * 2.0, 0.07, length(k)) * exp(-0.16 * max(0.0, length(p.xz) - 4.0)) * (1.0 - smoothstep(0.06, 0.2, px));
    }
    // cars, two lanes in every street
    if (max(abs(p.x), abs(p.z)) < 7.5) {
        for (int k = 0; k < 2; k++) {
            float along = k == 0 ? g.x : g.y, across = k == 0 ? g.y : g.x;
            float st = floor(across + 0.5), off = across - st;
            if (st < 0.0 || st > 8.0 || abs(off) > 0.09) continue;
            float dir = off > 0.0 ? 1.0 : -1.0, sp = 0.5 + 0.5 * hash(vec2(st, dir + float(k) * 7.0));
            float x = along * 2.2 - dir * time * sp * 2.2, id = floor(x);
            if (hash(vec2(id, st * 5.0 + dir + float(k) * 13.0)) > 0.06 + 0.62 * traffic) continue;
            vec2 q = vec2((fract(x) - 0.5) / 2.2, off - dir * 0.045);
            float head = smoothstep(0.018 + px, 0.010, length(q)), tail = exp(-abs(q.y) * 90.0) * smoothstep(0.0, 0.2, -q.x * dir) * step(-q.x * dir, 0.2) * 0.0;
            float beam = exp(-abs(q.y) * 70.0) * step(0.0, q.x * dir) * exp(-abs(q.x) * 16.0) * 0.28;
            c += (dir > 0.0 ? vec3(1.0) : vec3(0.62)) * (head + beam + tail);
        }
    }
    return c;
}
vec3 lamp(vec3 o, vec3 d, float t) {
    // the red light on the one Linux would end first
    if (beacon.w < 0.5) return vec3(0.0);
    vec3 q = beacon.xyz + vec3(0.0, 0.09, 0.0) - o;
    float k = dot(q, d);
    if (k < 0.0 || k > t + 0.12) return vec3(0.0);
    float r2 = max(0.0, dot(q, q) - k * k), on = 0.25 + 0.75 * pow(0.5 + 0.5 * sin(time * 3.2), 3.0);
    return vec3(1.0, 0.16, 0.12) * on * (0.0022 / (r2 + 0.0007) + 0.030 / (r2 + 0.07));
}
void main() {
    vec2 uv = (qt_TexCoord0 * 2.0 - 1.0) * vec2(size.x / size.y, -1.0) * fov;
    vec3 d = normalize(ez + ex * uv.x + ey * uv.y);
    float pixel = 2.0 * fov / size.y;
    Hit r = walk(eye, d);
    float tg = d.y < -1e-4 ? -eye.y / d.y : 1e5;
    vec3 c;
    float t;
    if (r.lot >= 0 && r.t < tg) {
        t = r.t;
        c = tower(r, eye + d * t, d, pixel * t);
        c += lamp(eye, d, t);
    } else if (tg < 60.0) {
        t = tg;
        vec3 p = eye + d * t;
        c = ground(p, pixel * t / max(0.25, -d.y) * 0.6);
        float ripple = rain * 0.02 * sin(dot(p.xz, vec2(90.0, 70.0)) + time * 9.0);
        vec3 m = normalize(vec3(d.x + ripple, -d.y, d.z - ripple));
        Hit q = walk(p + vec3(0.0, 0.001, 0.0), m);
        vec3 s = q.lot >= 0 ? tower(q, p + m * q.t, m, pixel * (t + q.t) * 1.6) : sky(m);
        s += lamp(p, m, q.t);
        c += s * (0.20 + 0.55 * pow(1.0 - m.y, 3.0) + 0.22 * rain);
        c += lamp(eye, d, t);
    } else {
        t = 60.0;
        c = sky(d) + lamp(eye, d, 1e4);
    }
    c = mix(sky(vec3(d.x, max(d.y, 0.0), d.z)), c, exp(-max(0.0, t - 9.0) * 0.055));
    if (rain > 0.5) {
        vec2 q = qt_TexCoord0 * size;
        q.x -= q.y * 0.12;
        for (int k = 0; k < 2; k++) {
            float gap = 26.0 + 22.0 * float(k), col = floor(q.x / gap), h = hash(vec2(col, float(k)));
            float y = q.y / (190.0 + 90.0 * float(k)) - time * (3.4 + h) + h * 31.0;
            if (hash(vec2(col, floor(y) + 9.0 * float(k))) > 0.5) continue;
            float x = q.x - (col + 0.2 + 0.6 * h) * gap;
            c += 0.10 * smoothstep(1.3, 0.3, abs(x)) * smoothstep(0.0, 0.2, fract(y)) * step(fract(y), 0.26);
        }
    }
    // the glow over the city
    vec3 near = eye + d * clamp(-dot(eye, d), 0.0, t);
    c += vec3(0.050, 0.051, 0.056) * exp(-dot(near.xz, near.xz) * 0.09) * exp(-max(near.y, 0.0) * 0.55) * (0.5 + traffic);
    c = c / (1.0 + 0.25 * c);
    c += (hash(qt_TexCoord0 * size + fract(time) * 61.0) - 0.5) * 0.010;
    fragColor = vec4(max(c, 0.0), 1.0) * qt_Opacity;
}

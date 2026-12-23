#version 440
// Atrium: shared scene of trace.frag and show.frag (build.sh puts this file in front of both).
// A hall (box), up to 8 windows and a poster as lit screens, a ceiling light, a chandelier of
// 32 tubes, four pillars with a gauge, two spheres, moons, a glass ball and a clock of balls. Lengths in metres, y up.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 o;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float frame;
    float count;
    float fov;                 // tan(half the vertical angle)
    float power;
    float fresh;
    vec2 size;
    vec2 res;
    vec3 eye; vec3 ex; vec3 ey; vec3 ez;          // camera, and the one of the last frame
    vec3 eye0; vec3 ex0; vec3 ey0; vec3 ez0;
    // columns: (centre, yaw) (half width, half height, -, -) (atlas u, v, du, dv)
    mat4 w0; mat4 w1; mat4 w2; mat4 w3; mat4 w4; mat4 w5; mat4 w6; mat4 w7; mat4 w8;    // the last one in use is the poster
    mat4 s0; mat4 s1;                             // 32 heights of the chandelier, 0-1
    vec4 level;                                   // of the four pillars, 0-1
    float time; float orbit; float bass; float rain;
};
layout(binding = 1) uniform sampler2D atlas;
layout(binding = 2) uniform sampler2D digits;
layout(binding = 3) uniform sampler2D light;

const vec3 HALL = vec3(12.5, 7.0, 12.5);      // half x, height, half z
const vec4 BALL1 = vec4(-3.5, 1.0, 1.6, 1.0), BALL2 = vec4(3.4, 0.62, 2.3, 0.62);
const vec3 CLOCK = vec3(0.0, 1.35, 0.2);
const float GAPB = 0.21, RADB = 0.094;        // clock balls: spacing, radius
const vec2 BITS = vec2(29.0, 7.0);
const vec3 LAMP = vec3(0.0, 6.98, 0.5);       // ceiling light, half size LSIZE
const vec2 LSIZE = vec2(4.5, 0.35);
const vec4 GLASSB = vec4(0.9, 0.5, 4.4, 0.5);
const vec3 HANG = vec3(0.0, 6.95, -0.6);      // chandelier: middle of its top, ring and tube radius
const float RING = 3.1, TUBER = 0.05, STEP = 0.19634954;
const float PILLZ = -10.7, PILLR = 0.42, GAUGE0 = 3.0, GAUGE1 = 6.5;
const float LAMPE = 1.5;                      // how bright the ceiling light is
const float FAR = 1e6;
const int FLOOR = 1, TOP = 2, WALLX0 = 3, WALLX1 = 4, WALLZ0 = 5, WALLZ1 = 6, CHROME = 7, CHALK = 8, DOTS = 9, BACK = 10, PILLAR = 19, LAMPI = 20, TUBE = 21, MOON = 22, GLASS = 23, SCREEN = 24;

mat4 W[9];
bool clear_ = false;                         // is the glass ball there? (light just passes it)
void setup() { W[0] = w0; W[1] = w1; W[2] = w2; W[3] = w3; W[4] = w4; W[5] = w5; W[6] = w6; W[7] = w7; W[8] = w8; }
float tube(int k) { int c = k & 3, r = (k >> 2) & 3; return 0.3 + 2.6 * (k < 16 ? s0[c][r] : s1[c][r]); }
float tubeE() { return 1.3 + 2.2 * bass; }
float pillx(int i) { return i == 0 ? -9.9 : i == 1 ? -5.2 : i == 2 ? 5.2 : 9.9; }
vec3 moon(int i) { float a = orbit * (1.0 + 0.35 * float(i)) + 2.1 * float(i); return BALL1.xyz + 1.27 * normalize(vec3(cos(a), 0.45 * sin(a + float(i)), sin(a))); }

struct Hit { float t; int id; vec3 n; vec2 uv; };

float ball(vec3 ro, vec3 rd, vec3 c, float r) {
    vec3 q = ro - c;
    float b = dot(q, rd), h = b * b - dot(q, q) + r * r;
    if (h < 0.0) return FAR;
    float t = -b - sqrt(h);
    return t > 1e-3 ? t : FAR;
}

void clock(vec3 ro, vec3 rd, inout Hit h) {
    vec3 e = vec3(BITS * GAPB * 0.5, RADB), m = 1.0 / rd, k = (ro - CLOCK) * m, s = abs(m) * e;
    vec3 a = -k - s, b = -k + s;
    float t0 = max(max(max(a.x, a.y), a.z), 0.0), t1 = min(min(b.x, b.y), b.z);
    if (t0 > t1 || t0 > h.t) return;
    ivec2 last = ivec2(-1);
    for (int i = 0; i < 9; i++) {
        vec3 p = ro + rd * mix(t0, t1, (float(i) + 0.5) / 9.0) - CLOCK;
        ivec2 c = ivec2(floor(p.xy / GAPB + BITS * 0.5));
        if (c == last || c.x < 0 || c.y < 0 || c.x >= int(BITS.x) || c.y >= int(BITS.y)) continue;
        last = c;
        if (texelFetch(digits, ivec2(c.x, int(BITS.y) - 1 - c.y), 0).r < 0.5) continue;
        vec3 at = CLOCK + vec3((vec2(c) + 0.5 - BITS * 0.5) * GAPB, 0.0);
        float t = ball(ro, rd, at, RADB);
        if (t < h.t) { h.t = t; h.id = DOTS; h.n = (ro + rd * t - at) / RADB; return; }
    }
}

void chandelier(vec3 ro, vec3 rd, inout Hit h) {
    if (max(ro.y, ro.y + rd.y * h.t) < HANG.y - 2.95) return;
    vec2 q = ro.xz - HANG.xz, d = rd.xz;
    float a = dot(d, d), b = dot(q, d), e = b * b - a * (dot(q, q) - RING * RING);
    if (e < 0.0 || a < 1e-6) return;
    e = sqrt(e);
    for (int i = 0; i < 2; i++) {
        float t = (-b + (i == 0 ? -e : e)) / a, y = ro.y + rd.y * t;
        if (t < 0.0 || y > HANG.y + 0.3 || y < HANG.y - 3.2) continue;
        vec2 p = q + d * t;
        int k = int(floor(atan(p.y, p.x) / STEP + 0.5)) & 31;
        vec2 c = RING * vec2(cos(float(k) * STEP), sin(float(k) * STEP)), v = q - c;
        float bb = dot(v, d), ee = bb * bb - a * (dot(v, v) - TUBER * TUBER);
        if (ee < 0.0) continue;
        ee = sqrt(ee);
        float t0 = (-bb - ee) / a, t1 = (-bb + ee) / a, low = HANG.y - tube(k);
        if (ro.y + rd.y * t0 < low && ro.y + rd.y * t1 > low) t0 = (low - ro.y) / rd.y;        // from below
        y = ro.y + rd.y * t0;
        if (t0 < 1e-3 || t0 > h.t || y > HANG.y || y < low - 1e-3) continue;
        h.t = t0; h.id = TUBE; h.n = vec3((v + d * t0) / TUBER, 0.0).xzy;
        return;
    }
}
void pillars(vec3 ro, vec3 rd, inout Hit h) {
    if (min(ro.z, ro.z + rd.z * h.t) > PILLZ + PILLR) return;
    float a = dot(rd.xz, rd.xz);
    for (int i = 0; i < 4; i++) {
        vec2 v = ro.xz - vec2(pillx(i), PILLZ);
        float b = dot(v, rd.xz), e = b * b - a * (dot(v, v) - PILLR * PILLR);
        if (e < 0.0) continue;
        float t = (-b - sqrt(e)) / a;
        if (t < 1e-3 || t > h.t) continue;
        h.t = t; h.id = PILLAR; h.n = vec3((v + rd.xz * t) / PILLR, 0.0).xzy; h.uv = vec2(float(i), ro.y + rd.y * t);
    }
}
void moons(vec3 ro, vec3 rd, inout Hit h) {
    vec3 q = ro - BALL1.xyz;
    float b = dot(q, rd);
    if (b * b - dot(q, q) + 1.9 < 0.0) return;
    for (int i = 0; i < 3; i++) {
        vec3 c = moon(i);
        float r = 0.10 - 0.02 * float(i), t = ball(ro, rd, c, r);
        if (t < h.t) { h.t = t; h.id = MOON; h.n = (ro + rd * t - c) / r; }
    }
}
// the lit part of a pillar's gauge: 1, the unlit groove: 0, elsewhere -1
float gauge(Hit h) {
    if (h.n.z < 0.0 || abs(h.n.x) > 0.24 || h.uv.y < GAUGE0 || h.uv.y > GAUGE1) return -1.0;
    return h.uv.y < mix(GAUGE0, GAUGE1, level[int(h.uv.x)]) ? 1.0 : 0.0;
}

Hit shoot(vec3 ro, vec3 rd) {
    Hit h; h.t = FAR; h.id = 0; h.n = vec3(0, 1, 0); h.uv = vec2(0);
    float tx = ((rd.x > 0.0 ? HALL.x : -HALL.x) - ro.x) / rd.x, tz = ((rd.z > 0.0 ? HALL.z : -HALL.z) - ro.z) / rd.z;
    float ty = ((rd.y > 0.0 ? HALL.y : 0.0) - ro.y) / rd.y;
    if (tx < ty && tx < tz) { h.t = tx; h.id = rd.x > 0.0 ? WALLX1 : WALLX0; h.n = vec3(-sign(rd.x), 0, 0); }
    else if (tz < ty) { h.t = tz; h.id = rd.z > 0.0 ? WALLZ1 : WALLZ0; h.n = vec3(0, 0, -sign(rd.z)); }
    else {
        h.t = ty; h.id = rd.y > 0.0 ? TOP : FLOOR; h.n = vec3(0, -sign(rd.y), 0);
        vec2 q = abs((ro + rd * ty).xz - LAMP.xz);
        if (rd.y > 0.0 && q.x < LSIZE.x && q.y < LSIZE.y) h.id = LAMPI;
    }
    for (int i = 0; i < int(count); i++) {
        vec3 c = W[i][0].xyz, n = vec3(sin(W[i][0].w), 0, cos(W[i][0].w));
        float d = dot(rd, n), t = dot(c - ro, n) / d;
        if (t < 1e-3 || t > h.t) continue;
        vec3 p = ro + rd * t - c;
        vec2 q = vec2(p.x * n.z - p.z * n.x, p.y) / W[i][1].xy;
        if (abs(q.x) > 1.0 || abs(q.y) > 1.0) continue;
        h.t = t; h.id = (d < 0.0 ? SCREEN : BACK) + i; h.n = d < 0.0 ? n : -n; h.uv = vec2(q.x, -q.y) * 0.5 + 0.5;
    }
    float t = ball(ro, rd, BALL1.xyz, BALL1.w);
    if (t < h.t) { h.t = t; h.id = CHROME; h.n = (ro + rd * t - BALL1.xyz) / BALL1.w; }
    t = ball(ro, rd, BALL2.xyz, BALL2.w);
    if (t < h.t) { h.t = t; h.id = CHALK; h.n = (ro + rd * t - BALL2.xyz) / BALL2.w; }
    if (clear_) { t = ball(ro, rd, GLASSB.xyz, GLASSB.w); if (t < h.t) { h.t = t; h.id = GLASS; h.n = (ro + rd * t - GLASSB.xyz) / GLASSB.w; } }
    clock(ro, rd, h);
    moons(ro, rd, h);
    pillars(ro, rd, h);
    chandelier(ro, rd, h);
    return h;
}

float albedo(int id) {
    return id == PILLAR ? 0.45 : id == FLOOR ? 0.30 : id == CHALK || id == DOTS ? 0.88 : id == CHROME ? 0.0 : id >= BACK && id < LAMPI ? 0.10 : id == TOP ? 0.35 : 0.52;
}
// what a screen shows, linear; lod blurs it
vec3 screen(int i, vec2 uv, float lod) {
    vec4 r = W[i][2];
    vec3 c = textureLod(atlas, r.xy + clamp(uv, 0.004, 0.996) * r.zw, lod).rgb;
    return c * c;
}
vec3 primary(vec2 uv) { vec2 q = (uv * 2.0 - 1.0) * vec2(size.x / size.y, -1.0) * fov; return normalize(ez + ex * q.x + ey * q.y); }
const vec3 GLOW = vec3(0.030);                // even a black screen gives off a little

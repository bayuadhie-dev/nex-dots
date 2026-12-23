#version 440
// Cosmos: folders as glass spheres, files as planets in half-tone dots, lit by the pointer.
// Up to 96 circles in screen pixels, 4 to a matrix, big ones first: x, y, radius, kind + seed.
// kind: 0 folder, 1 file, 2 video, 3 image, 4 archive, 5 sound, 6 text, 7 rest, 8 free, 9 disk; + 16 junk
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    float count;
    float hot;        // which circle is under the pointer, -1 none
    float raze;       // 0-1, how far the hold to throw it away is
    float scan;       // 1 while the first scan runs
    float part;       // how much of it is done
    vec2 size;
    vec2 lamp;        // the pointer
    vec2 drift;       // moves the stars
    mat4 m0;
    mat4 m1;
    mat4 m2;
    mat4 m3;
    mat4 m4;
    mat4 m5;
    mat4 m6;
    mat4 m7;
    mat4 m8;
    mat4 m9;
    mat4 m10;
    mat4 m11;
    mat4 m12;
    mat4 m13;
    mat4 m14;
    mat4 m15;
    mat4 m16;
    mat4 m17;
    mat4 m18;
    mat4 m19;
    mat4 m20;
    mat4 m21;
    mat4 m22;
    mat4 m23;
};
float hash(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}
float noise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
// half-tone: a dot on a grid of g pixels, as big as b is bright
float dots(vec2 p, float g, float b) {
    vec2 f = (fract(p / g) - 0.5) * g;
    float r = sqrt(clamp(b, 0.0, 1.0)) * g * 0.56;
    return smoothstep(r + 0.6, r - 0.6, length(f)) * step(0.02, b);
}
// how light the surface is at n, by kind of file
float skin(float kind, vec3 n, float seed) {
    float a = seed * 40.0 + time * (0.10 + 0.12 * seed), tip = 0.35 * (seed - 0.5);
    n.xy = mat2(cos(tip), sin(tip), -sin(tip), cos(tip)) * n.xy;
    n.xz = mat2(cos(a), sin(a), -sin(a), cos(a)) * n.xz;
    float lon = atan(n.x, n.z), lat = asin(clamp(n.y, -1.0, 1.0));
    if (kind < 1.5) return 0.55 + 0.45 * noise(n.xy * 2.6 + n.z * 1.7 + seed * 50.0);
    if (kind < 2.5) return 0.35 + 0.65 * step(0.5, fract(lon * 2.546));                                   // film: upright bars
    if (kind < 3.5) { float v = noise(vec2(lon * 2.2, lat * 3.0) + seed * 90.0); return 0.35 + 0.65 * smoothstep(0.35, 0.62, v); }     // land and sea
    if (kind < 4.5) return 0.45 + 0.55 * smoothstep(-0.3, 0.3, sin(lat * 11.0 + 0.6 * sin(lon * 2.0)));   // a gas giant
    if (kind < 5.5) return 0.4 + 0.6 * abs(sin(lon * 5.0) * cos(lat * 4.0));
    return 0.4 + 0.6 * step(0.42, fract(lat * 4.2)) * step(0.12, noise(vec2(lon * 5.0, floor(lat * 4.2) * 9.0)));          // lines of text
}
void one(vec4 q, float nr, vec2 p, inout vec3 c) {
    vec2 v = p - q.xy;
    float R = q.z, d = length(v);
    if (R < 0.8 || d > R * 1.02 + 2.0) return;
    float raw = floor(q.w), seed = fract(q.w), kind = mod(raw, 16.0), junk = step(15.5, raw);
    float seen = smoothstep(1.5, 6.0, R), over = 1.0 - step(0.5, abs(nr - hot));
    float in_ = smoothstep(R + 0.7, R - 0.7, d);
    vec3 ink = mix(vec3(1.0, 0.99, 0.97), vec3(1.0, 0.36, 0.30), junk);
    vec2 to = lamp - q.xy;
    vec3 L = normalize(vec3(to, 0.45 * size.y));
    vec2 l2 = to / max(length(to), 1.0);
    float rim = smoothstep(1.7, 0.4, abs(d - R + 1.0));
    vec2 u = v / R;
    if (kind < 0.5 || kind > 8.5) {
        // glass: clear in the middle, dots gather at the edge, light runs round the rim
        float e = pow(min(d / R, 1.0), 7.0), facing = 0.5 + 0.5 * dot(normalize(v + 1e-4), l2);
        c = mix(c, c * 0.80 + ink * 0.012, in_ * seen);
        c += ink * in_ * seen * dots(v, 5.0, e * (0.10 + 0.55 * facing * facing)) * 0.5 * smoothstep(20.0, 60.0, R);
        c += ink * rim * seen * (0.22 + 0.60 * facing * facing + 0.5 * over);
        float glint = smoothstep(0.10, 0.0, abs(length(u) - 0.90)) * smoothstep(0.90, 1.0, dot(normalize(v + 1e-4), l2));
        c += ink * glint * 0.35 * seen * smoothstep(12.0, 40.0, R);
        if (R < 14.0) c += ink * in_ * seen * 0.16;
        c += ink * in_ * over * 0.035;
    } else if (kind > 7.5) {
        // free space: nothing there, only its outline in dots
        float a = atan(v.y, v.x) * floor(R * 0.42) / 3.14159;
        c += vec3(0.75) * smoothstep(2.4, 1.2, length(vec2((fract(a + time * 0.4) - 0.5) * 7.4, d - R + 2.5))) * seen;
    } else if (kind > 6.5) {
        // many small things: a cloud
        vec2 g = v / 9.0, id = floor(g), o = vec2(hash(id + seed * 60.0), hash(id + 7.0 + seed * 60.0)) * 0.6 + 0.2;
        float s = hash(id + 3.0), tw = 0.6 + 0.4 * sin(time * (0.6 + s) + s * 40.0);
        c += ink * in_ * seen * smoothstep(1.7, 0.7, length((fract(g) - o) * 9.0)) * (0.15 + 0.75 * s) * tw * smoothstep(1.0, 0.35, d / R);
        c += ink * rim * 0.10 * seen;
    } else {
        // archives wear a ring, so their ball is smaller
        float k = kind > 3.5 && kind < 4.5 && R > 16.0 ? 0.66 : 0.94, D = length(u) / k;
        vec2 w = mat2(0.94, 0.34, -0.34, 0.94) * u;
        float ring = length(vec2(w.x, w.y * 3.6)), band = k < 0.9 ? smoothstep(0.73, 0.76, ring) * smoothstep(0.97, 0.94, ring) * (0.55 + 0.45 * step(0.4, fract(ring * 13.0))) : 0.0;
        float ball = smoothstep(1.0 + 1.0 / (R * k), 1.0 - 1.0 / (R * k), D);
        vec3 n = vec3(u / k, sqrt(max(0.0, 1.0 - D * D)));
        float lit = max(0.0, dot(n, L)), g = clamp(R * 0.075, 3.4, 7.0);
        float b = skin(kind, n, seed) * (0.05 + 1.05 * lit) + pow(max(0.0, reflect(-L, n).z), 24.0) * 0.4;
        c = mix(c, vec3(0.010) + ink * 0.05 * lit, ball * seen);
        float flat_ = smoothstep(9.0, 22.0, R);
        c += ink * ball * seen * mix(b * 0.55, dots(v, g, b), flat_) * (0.80 + 0.35 * over);
        c += ink * seen * smoothstep(1.6, 0.3, abs(length(v) - R * k + 0.8)) * (0.12 + 0.35 * lit + 0.6 * over) * step(8.0, R);
        float front = step(0.0, w.y) + step(1.0, D);
        c = mix(c, ink * (0.25 + 0.5 * max(0.0, dot(normalize(vec3(u, 0.6)), L))), band * min(front, 1.0) * seen * 0.85);
    }
    // held to throw it away: it burns up from the edge
    if (over > 0.5 && raze > 0.0) {
        float e = d / R + 0.16 * (noise(v * 0.09 + time * 2.0) - 0.5);
        float gone = 1.0 - raze;
        c = mix(c, vec3(0.0), in_ * step(gone, e) * 0.92);
        c += vec3(1.0, 0.30, 0.16) * in_ * smoothstep(0.07, 0.0, abs(e - gone)) * 1.2;
    }
}
void four(mat4 m, float nr, vec2 p, inout vec3 c) {
    one(m[0], nr, p, c); one(m[1], nr + 1.0, p, c); one(m[2], nr + 2.0, p, c); one(m[3], nr + 3.0, p, c);
}
void main() {
    vec2 p = qt_TexCoord0 * size;
    vec3 c = vec3(0.010, 0.010, 0.012);
    // three depths of stars and a faint cloud in dots
    for (int k = 0; k < 3; k++) {
        float s = 46.0 + 30.0 * float(k);
        vec2 g = (p + drift * (0.25 + 0.35 * float(k))) / s + 40.0 * float(k), id = floor(g);
        float h = hash(id);
        if (h > 0.62) c += (0.12 + 0.55 * hash(id + 5.0)) * (0.7 + 0.3 * sin(time * (0.5 + h) + h * 90.0)) * smoothstep(1.5, 0.5, length((fract(g) - 0.2 - 0.6 * vec2(hash(id + 1.0), hash(id + 2.0))) * s));
    }
    vec2 h = (p + drift * 0.12) / size.y;
    float mist = noise(h * 2.3 + 3.0) * noise(h * 5.1 - time * 0.01) ;
    c += vec3(0.16, 0.16, 0.18) * dots(p, 6.0, max(0.0, mist - 0.22) * 0.5);
    if (scan > 0.001) {
        // the first scan: a disc of dust that thickens as the disk is read
        vec2 v = (p - size * 0.5) / size.y;
        v.y *= 2.1;
        float r = length(v), a = atan(v.y, v.x) + time * 0.22 / (r + 0.12);
        vec2 g = vec2(a * 14.0, r * 60.0), id = vec2(mod(floor(g.x), 88.0), floor(g.y));
        float s = hash(id), on = step(s, 0.10 + 0.75 * part);
        c += scan * on * smoothstep(0.42, 0.20, length(fract(g) - 0.5)) * smoothstep(0.56, 0.30, r) * smoothstep(0.05, 0.12, r) * (0.3 + 0.7 * hash(id + 4.0));
        c += scan * 0.05 * exp(-r * r * 30.0);
    }
    if (count > 0.0) four(m0, 0.0, p, c);
    if (count > 4.0) four(m1, 4.0, p, c);
    if (count > 8.0) four(m2, 8.0, p, c);
    if (count > 12.0) four(m3, 12.0, p, c);
    if (count > 16.0) four(m4, 16.0, p, c);
    if (count > 20.0) four(m5, 20.0, p, c);
    if (count > 24.0) four(m6, 24.0, p, c);
    if (count > 28.0) four(m7, 28.0, p, c);
    if (count > 32.0) four(m8, 32.0, p, c);
    if (count > 36.0) four(m9, 36.0, p, c);
    if (count > 40.0) four(m10, 40.0, p, c);
    if (count > 44.0) four(m11, 44.0, p, c);
    if (count > 48.0) four(m12, 48.0, p, c);
    if (count > 52.0) four(m13, 52.0, p, c);
    if (count > 56.0) four(m14, 56.0, p, c);
    if (count > 60.0) four(m15, 60.0, p, c);
    if (count > 64.0) four(m16, 64.0, p, c);
    if (count > 68.0) four(m17, 68.0, p, c);
    if (count > 72.0) four(m18, 72.0, p, c);
    if (count > 76.0) four(m19, 76.0, p, c);
    if (count > 80.0) four(m20, 80.0, p, c);
    if (count > 84.0) four(m21, 84.0, p, c);
    if (count > 88.0) four(m22, 88.0, p, c);
    if (count > 92.0) four(m23, 92.0, p, c);
    c = c / (1.0 + 0.2 * c);
    c += (hash(p + fract(time) * 61.0) - 0.5) * 0.010;
    fragColor = vec4(max(c, 0.0), 1.0) * qt_Opacity;
}

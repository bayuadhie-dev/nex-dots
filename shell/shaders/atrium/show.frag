// The picture, at full resolution: surfaces take their light from the traced one; screens are
// shown as they are; the wet floor, the balls and the chrome mirror (blurred with distance).
float noise(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
    vec4 h = fract(sin(vec4(dot(i, vec2(127.1, 311.7)), dot(i + vec2(1, 0), vec2(127.1, 311.7)), dot(i + vec2(0, 1), vec2(127.1, 311.7)), dot(i + 1.0, vec2(127.1, 311.7)))) * 43758.5);
    return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y); }

vec3 traced(vec2 uv, int id, float dist) {
    vec2 q = uv * res - 0.5, f = fract(q); ivec2 b = ivec2(floor(q));
    vec3 s = vec3(0), any = vec3(0); float w = 0.0;
    for (int i = 0; i < 4; i++) {
        ivec2 e = ivec2(i & 1, i >> 1);
        vec4 t = texelFetch(light, clamp(b + e, ivec2(0), ivec2(res) - 1), 0);
        float k = (e.x == 1 ? f.x : 1.0 - f.x) * (e.y == 1 ? f.y : 1.0 - f.y) + 1e-3, i2 = floor(t.w / 64.0);
        any += t.rgb * 0.25;
        k *= int(i2) == id ? exp(-abs(t.w - i2 * 64.0 - dist) * 6.0 / (0.2 + dist)) : 0.0;
        s += t.rgb * k; w += k;
    }
    return w > 1e-4 ? s / w : any;
}
// light at a point seen only in a mirror: every light as a spot, no shadows
vec3 rough(vec3 p, vec3 n) {
    vec3 s = vec3(0.03);
    for (int i = 0; i < int(count); i++) {
        vec3 c = W[i][0].xyz, ln = vec3(sin(W[i][0].w), 0, cos(W[i][0].w)), d = c - p;
        float l2 = dot(d, d) + 0.6; d /= sqrt(l2);
        s += (screen(i, vec2(0.5), 8.0) + GLOW) * power * max(dot(d, n), 0.0) * max(-dot(d, ln), 0.0) / l2 * 4.0 * W[i][1].x * W[i][1].y / 3.1416;
    }
    vec3 g = HANG - vec3(0, 0.7, 0) - p; float g2 = dot(g, g) + 1.0;
    s += tubeE() * vec3(1.0, 0.95, 0.88) * max(dot(g / sqrt(g2), n), 0.0) / g2 * 3.0;
    vec3 d = LAMP - p; float l2 = dot(d, d); d /= sqrt(l2);
    return s + LAMPE * max(dot(d, n), 0.0) * max(d.y, 0.0) / l2 * 4.0 * LSIZE.x * LSIZE.y / 3.1416;
}
// markings in the floor: the dot grid of the shell
float tint(vec3 p, int id, float dist) {
    if (id != FLOOR) return 1.0;
    float r = length(fract(p.xz / 0.5) - 0.5) * 0.5, e = 0.0012 * dist;
    return 1.0 + 1.3 * (1.0 - smoothstep(0.035 - e, 0.035 + e, r)) * exp(-dist * 0.07);
}
// a ray through the glass ball: in at p, bent twice, out again
void through(inout vec3 p, inout vec3 d, vec3 n) {
    vec3 e = refract(d, n, 1.0 / 1.45);
    p += e * (-2.0 * GLASSB.w * dot(n, e));
    vec3 m = (p - GLASSB.xyz) / GLASSB.w, f = refract(e, -m, 1.45);
    d = dot(f, f) > 0.1 ? f : reflect(e, -m);
    p += m * 2e-3;
}
// rings running over the wet floor, from places that change; more when it rains outside
vec2 ripple(vec2 p) {
    vec2 s = vec2(0);
    for (int i = 0; i < 4; i++) {
        float t = time * (0.22 + 0.25 * rain) + float(i) * 0.25, k = floor(t), f = t - k;
        vec2 c = (fract(sin(vec2(k * 12.9 + float(i) * 78.2, k * 39.3 + float(i) * 11.1)) * 43758.5) - 0.5) * vec2(13.0, 11.0) + vec2(0, 1.5), v = p - c;
        float d = length(v) + 1e-3, w = d - f * 4.5;
        s += v / d * sin(w * 16.0) * exp(-w * w * 9.0) * (1.0 - f) * (1.0 - f);
    }
    return s * (0.6 + 0.6 * rain + 1.2 * bass);
}
// dust floating in the light: points on six upright sheets
float dust(vec3 rd, float far) {
    float s = 0.0;
    for (int i = 0; i < 6; i++) {
        float t = (6.5 - 2.4 * float(i) - eye.z) / rd.z;
        if (t < 0.6 || t > far) continue;
        vec2 p = (eye + rd * t).xy * 1.15 + vec2(0.05 * sin(time * 0.13 + float(i)), -0.03 * time) + float(i) * 7.3, c = floor(p);
        vec2 r = fract(sin(vec2(dot(c, vec2(127.1, 311.7)), dot(c, vec2(269.5, 183.3)))) * 43758.5);
        float d = length(fract(p) - 0.15 - 0.7 * r), e = 0.0012 * t;
        s += (1.0 - smoothstep(0.007, 0.009 + e + 0.006, d)) * (0.4 + 0.6 * sin(time * (0.4 + r.x) + r.y * 6.3)) * step(0.35, r.x);
    }
    return max(s, 0.0);
}
vec3 mirror(vec3 p, vec3 d, float blur) {
    Hit h = shoot(p, d);
    if (h.id >= SCREEN) return (screen(h.id - SCREEN, h.uv, clamp(log2(1.0 + h.t * blur * 90.0), 0.0, 7.0)) + GLOW * 0.3) * power * 0.42;
    vec3 q = p + d * h.t;
    if (h.id == GLASS) { through(q, d, h.n); clear_ = false; h = shoot(q, d); clear_ = true; q += d * h.t;
        if (h.id >= SCREEN) return (screen(h.id - SCREEN, h.uv, 2.0) + GLOW * 0.3) * power * 0.42; }
    if (h.id == LAMPI) return vec3(LAMPE);
    if (h.id == TUBE) return tubeE() * vec3(1.0, 0.95, 0.88);
    if (h.id == MOON) return vec3(1.1);
    if (h.id == PILLAR) { float g = gauge(h); if (g >= 0.0) return vec3(g > 0.5 ? 1.3 : 0.01); }
    if (h.id == CHROME) { d = reflect(d, h.n); q += h.n * 2e-3; h = shoot(q, d);
        if (h.id >= SCREEN) return (screen(h.id - SCREEN, h.uv, 3.0) + GLOW * 0.3) * power * 0.42;
        q += d * h.t; }
    if (h.id == DOTS) return vec3(1.1);
    return albedo(h.id) * tint(q, h.id, h.t + 4.0) * rough(q, h.n);
}

vec3 look(vec2 uv, out int id) {
    vec3 rd = primary(uv);
    Hit h = shoot(eye, rd);
    vec3 p = eye + rd * h.t;
    id = h.id;
    if (h.id >= SCREEN) { vec4 r = W[h.id - SCREEN][2]; return textureLod(atlas, r.xy + h.uv * r.zw, clamp(log2(h.t / 3.4), 0.0, 3.0)).rgb; }
    vec3 c;
    if (h.id == LAMPI) c = vec3(LAMPE);
    else if (h.id == TUBE) c = tubeE() * vec3(1.0, 0.95, 0.88) * (0.55 + 0.6 * max(-dot(rd.xz, h.n.xz), 0.0));
    else if (h.id == MOON) c = vec3(0.4 + 1.3 * max(-dot(rd, h.n), 0.0));
    else if (h.id == GLASS) {
        float f = 0.04 + 0.96 * pow(1.0 - max(-dot(rd, h.n), 0.0), 5.0);
        vec3 q = p, d = rd;
        through(q, d, h.n);
        clear_ = false;
        c = mirror(q, d, 0.004) * 0.94 * (1.0 - f) + mirror(p + h.n * 2e-3, reflect(rd, h.n), 0.004) * f;
        clear_ = true;
    }
    else if (h.id == CHROME) c = mirror(p + h.n * 2e-3, reflect(rd, h.n), 0.01) * 0.88;
    else {
        c = albedo(h.id) * tint(p, h.id, h.t) * traced(uv, h.id, h.t);
        float f = pow(1.0 - max(-dot(rd, h.n), 0.0), 5.0);
        if (h.id == FLOOR) {
            float wet = smoothstep(0.42, 0.66, noise(p.xz * 0.55) * 0.7 + noise(p.xz * 1.7 + 9.0) * 0.3);
            vec2 w = ripple(p.xz) * wet;
            vec3 n = normalize(vec3(noise(p.xz * 5.0) - 0.5 + 2.2 * w.x, mix(26.0, 90.0, wet), noise(p.xz * 5.0 + 40.0) - 0.5 + 2.2 * w.y));
            c = c * (1.0 - 0.45 * wet) + mirror(p + vec3(0, 2e-3, 0), reflect(rd, n), mix(0.12, 0.012, wet)) * (mix(0.05, 0.16, wet) + 0.75 * f);
        } else if (h.id == PILLAR) { float g = gauge(h); if (g >= 0.0) c = g > 0.5 ? vec3(1.4) : c * 0.12; }
        else if (h.id == DOTS || h.id == CHALK) c += mirror(p + h.n * 2e-3, reflect(rd, h.n), 0.06) * (0.04 + 0.8 * f);
    }
    c += 0.35 * dust(rd, h.t);
    if (h.id == DOTS) c += 0.5 + 1.6 * pow(max(-dot(rd, h.n), 0.0), 1.5);      // the clock glows
    return sqrt(1.0 - exp(-c * 1.15));
}

void main() {
    setup();
    clear_ = true;
    vec2 uv = qt_TexCoord0, j = 0.27 / size;
    int a, b;
    // two samples a pixel, for clean edges; inside a screen one exact one, for sharp text
    vec3 c = look(uv + j, a), c2 = look(uv - j, b);
    if (a >= SCREEN && a == b) c = look(uv, a);
    else {
        c = 0.5 * (c + c2);
        c += (fract(sin(dot(uv * size + mod(frame, 64.0), vec2(12.99, 78.23))) * 43758.5) - 0.5) / 160.0;   // hides banding
    }
    o = vec4(c, 1.0) * qt_Opacity;
}

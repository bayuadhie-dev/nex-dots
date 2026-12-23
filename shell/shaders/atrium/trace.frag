// The light: from every pixel's surface one random path per frame, three bounces long, with a
// shadow ray to a random point of a random light at each. Averaged with the last frames where
// the same spot was seen. rgb = light arriving (without the surface's own colour),
// w = distance + 64 * surface id
uint seed;
float rnd() { seed = seed * 747796405u + 2891336453u; uint x = ((seed >> ((seed >> 28u) + 4u)) ^ seed) * 277803737u; return float((x >> 22u) ^ x) / 4294967296.0; }

vec3 lights(vec3 p, vec3 n) {
    float total = count + 2.0;
    int i = int(min(rnd() * total, total - 1.0));
    vec2 q = vec2(rnd(), rnd());
    vec3 at, ln, e; float area;
    if (i == int(count)) { at = LAMP + vec3((q.x * 2.0 - 1.0) * LSIZE.x, -0.005, (q.y * 2.0 - 1.0) * LSIZE.y); ln = vec3(0, -1, 0); area = 4.0 * LSIZE.x * LSIZE.y; e = vec3(LAMPE); }
    else if (i > int(count)) {
        int k = int(min(rnd() * 32.0, 31.0));
        float a = 6.2831853 * rnd(), c = float(k) * STEP, len = tube(k);
        ln = vec3(cos(a), 0, sin(a));
        at = HANG + vec3(cos(c), 0, sin(c)) * RING + ln * TUBER - vec3(0, q.x * len, 0);
        area = 6.2831853 * TUBER * len * 32.0; e = vec3(tubeE()) * vec3(1.0, 0.95, 0.88);
    }
    else {
        vec4 c = W[i][0]; vec2 s = W[i][1].xy;
        ln = vec3(sin(c.w), 0, cos(c.w));
        at = c.xyz + vec3(ln.z, 0, -ln.x) * (q.x * 2.0 - 1.0) * s.x + vec3(0, 1, 0) * (q.y * 2.0 - 1.0) * s.y + ln * 0.004;
        area = 4.0 * s.x * s.y;
        e = (screen(i, vec2(q.x, 1.0 - q.y), 5.0) + GLOW) * power;
    }
    vec3 d = at - p; float l2 = dot(d, d), l = sqrt(l2); d /= l;
    float a = dot(d, n), b = -dot(d, ln);
    if (a <= 0.0 || b <= 0.0) return vec3(0);
    if (shoot(p + n * 2e-3, d).t < l - 0.012) return vec3(0);
    return e * a * b / max(l2, 0.05) * area * total / 3.14159265;
}

void main() {
    setup();
    vec2 px = floor(qt_TexCoord0 * res), uv = (px + 0.5) / res;
    seed = uint(px.x) * 1973u + uint(px.y) * 9277u * 26699u + uint(frame) * 104729u;
    rnd(); rnd();
    vec3 rd = primary(uv);
    Hit h = shoot(eye, rd);
    vec3 p = eye + rd * h.t, sum = vec3(0);
    float w = h.t + 64.0 * float(h.id);
    if (h.id < LAMPI && h.id != CHROME) {
        vec3 n = h.n, at = p; float carry = 1.0;
        for (int b = 0; b < 3; b++) {
            sum += carry * lights(at, n);
            float a = 6.2831853 * rnd(), z = rnd() * 2.0 - 1.0, r = sqrt(max(0.0, 1.0 - z * z));
            vec3 d = normalize(n * 1.0001 + vec3(r * cos(a), z, r * sin(a)));
            Hit g = shoot(at + n * 2e-3, d);
            at = at + n * 2e-3 + d * g.t;
            if (g.id == CHROME) { d = reflect(d, g.n); at += g.n * 2e-3; g = shoot(at, d); at += d * g.t; }
            if (g.id >= LAMPI) {
                // a light met by chance is already counted by the shadow rays
                break;
            }
            if (g.id == PILLAR && gauge(g) > 0.5) sum += carry * 0.8;      // small, so found by chance only
            carry *= albedo(g.id); n = g.n;
        }
        sum = min(sum, vec3(7.0));
        // where was this spot on the last frame?
        vec3 v = p - eye0; float z = dot(v, ez0);
        vec2 q = vec2(dot(v, ex0) * size.y / size.x, -dot(v, ey0)) / (z * fov) * 0.5 + 0.5;
        float keep = 0.0; vec3 old = vec3(0);
        if (fresh < 0.5 && z > 0.0 && all(greaterThan(q, vec2(0))) && all(lessThan(q, vec2(1)))) {
            vec4 t = texelFetch(light, ivec2(q * res), 0);
            float id = floor(t.w / 64.0), dist = t.w - id * 64.0;
            if (int(id) == h.id && abs(dist - length(v)) < 0.03 * dist + 0.03) { keep = 0.94; old = t.rgb; }
        }
        sum = mix(sum, old, keep);
    }
    o = vec4(sum, w);
}

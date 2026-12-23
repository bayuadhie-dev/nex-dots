#version 440
// The black hole of SingularityView.qml. For every pixel near it, a light ray is followed
// backwards through the Schwarzschild metric (unit: the horizon radius rs = 1; along a ray
// a = -1.5 h^2 x / r^5). It ends in the horizon (black), passes the dotted disk, or comes
// out bent and hits the desktop, which lies ZB behind the hole. Further away the weak-field
// formula (deflection 2 / b) is used, which it blends into.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;
    vec2 hole;
    float rs;
    float time;
    float heat;
};
layout(binding = 1) uniform sampler2D source;

const float ZB = 6.0, IN = 2.6, OUT = 7.0, NEAR = 9.0;
const float TAU = 6.2831853;

float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453); }

vec3 desk(vec2 p) {
    vec2 uv = p / size;
    vec2 e = smoothstep(vec2(-0.004), vec2(0.0), uv) * (1.0 - smoothstep(vec2(1.0), vec2(1.004), uv));
    return texture(source, clamp(uv, 0.0, 1.0)).rgb * e.x * e.y;
}

// light of the disk where a ray crosses it: rings of dots, each at its own orbital speed,
// brighter on the side that comes towards us
float disk(vec3 q, vec3 v, vec3 n, vec3 a, vec3 b) {
    float r = length(q);
    if (r < IN || r > OUT) return 0.0;
    float ring = floor(r * 4.0), mid = (ring + 0.5) / 4.0;
    float count = floor(TAU * mid * 4.0);
    float turn = fract((atan(dot(q, b), dot(q, a)) + time * 5.0 * pow(mid, -1.5)) / TAU) * count;
    float h = hash(vec2(ring, floor(turn)));
    vec2 c = vec2(fract(r * 4.0), fract(turn)) - 0.5;
    float dots = (1.0 - smoothstep(0.26, 0.42, length(c))) * (0.25 + 1.1 * h * h);
    float speed = 0.62 * sqrt(IN / r);
    float dop = pow((1.0 - speed * 0.2) / (1.0 + speed * dot(normalize(cross(n, q)), v)), 3.0);
    float edge = smoothstep(IN, IN + 0.25, r) * (1.0 - smoothstep(OUT - 2.2, OUT, r));
    return (dots + 0.035) * edge * pow(IN / r, 1.1) * dop * (1.0 + heat * 0.6);
}

void main() {
    vec2 p = qt_TexCoord0 * size, d = p - hole;
    if (rs < 0.5) { fragColor = vec4(desk(p), 1.0) * qt_Opacity; return; }
    vec2 b = d / rs;
    float bl = max(length(b), 1e-3);
    vec2 far = b - b / bl * (2.0 * ZB / bl) * (1.0 - smoothstep(NEAR, 24.0, bl));
    if (bl >= NEAR) { fragColor = vec4(desk(hole + far * rs), 1.0) * qt_Opacity; return; }

    vec3 n = normalize(vec3(0.20, 0.95, -0.24));
    vec3 a = normalize(cross(n, vec3(0.0, 0.0, 1.0))), t = cross(n, a);
    vec3 x = vec3(b, -NEAR), v = vec3(0.0, 0.0, 1.0);
    float h2 = dot(b, b), light = 0.0, through = 1.0, r = length(x);
    bool lost = false;
    for (int i = 0; i < 80; i++) {
        float dt = clamp((r - 0.9) * 0.17, 0.035, 0.9);
        vec3 was = x;
        v += -1.5 * h2 * x / (r * r * r * r * r) * dt;
        x += v * dt;
        r = length(x);
        float s0 = dot(was, n), s1 = dot(x, n);
        if (s0 * s1 < 0.0) {
            float e = disk(mix(was, x, s0 / (s0 - s1)), normalize(v), n, a, t);
            light += through * e;
            through *= 1.0 - clamp(e * 0.7, 0.0, 0.85);
        }
        if (r < 1.0) { lost = true; break; }
        if (x.z > ZB || r > 14.0) break;
    }
    vec3 col = vec3(0.0);
    if (!lost && v.z > 0.05) {
        vec2 hit = x.xy + v.xy * (ZB - x.z) / v.z;
        col = desk(hole + mix(hit, far, smoothstep(NEAR - 2.0, NEAR, bl)) * rs);
    }
    light = 1.0 - exp(-light * 1.05);        // bright parts keep their dots
    // the disk only lights up once the hole has some size
    col = col * through + vec3(light) * smoothstep(4.0, 24.0, rs);
    fragColor = vec4(min(col, 1.0), 1.0) * qt_Opacity;
}

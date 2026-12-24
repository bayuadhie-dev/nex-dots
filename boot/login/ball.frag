#version 440
// The ball of the boot splash (../splash/make.py), alive: keys send a ring over it, and at the end you fly through it
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;
    vec2 middle;
    float radius;
    float turn;
    float ring;      // 0..1: a ring on its way from the front to the rim; 1: none
    float lit;       // 0..1: how much of the ball has light, from the bottom up
    float through;   // 0..1: the way through
};
const float PI = 3.14159265, ROWS = 28.0, FOLD = 12.0, TILT = 0.35;
void main() {
    float R = radius * exp(through * through * 3.4), px = 1.0 / R;
    vec2 p = (qt_TexCoord0 * size - middle) / R;
    float d = dot(p, p);
    if (d >= 1.0) { fragColor = vec4(0.0); return; }
    vec3 v = vec3(p.x, -p.y, sqrt(1.0 - d));
    float ct = cos(TILT), st = sin(TILT);
    vec3 q = vec3(v.x, v.y * ct - v.z * st, v.y * st + v.z * ct);
    float mid = ((clamp(floor((asin(clamp(q.y, -1.0, 1.0)) / PI + 0.5) * ROWS), 0.0, ROWS - 1.0) + 0.5) / ROWS - 0.5) * PI;
    float cols = max(FOLD, floor(cos(mid) * ROWS * 2.0 / FOLD + 0.5) * FOLD);
    float a = (floor((atan(q.x, q.z) - turn) / (2.0 * PI) * cols) + 0.5) / cols * 2.0 * PI + turn;
    vec3 c = vec3(cos(mid) * sin(a), sin(mid), cos(mid) * cos(a));
    c = vec3(c.x, c.y * ct + c.z * st, c.z * ct - c.y * st);
    float light = 0.16 + 0.95 * max(0.0, dot(c, normalize(vec3(-0.5, 0.55, 0.62))));
    float wave = acos(clamp(c.z, -1.0, 1.0)) / (PI * 0.5) - ring * 1.3;
    light += (1.0 - ring) * 0.9 * exp(-wave * wave * 60.0);
    float bright = mix(0.2, 1.0, smoothstep(-0.03, 0.03, lit * 2.1 - 1.05 - c.y));
    float r = min(0.056, cos(mid) * PI / cols * 0.9) * min(1.25, light) * (1.0 - smoothstep(0.55, 1.0, through));
    float on = smoothstep(px * 0.75, -px * 0.75, length(v - c) - r) * step(0.0005, r);
    fragColor = vec4(vec3(0.937), 1.0) * on * bright * qt_Opacity;
}

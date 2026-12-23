#version 440
// Nexus: the ball of dots in the middle. Bright patches drift over it, faster with a busy processor.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    float load;      // 0-1
    float ring;      // 1: only the rim, as a halo around something else
    float px;        // one pixel in units of the radius
    vec2 lamp;       // the pointer, -1..1
};
float wave(vec3 n) { return sin(n.x * 3.1 + time * 0.4) + sin(n.y * 4.3 - time * 0.31) + sin(n.z * 3.7 + n.x * 2.0 + time * 0.23); }
void main() {
    vec2 p = (qt_TexCoord0 * 2.0 - 1.0) * 1.1;
    float d = dot(p, p);
    if (d >= 1.0) { fragColor = vec4(0.0); return; }
    vec3 n = vec3(p.x, -p.y, sqrt(1.0 - d));
    float light = 0.35 + 0.65 * max(0.0, dot(n, normalize(vec3(lamp.x, -lamp.y, 0.75))));
    float ct = cos(0.35), st = sin(0.35);
    vec3 q = vec3(n.x, n.y * ct - n.z * st, n.y * st + n.z * ct);
    float a = time * 0.16, ca = cos(a), sa = sin(a);
    q = vec3(q.x * ca + q.z * sa, q.y, -q.x * sa + q.z * ca);
    // rows of dots, as many in a row as fit
    float rows = 26.0, lat = asin(clamp(q.y, -1.0, 1.0)) / 3.14159265 + 0.5;
    float row = clamp(floor(lat * rows), 0.0, rows - 1.0);
    float mid = ((row + 0.5) / rows - 0.5) * 3.14159265;
    float cols = max(3.0, floor(cos(mid) * rows * 2.0));
    float lon = atan(q.z, q.x) / 6.2831853 + 0.5;
    float col = floor(lon * cols), th = ((col + 0.5) / cols - 0.5) * 6.2831853;
    vec3 c = vec3(cos(mid) * cos(th), sin(mid), cos(mid) * sin(th));
    float w = smoothstep(-0.6, 2.0, wave(c) + load * 1.4);
    float r = mix(0.014, 0.047, w);
    float dot_ = 1.0 - smoothstep(r - px, r + px, length(q - c) * mix(1.0, 0.75, 1.0 - n.z));
    float v = dot_ * (0.25 + 0.75 * w) * light * smoothstep(0.0, 0.25, n.z);
    v *= mix(1.0, smoothstep(0.75, 0.25, n.z) * 0.7, ring);
    fragColor = vec4(vec3(v), v) * qt_Opacity;
}

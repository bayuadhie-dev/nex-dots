#version 440
// A window near the hole. `fall` 0..1: its nearest edge goes first and the far one follows,
// so it is drawn out into a thread that winds in. With fall 0 only the tide shows.
layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec2 qt_TexCoord0;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;
    vec2 hole;
    float rs;
    float fall;
    float rmin;
    float rmax;
};
void main() {
    vec2 d = qt_Vertex.xy - hole;
    float r = max(length(d), 0.001), an = atan(d.y, d.x);
    float k = clamp((r - rmin) / max(rmax - rmin, 1.0), 0.0, 1.0);
    float f = clamp(fall * 1.8 - k * 0.8, 0.0, 1.0);
    float e = f * f * (3.0 - 2.0 * f);
    float tide = min(rs * rs * 3.2 / r, r * 0.4) * smoothstep(620.0, 160.0, r);
    r = (r - tide) * (1.0 - e);
    an += 3.4 * e * e + 0.5 * f;
    qt_TexCoord0 = qt_MultiTexCoord0;
    gl_Position = qt_Matrix * vec4(hole + r * vec2(cos(an), sin(an)), 0.0, 1.0);
}

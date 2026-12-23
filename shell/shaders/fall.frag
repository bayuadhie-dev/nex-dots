#version 440
// the window's picture with rounded corners and a hairline edge
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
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
layout(binding = 1) uniform sampler2D source;
void main() {
    vec2 q = abs(qt_TexCoord0 * size - size * 0.5) - size * 0.5 + 18.0;
    float s = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 18.0;
    vec3 c = texture(source, qt_TexCoord0).rgb;
    c = mix(c, vec3(0.75), smoothstep(-2.5, -1.0, s) * (0.25 + 0.6 * min(fall * 3.0, 1.0)));
    fragColor = vec4(c, 1.0) * (1.0 - smoothstep(-1.0, 0.0, s)) * qt_Opacity;
}

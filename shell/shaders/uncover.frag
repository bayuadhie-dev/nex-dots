#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf { mat4 qt_Matrix; float qt_Opacity; float shown; int kind; float aspect; };
layout(binding = 1) uniform sampler2D source;

// How much of the new wallpaper is there: 0 fade, 1 wipe from the left, 2 circle, 3 blinds
void main() {
    vec2 p = qt_TexCoord0;
    float soft = 0.12, a = shown;
    if (kind == 1) a = smoothstep(0.0, soft, shown * (1.0 + soft) - p.x);
    if (kind == 2) { vec2 d = (p - 0.5) * vec2(aspect, 1.0); a = smoothstep(0.0, soft, shown * (length(vec2(aspect, 1.0)) * 0.5 + soft) - length(d)); }
    if (kind == 3) a = smoothstep(0.0, soft, shown * (1.6 + soft) - fract(p.x * 12.0) - p.x * 0.6);
    fragColor = texture(source, p) * a * qt_Opacity;
}

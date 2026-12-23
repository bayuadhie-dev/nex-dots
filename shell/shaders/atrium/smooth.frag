#version 440
// Takes the grain off: a wide 5 x 5 blur (its points `stride` pixels apart, doubled every
// pass) that does not cross from one surface to another
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 o;
layout(std140, binding = 0) uniform buf { mat4 qt_Matrix; float qt_Opacity; vec2 res; float stride; float frame; };
layout(binding = 1) uniform sampler2D light;
void main() {
    ivec2 p = ivec2(qt_TexCoord0 * res), top = ivec2(res) - 1;
    vec4 c = texelFetch(light, p, 0);
    float id = floor(c.w / 64.0), d = c.w - id * 64.0, sum = 0.0;
    float k[3] = float[3](0.375, 0.25, 0.0625);
    vec3 all_ = vec3(0);
    for (int y = -2; y <= 2; y++) for (int x = -2; x <= 2; x++) {
        vec4 s = texelFetch(light, clamp(p + ivec2(x, y) * int(stride), ivec2(0), top), 0);
        float i = floor(s.w / 64.0);
        if (i != id) continue;
        float w = k[abs(x)] * k[abs(y)] * exp(-abs(s.w - i * 64.0 - d) / (0.035 * d * stride + 0.02));
        all_ += s.rgb * w; sum += w;
    }
    o = vec4(all_ / max(sum, 1e-4), c.w);
}

#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 o;
// What is seen: the desktop through the memory map, with light on the moving surface
layout(std140, binding = 0) uniform buf { mat4 qt_Matrix; float qt_Opacity; vec2 size; vec2 cell; float gloss; };
layout(binding = 1) uniform sampler2D state;
layout(binding = 2) uniform sampler2D shift;
layout(binding = 3) uniform sampler2D scene;
float hgt(vec2 u) { vec4 s = texture(state, u); return s.z * 0.010 + length(s.xy) * 0.0016; }
void main() {
    vec2 u = qt_TexCoord0, x = vec2(cell.x, 0) * 1.5, y = vec2(0, cell.y) * 1.5;
    vec2 g = vec2(hgt(u + x) - hgt(u - x), hgt(u + y) - hgt(u - y)) * gloss;
    vec2 at = u + texture(shift, u).xy - g * 5.0 / size;
    at = 1.0 - abs(1.0 - mod(at, 2.0));            // the desktop mirrored past its edges
    vec3 c = texture(scene, at).rgb;
    vec3 n = normalize(vec3(-g * 1.6, 1.0));
    float spec = pow(max(dot(n, normalize(vec3(-0.45, -0.6, 0.75))), 0.0), 42.0);
    float rest = pow(0.75 / length(vec3(-0.45, -0.6, 0.75)), 42.0);
    c = c * (1.0 + clamp(dot(g, vec2(0.10, 0.16)), -0.35, 0.35)) + max(0.0, spec - rest) * 0.55 * gloss;
    o = vec4(min(c, 1.0), 1.0) * qt_Opacity;
}

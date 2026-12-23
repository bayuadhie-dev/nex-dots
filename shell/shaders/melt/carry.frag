#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 o;
// Step 5: every point remembers which spot of the desktop it shows (an offset). The flow
// carries that memory, not the picture, so the windows stay live and can be put together again.
layout(std140, binding = 0) uniform buf { mat4 qt_Matrix; float qt_Opacity; vec2 size; float dt; float keep; float heal; };
layout(binding = 1) uniform sampler2D state;
layout(binding = 2) uniform sampler2D shift;
void main() {
    vec2 u = qt_TexCoord0;
    vec2 v = texture(state, u).xy;
    v = texture(state, u - 0.5 * v * dt / size).xy;
    vec2 back = -v * dt / size;
    o = vec4((texture(shift, u + back).xy + back) * exp(-heal * dt) * keep, 0.0, 1.0);
}

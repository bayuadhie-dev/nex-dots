#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 o;
// Step 2: where the flow piles up. (pressure guess from the last frame, divergence)
layout(std140, binding = 0) uniform buf { mat4 qt_Matrix; float qt_Opacity; vec2 cell; float tick; };
layout(binding = 1) uniform sampler2D flow;
void main() {
    vec2 u = qt_TexCoord0;
    float d = texture(flow, u + vec2(cell.x, 0)).x - texture(flow, u - vec2(cell.x, 0)).x
            + texture(flow, u + vec2(0, cell.y)).y - texture(flow, u - vec2(0, cell.y)).y;
    o = vec4(texture(flow, u).z * 0.92, d * 0.5, 0.0, 1.0);
}

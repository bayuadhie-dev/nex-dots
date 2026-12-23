#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 o;
// Step 4: take the pressure slope off, so the liquid cannot be squeezed; note the curl
layout(std140, binding = 0) uniform buf { mat4 qt_Matrix; float qt_Opacity; vec2 cell; float tick; };
layout(binding = 1) uniform sampler2D flow;
layout(binding = 2) uniform sampler2D press;
void main() {
    vec2 u = qt_TexCoord0, x = vec2(cell.x, 0), y = vec2(0, cell.y);
    vec2 g = vec2(texture(press, u + x).x - texture(press, u - x).x, texture(press, u + y).x - texture(press, u - y).x) * 0.5;
    float curl = (texture(flow, u + x).y - texture(flow, u - x).y - texture(flow, u + y).x + texture(flow, u - y).x) * 0.5;
    o = vec4(texture(flow, u).xy - g, texture(press, u).x, curl);
}

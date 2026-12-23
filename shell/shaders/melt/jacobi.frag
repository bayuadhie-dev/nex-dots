#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 o;
// Step 3, repeated: one Jacobi iteration of the pressure equation
layout(std140, binding = 0) uniform buf { mat4 qt_Matrix; float qt_Opacity; vec2 cell; float tick; };
layout(binding = 1) uniform sampler2D guess;
void main() {
    vec2 u = qt_TexCoord0;
    float s = texture(guess, u + vec2(cell.x, 0)).x + texture(guess, u - vec2(cell.x, 0)).x
            + texture(guess, u + vec2(0, cell.y)).x + texture(guess, u - vec2(0, cell.y)).x;
    float d = texture(guess, u).y;
    o = vec4((s - d) * 0.25, d, 0.0, 1.0);
}

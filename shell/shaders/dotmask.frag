#version 440
// Dot-matrix rendering of whatever is drawn under it (an icon glyph): the item is cut into
// cells of `cell` px; each cell becomes one round dot, sized by how much of the cell the
// source covers. Used as LIcon's layer.effect for big icons.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;
    float cell;
    vec4 ink;          // the icon's colour (the texture only says where; its rgb has AA fringes)
};
layout(binding = 1) uniform sampler2D source;
void main() {
    vec2 p = qt_TexCoord0 * size;
    vec2 c = (floor(p / cell) + 0.5) * cell;
    // coverage of the cell: average of 5 samples
    vec2 h = vec2(cell * 0.25) / size;
    vec2 uc = c / size;
    float cov = (texture(source, uc).a * 2.0 + texture(source, uc + vec2(h.x, h.y)).a + texture(source, uc - vec2(h.x, h.y)).a
               + texture(source, uc + vec2(h.x, -h.y)).a + texture(source, uc + vec2(-h.x, h.y)).a) / 6.0;
    float r = cell * 0.46 * smoothstep(0.08, 0.6, cov);
    float a = 1.0 - smoothstep(r - 0.6, r + 0.6, distance(p, c));
    a *= step(0.08, cov);
    fragColor = ink * a * qt_Opacity;
}

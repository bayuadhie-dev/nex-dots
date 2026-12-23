#version 440
// Rain for the notch: three depths of thin streaks at a steady speed. No heads and no speeding up,
// that looked like shooting stars. Each streak is what a falling drop smears over one glance.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;       // seconds, wrapped
    float slant;      // sideways per pixel down
    float amount;     // 0-1, how many
    float soft;       // 1: drizzle, short and slow
    vec2 size;        // pixels
    vec4 ink;
};
float hash(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}
float layer(vec2 p, float id, float gap, float len, float speed, float wide, float period) {
    float col = floor(p.x / gap), r = hash(vec2(col, id));
    float y = p.y - time * speed * (0.9 + 0.2 * r) + r * 977.0;
    float nr = floor(y / period), f = y - nr * period;
    vec2 k = vec2(col + 17.0 * id, mod(nr, 4096.0));
    if (hash(k) > amount) return 0.0;
    float l = len * (0.7 + 0.6 * hash(k + 7.1));
    float x = (0.2 + 0.6 * hash(k + 3.7)) * gap, d = abs(p.x - col * gap - x);
    float across = 1.0 - smoothstep(wide * 0.5 - 0.35, wide * 0.5 + 0.65, d);
    float along = smoothstep(0.0, l * 0.5, f) * (1.0 - smoothstep(l * 0.8, l, f));
    return across * along * (0.7 + 0.3 * r);
}
void main() {
    vec2 p = qt_TexCoord0 * size;
    p.x -= p.y * slant;
    p.x += 500.0;
    float v = mix(1.0, 0.6, soft), s = mix(1.0, 0.65, soft);
    float a = layer(p, 1.0, 5.0, 11.0 * s, 190.0 * v, 0.9, 38.0) * 0.42
            + layer(p, 2.0, 9.0, 18.0 * s, 290.0 * v, 1.5, 52.0) * 0.80
            + layer(p, 3.0, 17.0, 27.0 * s, 400.0 * v, 2.1, 80.0);
    a = min(a, 1.0) * ink.a * qt_Opacity;
    fragColor = vec4(ink.rgb * a, a);
}

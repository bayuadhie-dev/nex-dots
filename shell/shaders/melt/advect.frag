#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 o;
// Fluid, step 1: the flow carries itself along, then forces act on it. Velocities are screen
// pixels per second. state = (vx, vy, pressure, curl) of the last frame.
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix; float qt_Opacity;
    vec2 size; vec2 cell; float dt; float keep; float drag;
    vec2 mouse; vec2 push; float reach; float burst; float melt; float swirl;
};
layout(binding = 1) uniform sampler2D state;
layout(binding = 2) uniform sampler2D shift;
layout(binding = 3) uniform sampler2D scene;
void main() {
    vec2 uv = qt_TexCoord0, p = uv * size;
    vec4 s = texture(state, uv);
    vec4 a = texture(state, uv - s.xy * dt / size);
    vec2 v = a.xy;
    // vorticity confinement: gives back the small whirls the grid smears out
    float l = texture(state, uv - vec2(cell.x, 0)).w, r = texture(state, uv + vec2(cell.x, 0)).w;
    float t = texture(state, uv - vec2(0, cell.y)).w, b = texture(state, uv + vec2(0, cell.y)).w;
    vec2 g = vec2(abs(r) - abs(l), abs(b) - abs(t)) * 0.5;
    v += swirl * dt * s.w * vec2(g.y, -g.x) / (length(g) + 1e-3);
    // the mouse drags the liquid along
    vec2 d = p - mouse;
    float w = exp(-dot(d, d) / (reach * reach));
    v += (push - v) * w * clamp(length(push) / 400.0, 0.0, 1.0) * min(1.0, dt * 22.0);
    v += d * burst * exp(-dot(d, d) / (reach * reach * 5.0));
    // melting: what is bright is heavy and sinks, what is dark rises
    if (melt > 0.0) {
        vec3 c = texture(scene, uv + texture(shift, uv).xy).rgb;
        v.y += melt * dt * (dot(c, vec3(0.3, 0.59, 0.11)) - 0.10) * 2600.0;
        v.x += melt * dt * 60.0 * sin(p.x * 0.021 + p.y * 0.013);
    }
    v *= exp(-drag * dt);
    vec2 e = smoothstep(vec2(0), cell * 3.0, uv) * smoothstep(vec2(0), cell * 3.0, 1.0 - uv);
    v *= vec2(e.x, e.y);
    o = vec4(clamp(v, -6000.0, 6000.0), s.z, 1.0) * keep;
}

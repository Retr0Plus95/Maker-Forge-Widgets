#version 440
// The pictures for music without a video, after the old media players: waves, bars, scope and a swirl.
// Build: backend/mfw_install.py ships viz.frag.qsb; after a change run
//   /usr/lib/qt6/bin/qsb --glsl "300 es,150" --hlsl 50 --msl 12 -o viz.frag.qsb viz.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float t;        // seconds
    float level;    // how loud, 0 to 1
    float beat;     // jumps up on a hit, sinks again
    float mode;     // 0 waves, 1 bars, 2 scope, 3 swirl
    float ratio;    // width / height
    float hue;      // the song's own colour
    mat4 barsA; mat4 barsB; mat4 capsA; mat4 capsB;      // 32 bars, and the caps that fall slowly
};

vec3 paint(float h) { return clamp(abs(mod(h * 6.0 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0, 0.0, 1.0); }
float at(mat4 a, mat4 b, int i) { return i < 16 ? a[i % 4][i / 4] : b[(i - 16) % 4][(i - 16) / 4]; }

vec3 waves(vec2 p) {                        // wave packets that run through each other
    vec3 c = mix(vec3(0.02, 0.01, 0.06), paint(hue + 0.55) * 0.16, 1.0 - p.y);
    float x = (p.x - 0.5) * ratio, sum = 0.0;
    for (int i = 0; i < 4; i++) {
        float n = float(i), mid = sin(t * (0.31 + 0.13 * n) + n * 1.9) * ratio * 0.36;
        float env = exp(-pow((x - mid) * (1.5 - 0.15 * n), 2.0));
        float y = env * sin(x * (13.0 + 6.0 * n) - t * (3.2 + 1.1 * n)) * (0.05 + 0.27 * level) * (1.0 - 0.14 * n);
        sum += y;
        float d = abs(p.y - 0.5 - y);
        c += paint(hue + 0.13 * n) * (0.0042 / (d + 0.004)) * (0.35 + 0.9 * env);
    }
    float d = abs(p.y - 0.5 - sum * 0.62);      // all of them together
    return c + vec3(1.0) * 0.0045 / (d + 0.0035) * (0.45 + 0.8 * beat);
}

vec3 bars(vec2 p) {
    float k = p.x * 34.0 - 1.0;
    int i = int(floor(k));
    if (i < 0 || i > 31) return vec3(0.0);
    float f = fract(k), up = (0.94 - p.y) / 0.88, high = at(barsA, barsB, i), cap = at(capsA, capsB, i);
    float inside = step(0.10, f) * step(f, 0.90);
    float rows = 0.72 + 0.28 * step(0.22, fract(up * 26.0));
    vec3 c = mix(mix(vec3(0.05, 0.75, 0.10), vec3(0.95, 0.90, 0.10), smoothstep(0.35, 0.72, up)), vec3(1.0, 0.15, 0.08), smoothstep(0.74, 0.95, up));
    vec3 o = c * rows * step(0.0, up) * step(up, high) * inside;
    o += vec3(0.80, 0.86, 0.95) * inside * step(abs(up - cap - 0.018), 0.009);
    return o + vec3(0.0, 0.05, 0.02) * inside * step(0.0, up) * (1.0 - step(up, high));
}

vec3 scope(vec2 p) {
    float x = p.x * ratio;
    vec2 g = abs(fract(vec2(x, p.y) * 6.0) - 0.5);
    vec3 c = vec3(0.0, 0.10, 0.04) * (smoothstep(0.47, 0.5, max(g.x, g.y)));
    float y = sin(x * 21.0 + t * 9.0) * 0.5 + sin(x * 47.0 - t * 15.0) * 0.28 + sin(x * 96.0 + t * 26.0) * 0.22 * (0.4 + beat);
    y *= (0.015 + 0.40 * level) * smoothstep(0.0, 0.12, p.x) * smoothstep(1.0, 0.88, p.x);
    float d = abs(p.y - 0.5 - y);
    return c + vec3(0.25, 1.0, 0.45) * 0.007 / (d + 0.004) + vec3(1.0) * smoothstep(0.006, 0.0, d) * 0.7;
}

vec3 swirl(vec2 p) {                        // the trippy one
    vec2 q = (p - 0.5) * vec2(ratio, 1.0);
    float r = length(q), a = atan(q.y, q.x);
    a += 0.9 * sin(t * 0.23) / (r + 0.35) + t * 0.12;
    float petals = 5.0 + floor(3.0 * hue);
    float v = sin(r * (17.0 - 6.0 * level) - t * 2.6 + 2.2 * sin(a * petals)) + sin(a * petals + t * 0.8 + 5.0 * r) + 0.8 * sin(9.0 * r * cos(a * 2.0 + t * 0.4) + t);
    vec3 c = paint(hue + v * 0.11 + t * 0.03) * (0.28 + 0.34 * smoothstep(-1.2, 2.2, v) + 0.45 * level);
    c += vec3(1.0, 0.95, 0.85) * (0.012 + 0.05 * beat) / (r * r + 0.035);
    return c * smoothstep(1.25, 0.15, r);
}

void main() {
    vec2 p = qt_TexCoord0;
    int m = int(mode + 0.5);
    vec3 c = m == 1 ? bars(p) : m == 2 ? scope(p) : m == 3 ? swirl(p) : waves(p);
    fragColor = vec4(min(c, vec3(1.0)), 1.0) * qt_Opacity;
}

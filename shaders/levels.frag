#version 460 core
// Stereo level bars with peak marks, and the spectrum between them.
#include "common.glsl"

void main() {
  vec2 uv = screenUv();
  float n = floor(mix(28.0, 70.0, uDetail));
  float x = (uv.x - 0.05) / 0.9;
  float cell = (floor(x * n) + 0.5) / n, f = fract(x * n);
  float inX = step(0.0, x) * step(x, 1.0);
  float gap = smoothstep(0.08, 0.16, f) * smoothstep(0.92, 0.84, f) * inX;
  vec3 colour = uDark.rgb * 0.6;
  for (int i = 0; i < 2; i++) {
    float centre = i == 0 ? 0.74 : 0.26;
    float level = i == 0 ? uMeter.x : uMeter.y, peak = i == 0 ? uMeter.z : uMeter.w;
    float inY = smoothstep(0.13, 0.125, abs(uv.y - centre));
    vec3 hue = pal(cell * cell);
    float lit = step(cell, level), top = step(abs(cell - peak), 0.5 / n);
    colour += hue * gap * inY * (0.06 + 0.9 * lit + 0.9 * top);
    colour += hue * inX * lit * 0.10 * uGlow * exp(-max(abs(uv.y - centre) - 0.12, 0.0) * 30.0);
  }
  float s = band(x) * 0.09;
  colour += pal(x) * inX * smoothstep(s, s - 0.004, abs(uv.y - 0.5)) * 0.55;
  show(colour);
}

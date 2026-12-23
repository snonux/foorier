#version 460 core
// Spectrum bars with falling peaks, over their own reflection.
#include "common.glsl"

void main() {
  vec2 uv = screenUv();
  float n = floor(mix(20.0, 64.0, uDetail) * clamp(uSize.x / uSize.y, 0.55, 1.0));
  float base = 0.24;
  float x = uv.x * 1.08 - 0.04;
  float cell = floor(x * n), inside = fract(x * n);
  float on = step(0.0, x) * step(x, 1.0) * smoothstep(0.08, 0.14, inside) * smoothstep(0.92, 0.86, inside);
  float at = (cell + 0.5) / n;
  float height = band(at) * 0.66 + 0.004, top = peakAt(at) * 0.66 + 0.012;
  vec3 hue = pal(at);

  float y = uv.y - base;
  float mirrored = y < 0.0 ? 1.0 : 0.0;
  float h = mirrored > 0.5 ? -y * 1.8 : y;
  float body = on * step(h, height) * (0.45 + 0.75 * h / max(height, 0.05));
  float cap = on * smoothstep(0.006, 0.003, abs(h - top));
  float halo = exp(-max(h - height, 0.0) * 14.0) * 0.16 * uGlow * step(0.0, x) * step(x, 1.0) * band(at);
  float fade = mirrored > 0.5 ? 0.28 * exp(-h * 5.0) : 1.0;
  vec3 colour = uDark.rgb * (0.5 + 0.5 * uv.y);
  colour += (hue * body + mix(hue, vec3(1.0), 0.6) * cap + hue * halo) * fade;
  show(colour);
}

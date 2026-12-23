#version 460 core
// Bars growing both ways from the middle line, bass in the centre.
#include "common.glsl"

void main() {
  vec2 p = centred();
  float wide = uSize.x / min(uSize.x, uSize.y);
  float x = abs(p.x) / wide;
  float n = floor(mix(16.0, 48.0, uDetail));
  float at = (floor(x * n) + 0.5) / n, inside = fract(x * n);
  float gap = smoothstep(0.1, 0.2, inside) * smoothstep(0.9, 0.8, inside);
  float tall = uSize.y / min(uSize.x, uSize.y) * 0.8;
  float h = (band(at) * 0.95 + 0.012) * tall;
  float y = abs(p.y);
  vec3 hue = pal(mix(at, y / tall, uVariant));
  float body = gap * smoothstep(h, h - 0.01, y);
  float halo = exp(-max(y - h, 0.0) * 6.0) * band(at) * 0.22 * uGlow;
  float line = exp(-y * 90.0) * 0.5;
  show(uDark.rgb * 0.7 + hue * (body * (0.35 + 0.8 * y / h) + halo) + uHigh.rgb * line);
}

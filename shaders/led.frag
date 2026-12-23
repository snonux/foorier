#version 460 core
// A wall of LEDs: one column a band, lit from the bottom.
#include "common.glsl"

void main() {
  vec2 uv = screenUv() * 1.06 - 0.03;
  float columns = floor(mix(14.0, 44.0, uDetail));
  float rows = floor(columns * uSize.y / uSize.x + 0.5);
  vec2 grid = uv * vec2(columns, rows), cell = floor(grid), f = fract(grid) - 0.5;
  float at = (cell.x + 0.5) / columns, level = (cell.y + 0.5) / rows;
  float lit = step(level, band(at) * 0.98);
  float top = step(abs(level - peakAt(at) * 0.98), 0.5 / rows);
  float d = mix(length(f), max(abs(f.x), abs(f.y)) * 0.95, step(0.5, uVariant));
  float dot1 = smoothstep(0.40, 0.33, d);
  float inRange = step(0.0, uv.x) * step(uv.x, 1.0) * step(0.0, uv.y) * step(uv.y, 1.0);
  vec3 hue = pal(level);
  vec3 colour = uDark.rgb * 0.35;
  colour += inRange * dot1 * hue * (0.07 + 0.95 * lit + 0.6 * top * (1.0 - lit));
  colour += inRange * hue * lit * 0.12 * uGlow * exp(-d * 3.0);
  show(colour);
}

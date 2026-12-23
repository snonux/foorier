#version 460 core
// Rows of past spectra running away from you, each hiding those behind it.
#include "common.glsl"

void main() {
  vec2 uv = screenUv();
  float rows = floor(mix(18.0, 44.0, uDetail));
  vec3 colour = uDark.rgb * (0.25 + 0.5 * uv.y);
  float px = 1.0 / uSize.y;
  // From the front backwards; the first row that covers the pixel wins.
  for (int i = 0; i < 44; i++) {
    float k = float(i);
    if (k >= rows) break;
    float spacing = 150.0 / rows;
    float depth = (k + uClock.y / spacing) / rows;
    float scale = 1.0 / (1.0 + depth * 1.5);
    float x = (uv.x - 0.5) / (0.95 * scale) + 0.5;
    float ground = 0.08 + 0.72 * (1.0 - scale) / 0.6;
    float inRow = step(0.0, x) * step(x, 1.0);
    float h = past(x, k * spacing) * 0.36 * scale * smoothstep(0.0, 0.06, x) * smoothstep(1.0, 0.94, x);
    float d = uv.y - ground - h;
    float line = smoothstep(px * 2.4, 0.0, abs(d)) * inRow;
    vec3 hue = pal(mix(h * 3.0 / scale, x, step(0.5, uVariant)));
    float fade = 1.0 - depth * 0.75;
    if (d < 0.0 && inRow > 0.5) {
      colour = mix(uDark.rgb * 0.3, hue * 0.35, exp(d * 22.0)) * fade + hue * line * fade * 1.3;
      break;
    }
    colour += hue * (line * 1.3 + 0.0012 * uGlow / (abs(d) + 0.004) * inRow) * fade;
  }
  show(colour);
}

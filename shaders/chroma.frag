#version 460 core
// The twelve notes as a wheel; the letters are drawn over it.
#include "common.glsl"

void main() {
  vec2 p = centred();
  float r = length(p), a = fract(atan(p.x, p.y) / (2.0 * PI) + 1.0);
  float turn = a * 12.0 + 0.5, i = mod(floor(turn), 12.0), f = fract(turn) - 0.5;
  // In fifths, notes that sound well together sit side by side.
  float n = uVariant > 0.5 ? mod(i * 7.0, 12.0) : i;
  float v = note(n);
  float inner = 0.24, outer = inner + 0.10 + v * 0.36;
  float edge = (0.5 - abs(f)) / 12.0 * 2.0 * PI * r;
  float wedge = smoothstep(0.012, 0.020, edge) * smoothstep(inner, inner + 0.008, r) * smoothstep(outer, outer - 0.008, r);
  vec3 hue = pal(i / 11.0);
  float halo = exp(-max(r - outer, 0.0) * 8.0) * step(inner, r) * v * 0.25 * uGlow;
  float hub = smoothstep(inner - 0.02, inner - 0.03, r) * (0.2 + 0.3 * uSlow.x) * (1.0 - r / inner);
  float track = smoothstep(0.004, 0.0, abs(r - inner - 0.46)) * 0.2;
  show(uDark.rgb * (1.0 - 0.4 * r) + hue * (wedge * (0.15 + 0.95 * v) + halo + track) + uMid.rgb * hub);
}

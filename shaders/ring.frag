#version 460 core
// The spectrum around a pulsing disc.
#include "common.glsl"

void main() {
  vec2 p = centred();
  p *= rot(uTime * 0.12 * (uVariant * 2.0 - 1.0));
  float r = length(p), a = abs(atan(p.x, p.y)) / PI;
  float n = floor(mix(24.0, 72.0, uDetail));
  float at = (floor(a * n) + 0.5) / n, inside = fract(a * n);
  float inner = 0.34 + 0.05 * uSlow.x + 0.02 * uPulse;
  float h = band(at) * 0.52 + 0.01;
  float gap = smoothstep(0.12, 0.22, inside) * smoothstep(0.88, 0.78, inside);
  vec3 hue = pal(at);
  float out1 = r - inner;
  float body = gap * smoothstep(0.0, 0.006, out1) * smoothstep(h, h - 0.008, out1);
  float cap = gap * smoothstep(0.008, 0.004, abs(out1 - peakAt(at) * 0.52 - 0.02));
  float halo = exp(-max(out1 - h, 0.0) * 9.0) * step(0.0, out1) * 0.2 * uGlow * band(at);
  float in1 = max(-out1 - 0.02, 0.0);
  float disc = smoothstep(0.0, 0.01, in1) * exp(-in1 * 9.0) * (0.35 + 0.35 * uSlow.x);
  // A faint waveform inside the disc.
  float w = waveMono(clamp(p.x / inner * 0.5 + 0.5, 0.0, 1.0)) * inner * 0.45;
  float trace = smoothstep(0.016, 0.0, abs(p.y - w)) * step(r, inner * 0.86);
  show(uDark.rgb * (1.0 - 0.4 * r) + hue * (body * (0.5 + out1) + halo) + uHigh.rgb * (cap * 0.8 + trace * 0.7) + uMid.rgb * disc);
}

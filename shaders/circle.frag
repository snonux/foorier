#version 460 core
// The waveform bent into rings.
#include "common.glsl"

void main() {
  vec2 p = centred() * rot(uTime * 0.1);
  float r = length(p), a = atan(p.y, p.x) / (2.0 * PI) + 0.5;
  vec3 colour = uDark.rgb * (1.0 - 0.4 * r);
  float rings = floor(mix(2.0, 5.99, uDetail));
  for (int i = 0; i < 5; i++) {
    float k = float(i);
    if (k >= rings) break;
    float at = fract(a + k * 0.13);
    float w = waveLoop(at);
    float base = 0.30 + k * 0.13 + 0.03 * uPulse;
    float d = abs(r - base - w * (0.16 - k * 0.018));
    colour += pal(k / max(rings - 1.0, 1.0)) * (smoothstep(0.010, 0.002, d) + 0.007 * uGlow / (d + 0.010));
  }
  colour += uMid.rgb * exp(-r * 7.0) * 0.45 * uSlow.x;
  show(colour);
}

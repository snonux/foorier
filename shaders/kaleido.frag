#version 460 core
// A kaleidoscope of feedback and spectrum.
#include "common.glsl"

void main() {
  vec2 p = centred();
  float sides = floor(mix(3.0, 8.99, uDetail)) * 2.0;
  float r = length(p), a = atan(p.y, p.x) + uTime * 0.08;
  float wedge = 2.0 * PI / sides;
  a = abs(mod(a, wedge) - wedge * 0.5);
  vec2 q = r * vec2(cos(a), sin(a));
  vec2 from = (p * 0.972) * rot(0.012 * sin(uTime * 0.2) + 0.006);
  vec3 colour = max(previous(from) * mix(0.90, 0.95, uGlow - 0.5) - 1.0 / 255.0, 0.0);
  for (int i = 0; i < 4; i++) {
    float k = float(i);
    vec2 c = vec2(0.28 + 0.20 * k + 0.08 * sin(uTime * 0.5 + k * 1.9), 0.10 + 0.07 * sin(uTime * 0.37 + k * 2.6));
    float size = 0.02 + 0.13 * band(0.06 + k * 0.22);
    vec2 d = (q - c) * rot(uTime * 0.3 + k);
    float shape = mix(length(d), max(abs(d.x), abs(d.y)), step(0.5, uVariant)) - size;
    colour = mix(colour, pal(k / 3.0 + 0.1 * sin(uTime * 0.2)), smoothstep(0.008, 0.0, abs(shape)) * 0.9);
    colour += pal(k / 3.0) * 0.05 * exp(-abs(shape) * 24.0);
  }
  showRaw(colour + uDark.rgb * 0.03);
}

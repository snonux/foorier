#version 460 core
// MilkDrop style: the previous frame, zoomed, turned and warped, with the
// waveform drawn into it.
#include "common.glsl"

void main() {
  vec2 p = centred();
  float r = length(p), a = atan(p.y, p.x);
  // The warp field turns slowly into another one; bass pushes it outwards.
  float twist = 0.022 * sin(uTime * 0.23 + uSeed * 6.0) * (uVariant * 2.0 + 0.4);
  float zoom = 0.985 - 0.012 * uSlow.x - 0.006 * sin(a * 3.0 + uTime * 0.4);
  vec2 q = p * zoom * rot(twist * (1.3 - r));
  float warp = mix(0.003, 0.012, uDetail);
  q += warp * vec2(sin(q.y * 5.0 + uTime * 0.7), cos(q.x * 4.0 - uTime * 0.6)) * (0.5 + 0.5 * uSlow.y);
  vec3 old = previous(q);
  // Colours drift round as they age, which gives the trails their depth.
  old = mix(old, old.brg, 0.012);
  vec3 colour = max(old * mix(0.955, 0.982, uGlow - 0.5) - 0.8 / 255.0, 0.0);

  float at = fract(a / (2.0 * PI) + 0.5 + uTime * 0.03);
  float w = waveLoop(at);
  float d = abs(r - 0.38 - 0.05 * uSlow.x - w * 0.22);
  vec3 hue = pal(0.5 + 0.5 * sin(uTime * 0.31 + at * 6.28));
  colour += hue * (smoothstep(0.012, 0.0, d) * 0.65 + 0.0012 / (d + 0.01));
  float spark = band(fract(at * 2.0)) * smoothstep(0.03, 0.0, abs(r - 0.12 - 0.2 * band(fract(at * 2.0))));
  colour += uHigh.rgb * spark * 0.16;
  showRaw(colour + uDark.rgb * 0.02);
}

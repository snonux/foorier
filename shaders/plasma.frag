#version 460 core
// Slow liquid colour, moved by the music rather than flashing with it.
#include "common.glsl"

void main() {
  vec2 p = centred() * mix(1.0, 2.4, uDetail);
  float t = uTime * 0.35 + uFlight * 0.15;
  vec2 q = p + 0.45 * vec2(sin(p.y * 1.7 + t), cos(p.x * 1.4 - t * 0.8)) * (0.6 + 0.5 * uSlow.x);
  q += 0.25 * vec2(sin(q.y * 3.1 - t * 1.3), cos(q.x * 2.7 + t)) * (0.6 + 0.4 * uSlow.y);
  float v = sin(q.x * 2.0 + t) + sin(q.y * 2.3 - t * 0.7) + sin((q.x + q.y) * 1.6 + t * 0.5) + sin(length(q) * 3.5 - t);
  v = v * 0.125 + 0.5;
  float veins = 1.0 - abs(sin(v * PI * mix(3.0, 8.0, uVariant)));
  vec3 colour = pal(v) * (0.25 + 0.5 * v);
  colour = mix(colour, uDark.rgb, 0.45 * smoothstep(0.35, 0.0, v));
  colour += pal(1.0 - v) * pow(veins, 6.0) * 0.45 * uGlow * (0.4 + 0.6 * uNow.w);
  show(colour);
}

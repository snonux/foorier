#version 460 core
// Nested polygons travelling towards you, turning on the beat.
#include "common.glsl"

void main() {
  vec2 p = centred();
  float sides = floor(mix(3.0, 8.99, uDetail));
  vec3 colour = uDark.rgb * 0.7;
  float turned = floor(uBeats) + smoothstep(0.0, 0.5, fract(uBeats));
  float turn = turned * PI / sides * (uVariant > 0.5 ? 1.0 : 0.5);
  float r = length(p), angle = atan(p.x, p.y), wedge = 2.0 * PI / sides;
  for (int i = 0; i < 14; i++) {
    float k = float(i);
    float depth = fract(k / 14.0 - uFlight * 0.09);
    float scale = 0.10 / (depth + 0.045);
    float id = floor(k / 14.0 - uFlight * 0.09);
    // Turning and scaling the polygon only shifts the angle and the distance.
    float a = angle + turn * (mod(k, 2.0) * 2.0 - 1.0) + depth * 1.6;
    float d = cos(floor(0.5 + a / wedge) * wedge - a) * r / scale - 1.0;
    float v = band(fract(k * 0.37 + id * 0.11));
    float near = smoothstep(1.0, 0.3, depth) * smoothstep(0.0, 0.08, depth);
    float width = 0.02 + 0.10 * v;
    vec3 hue = pal(fract(k / 14.0 + 0.2));
    colour += hue * near * (0.25 + 1.0 * v) * smoothstep(width, width * 0.6, abs(d));
    colour += hue * near * 0.014 * uGlow * v / (abs(d) + 0.04);
  }
  show(colour);
}

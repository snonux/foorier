#version 460 core
// Metaballs: drops that merge, each one sized by its part of the spectrum.
#include "common.glsl"

void main() {
  vec2 p = centred();
  float wide = min(uSize.x / uSize.y, 1.7), tall = min(uSize.y / uSize.x, 1.7);
  vec2 reach = vec2(max(wide, 1.0), max(tall, 1.0)) * 0.62;
  float n = floor(mix(5.0, 12.99, uDetail));
  float field = 0.0, tint = 0.0;
  vec2 slope = vec2(0.0);
  for (int i = 0; i < 12; i++) {
    float k = float(i);
    if (k >= n) break;
    vec2 c = reach * vec2(sin(uTime * (0.23 + 0.05 * hash(k)) + k * 2.4), cos(uTime * (0.19 + 0.06 * hash(k + 9.0)) + k * 1.7));
    float size = 0.08 + 0.20 * band((k + 0.5) / n);
    vec2 d = p - c;
    float f = size * size / (dot(d, d) + 0.004);
    field += f;
    tint += f * k / (n - 1.0);
    slope -= 2.0 * d * f / (dot(d, d) + 0.004);
  }
  tint /= max(field, 1e-4);
  float inside = smoothstep(0.92, 1.0, field);
  // Treat the field as a dome: flat on top where it is strong, upright at the rim.
  float dome = sqrt(max(1.0 - 1.0 / max(field, 1.0001), 1e-3));
  vec3 normal = normalize(vec3(-slope / (2.0 * field * field * dome + 1e-4) * 0.16, 1.0));
  float light = 0.35 + 0.65 * max(dot(normal, normalize(vec3(-0.4, 0.6, 0.7))), 0.0);
  float shine = pow(max(dot(normal, normalize(vec3(-0.3, 0.5, 0.8))), 0.0), 24.0);
  vec3 hue = pal(tint);
  vec3 colour = uDark.rgb * 0.8 + hue * 0.30 * uGlow * field * field * (1.0 - inside);
  colour = mix(colour, hue * light * 0.95 + shine * 0.5, inside);
  show(colour);
}

#version 460 core
// A smooth spectrum curve with its own past fading out behind it.
#include "common.glsl"

void main() {
  vec2 uv = screenUv();
  vec3 colour = uDark.rgb * (0.4 + 0.6 * uv.y);
  float px = 1.0 / uSize.y;
  for (int i = 7; i >= 0; i--) {
    float age = float(i);
    float x = uv.x + (0.5 - uv.x) * age * 0.03;
    float h = age < 0.5 ? band(x) : past(x, age * mix(3.0, 9.0, uDetail));
    float y = 0.16 + age * 0.035 + h * 0.62 * (1.0 - age * 0.05);
    float near = 1.0 - age / 8.0;
    vec3 hue = pal(uv.x * 0.8 + age * 0.03);
    float d = uv.y - y;
    // Each curve hides the ones behind it a little, for depth.
    colour = mix(colour, uDark.rgb * 0.6 + hue * 0.28 * near * (0.3 + h), step(d, 0.0) * 0.55);
    colour += hue * near * (smoothstep(px * 2.5, 0.0, abs(d)) + 0.0035 * uGlow / (abs(d) + 0.006) * near);
  }
  show(colour);
}

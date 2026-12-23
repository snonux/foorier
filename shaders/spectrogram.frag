#version 460 core
// The spectrum over time: now on the right, low notes at the bottom.
#include "common.glsl"

void main() {
  vec2 uv = screenUv();
  float now = 0.94;
  float age = max(now - uv.x, 0.0) / now * mix(230.0, 90.0, uDetail) + uClock.y;
  float v = uv.x > now ? band(uv.y) : past(uv.y, age);
  v = pow(v, 1.5);
  vec3 colour = mix(uDark.rgb * 0.5, uLow.rgb, smoothstep(0.02, 0.35, v));
  colour = mix(colour, uMid.rgb, smoothstep(0.3, 0.65, v));
  colour = mix(colour, uHigh.rgb * 1.6, smoothstep(0.6, 1.0, v));
  colour *= 0.25 + 1.2 * v;
  if (uv.x > now) {
    // The live spectrum as bars at the edge.
    float x = (uv.x - now) / (1.0 - now);
    colour = uDark.rgb * 0.5 + pal(uv.y) * step(x, band(uv.y)) * 0.9;
  }
  colour += uHigh.rgb * smoothstep(1.5, 0.0, abs(uv.x - now) * uSize.x) * 0.4;
  show(colour + uDark.rgb * 0.25);
}

#version 460 core
// An oscilloscope with a graticule; the two channels can split.
#include "common.glsl"

// The distance to the trace, and how bright it is there: like a real beam, it is
// dimmer where it moves fast. That also keeps bursts of noise, which cover the
// whole screen, from flashing.
vec2 trace(vec2 p, float wide, float row, float offset) {
  // Distance to the nearest of a few line pieces around this pixel: a plain
  // vertical distance would make steep parts of the wave thin.
  float best = 10.0, bright = 1.0;
  float x = p.x / wide * 0.5 + 0.5, pitch = 1.0 / 220.0;
  float at = floor(x / pitch);
  // Each piece starts where the last one ended.
  float x0 = (at - 3.0) * pitch;
  vec2 a = vec2((x0 * 2.0 - 1.0) * wide, wave(x0, row) * 0.62 + offset);
  for (int i = -3; i <= 3; i++) {
    float x1 = (at + float(i + 1)) * pitch;
    vec2 b = vec2((x1 * 2.0 - 1.0) * wide, wave(x1, row) * 0.62 + offset);
    vec2 pa = p - a, ba = b - a;
    float d = length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0));
    if (d < best) {
      best = d;
      bright = clamp(4.0 * ba.x / length(ba), 0.12, 1.0);
    }
    a = b;
  }
  return vec2(best, bright);
}
void main() {
  vec2 p = centred();
  float wide = uSize.x / min(uSize.x, uSize.y);
  vec2 g = abs(fract(p * 2.5 + 0.5) - 0.5) / 2.5;
  float graticule = smoothstep(0.006, 0.0, min(g.x, g.y)) * 0.10 + smoothstep(0.005, 0.0, abs(p.y)) * 0.12;
  float split = 0.12 + 0.3 * step(0.5, uVariant);
  vec2 l = trace(p, wide, 1.0, split), r = trace(p, wide, 2.0, -split);
  float thick = mix(0.004, 0.012, uDetail);
  vec3 colour = uDark.rgb * (1.0 - 0.35 * length(p / vec2(wide, 1.0)));
  colour += uLow.rgb * graticule;
  colour += uMid.rgb * l.y * (smoothstep(thick * 1.6, thick * 0.4, l.x) + 0.010 * uGlow / (l.x + 0.012));
  colour += uHigh.rgb * r.y * (smoothstep(thick * 1.6, thick * 0.4, r.x) + 0.010 * uGlow / (r.x + 0.012));
  show(colour);
}

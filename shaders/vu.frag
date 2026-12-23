#version 460 core
// Two analogue VU meters.
#include "common.glsl"

float segment(vec2 p, vec2 a, vec2 b) {
  vec2 pa = p - a, ba = b - a;
  return length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0));
}
vec3 meter(vec2 p, float level, float peak) {
  vec2 q = abs(p) - vec2(0.84, 0.56);
  float box = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 0.06;
  float face = smoothstep(0.006, -0.006, box);
  float lamp = 0.75 + 0.25 * uNow.w;
  vec3 paper = mix(uHigh.rgb, vec3(1.0, 0.95, 0.85), 0.72) * lamp * (1.0 - 0.38 * length(p - vec2(0.0, 0.2)));
  vec3 ink = uDark.rgb * 0.25;
  vec3 red = mix(uMid.rgb, vec3(0.85, 0.1, 0.08), 0.75);

  vec2 pivot = vec2(0.0, -0.72), from = p - pivot;
  float r = length(from), a = atan(from.x, from.y), span = 0.72;
  float t = a / span * 0.5 + 0.5;
  float onArc = step(0.0, t) * step(t, 1.0);
  vec3 mark = t > 0.75 ? red : ink;
  float arc = smoothstep(0.012, 0.004, abs(r - 1.0)) * onArc;
  float ticks = floor(mix(10.0, 20.9, uDetail));
  float tick = abs(fract(t * ticks + 0.5) - 0.5) / ticks * 2.0 * span * r;
  float major = mod(floor(t * ticks + 0.5), 5.0) < 0.5 ? 0.13 : 0.07;
  float ticked = smoothstep(0.008, 0.003, tick) * step(1.0, r) * step(r, 1.0 + major) * step(-0.02, t) * step(t, 1.02);
  vec3 colour = mix(paper, mark, clamp(arc + ticked, 0.0, 1.0));

  float angle = (clamp(level, 0.0, 1.05) * 2.0 - 1.0) * span;
  vec2 tip = pivot + vec2(sin(angle), cos(angle)) * 1.1;
  float shadow = smoothstep(0.03, 0.0, segment(p - vec2(0.02, -0.03), pivot, tip)) * 0.25;
  float needle = smoothstep(0.010, 0.004, segment(p, pivot, tip));
  colour = mix(colour * (1.0 - shadow), ink, needle);
  colour = mix(colour, ink, smoothstep(0.17, 0.16, r));
  // The overload lamp.
  float lampD = length(p - vec2(0.7, 0.42));
  colour = mix(colour, red * (0.3 + 1.6 * smoothstep(0.92, 0.98, peak)), smoothstep(0.045, 0.038, lampD));
  vec3 frame = uDark.rgb * 0.8 + uLow.rgb * 0.18 * smoothstep(0.05, 0.0, abs(box));
  frame += uHigh.rgb * 0.10 * uGlow * exp(-max(box, 0.0) * 5.0) * uNow.w;
  return mix(frame, colour, face);
}
void main() {
  vec2 p = centred();
  vec2 wide = uSize / min(uSize.x, uSize.y);
  // Side by side in landscape, one above the other in portrait.
  bool landscape = uSize.x > uSize.y;
  float half1 = landscape ? wide.x * 0.5 : wide.y * 0.5;
  bool first = landscape ? p.x < 0.0 : p.y > 0.0;
  vec2 centre = landscape ? vec2(first ? -half1 : half1, 0.0) : vec2(0.0, first ? half1 : -half1);
  float scale = landscape ? min(half1 / 0.98, 1.4) : min(half1 / 0.72, 1.0);
  show(meter((p - centre) / scale, first ? uMeter.x : uMeter.y, first ? uMeter.z : uMeter.w));
}

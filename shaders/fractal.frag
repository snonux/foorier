#version 460 core
// An endless folded structure, opening and closing with the bass.
#include "common.glsl"

// How strongly each fold turns inside out; the same for the whole picture.
float gFold;
float shape(vec3 p) {
  float scale = 1.0;
  for (int i = 0; i < 6; i++) {
    p = -1.0 + 2.0 * fract(0.5 * p + 0.5);
    float k = gFold / max(dot(p, p), 0.02);
    p *= k;
    scale *= k;
  }
  return 0.25 * abs(p.y) / scale;
}
// How near the folds came to the middle, which gives the colour. Only the
// surface needs it, not every step on the way there.
float nearest(vec3 p) {
  float trap = 10.0;
  for (int i = 0; i < 6; i++) {
    p = -1.0 + 2.0 * fract(0.5 * p + 0.5);
    float r2 = dot(p, p);
    trap = min(trap, r2);
    p *= gFold / max(r2, 0.02);
  }
  return trap;
}
void main() {
  gFold = 1.12 + 0.12 * uVariant + 0.03 * uSlow.x;
  vec2 p = centred();
  float z = uFlight * 0.16;
  p *= rot(uTime * 0.05);
  // Between the big spheres, where the small structure is.
  vec3 ro = vec3(1.0 + 0.05 * sin(z * 1.3), 1.0 + 0.05 * cos(z), z);
  vec3 rd = normalize(vec3(p, 1.25));
  rd.xz *= rot(0.35 * sin(uTime * 0.08));
  rd.yz *= rot(0.25 * cos(uTime * 0.07));
  float t = 0.02, steps = 0.0;
  for (int i = 0; i < 54; i++) {
    float d = shape(ro + rd * t);
    if (d < 0.0014 * t + 0.0002 || t > 6.0) break;
    t += d;
    steps += 1.0;
  }
  vec3 q = ro + rd * t;
  float here = shape(q), kept = nearest(q);
  vec2 e = vec2(0.0015 * (1.0 + t), 0.0);
  vec3 n = normalize(vec3(shape(q + e.xyy) - here, shape(q + e.yxy) - here, shape(q + e.yyx) - here) + 1e-6);
  float at = clamp(sqrt(kept) * mix(0.9, 1.7, uDetail), 0.0, 1.0);
  float light = 0.55 + 0.65 * max(dot(n, normalize(vec3(-0.4, 0.7, -0.6))), 0.0);
  float hollow = 1.0 - steps / 54.0;
  vec3 colour = pal(at) * light * hollow * 1.5;
  colour += pal(1.0 - at) * smoothstep(0.35, 0.0, kept) * band(at) * 1.1 * uGlow;
  float ringAt = (1.0 - uPulse) * 3.0;
  colour += uHigh.rgb * uPulse * 0.25 * exp(-abs(t - ringAt) * 5.0);
  colour = mix(colour, uDark.rgb * 0.5, 1.0 - exp(-t * 0.35));
  show(colour);
}

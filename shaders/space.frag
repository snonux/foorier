#version 460 core
// Deep space: nebulae, stars that stream past, and tumbling asteroids.
#include "common.glsl"

void main() {
  vec2 p = centred();
  p *= rot(0.25 * sin(uFlight * 0.05));
  vec3 rd = normalize(vec3(p, 1.3));
  // Nebula, drifting slowly past.
  vec2 n = p * mix(0.7, 1.5, uDetail) + vec2(uFlight * 0.02, uSeed * 20.0);
  float fold = fbm(n + 1.4 * fbm(n * 1.3 + uTime * 0.015));
  float cloud = smoothstep(0.35, 0.85, fold);
  vec3 colour = uDark.rgb * 0.22;
  if (cloud > 0.0) {
    colour += pal(fbm(n * 1.7 + 7.0) * 1.5 - 0.2) * cloud * cloud * (0.35 + 0.35 * uSlow.x) * uGlow;
    colour += uHigh.rgb * pow(cloud, 6.0) * 0.35 * uSlow.y;
  }

  // Star layers at growing depth, streaking a little when we go fast.
  vec2 out1 = normalize(p + 1e-4);
  for (int i = 0; i < 7; i++) {
    float k = float(i);
    float depth = fract(k / 7.0 - uFlight * 0.10);
    float scale = mix(1.0, 16.0, depth);
    vec2 q = p * scale + k * 17.3 + floor(k / 7.0 - uFlight * 0.10) * 5.1;
    vec2 cell = floor(q);
    float h = hash2(cell + k * 3.0);
    if (h < 0.62) continue; // No star in this cell.
    vec2 at = fract(q) - 0.5 - 0.35 * (vec2(hash2(cell + 5.0), hash2(cell + 9.0)) * 2.0 - 1.0);
    float along = dot(at, out1), across = dot(at, vec2(-out1.y, out1.x));
    float streak = length(vec2(along / (1.0 + 2.5 * uNow.w * (1.0 - depth)), across));
    float near = smoothstep(1.0, 0.6, depth) * smoothstep(0.0, 0.15, depth);
    float bright = near * (0.5 + 0.9 * band(fract(h * 9.0)));
    colour += mix(vec3(1.0), pal(fract(h * 5.0)), 0.5) * bright * 0.0022 * scale / (streak * streak * 40.0 + 0.004 * scale);
  }

  // Asteroids, nearest last. Each belongs to one band and glows with it.
  float rocks = floor(mix(3.0, 7.99, uVariant));
  for (int i = 0; i < 7; i++) {
    float k = float(i);
    if (k >= rocks) break;
    float trip = uFlight * 0.055 + k / rocks;
    float life = floor(trip), z = (1.0 - fract(trip)) * 14.0 + 0.2;
    vec2 lane = vec2(hash(k + life * 7.0), hash(k * 3.0 + life * 5.0)) * 2.0 - 1.0;
    vec3 c = vec3(lane * 3.4 + sign(lane) * 0.7, z);
    float size = 0.35 + 0.45 * hash(k + life);
    float b = dot(c, rd), h = dot(c, c) - b * b;
    if (h > size * size * 1.2) continue;
    float t = b - sqrt(max(size * size - h, 0.0));
    vec3 q = (rd * t - c) / size;
    q.xz *= rot(uTime * 0.3 + k);
    q.xy *= rot(uTime * 0.2 + k * 2.0);
    float bump = noise3(q * 2.6 + k * 9.0) * 0.65 + noise3(q * 6.5 + k) * 0.35;
    float edge = sqrt(h) / size;
    if (edge > 0.72 + 0.36 * bump) continue;
    vec3 nrm = normalize(rd * t - c);
    vec3 tilt = vec3(noise3(q * 3.5 + 4.0), noise3(q * 3.5 + 8.0), noise3(q * 3.5 + 12.0)) - 0.5;
    nrm = normalize(nrm + 1.3 * tilt);
    float sun = max(dot(nrm, normalize(vec3(-0.6, 0.5, -0.5))), 0.0);
    float v = band(hash(k * 2.0));
    vec3 rock = mix(vec3(0.32), uLow.rgb, 0.35) * (0.35 + 0.8 * bump);
    vec3 lit = rock * (0.06 + 1.1 * sun) + pal(hash(k * 2.0)) * smoothstep(0.36, 0.25, bump) * v * 1.2;
    colour = mix(colour, lit, smoothstep(14.0, 10.0, z) * smoothstep(0.2, 0.9, z));
  }
  show(colour);
}

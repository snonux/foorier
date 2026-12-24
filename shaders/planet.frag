#version 460 core
// Low orbit over a generated world. The seed changes with the song, so a new
// part brings a new planet.
#include "common.glsl"

float land(vec3 q) {
  float sum = 0.0, amp = 0.5;
  for (int i = 0; i < 5; i++) {
    sum += amp * noise3(q);
    q = q * 2.03 + 1.7;
    amp *= 0.5;
  }
  return sum;
}
void main() {
  vec2 p = centred();
  p *= rot(0.32 + 0.12 * sin(uFlight * 0.05));
  vec3 rd = normalize(vec3(p.x, p.y + 0.02, 1.25));
  float world = floor(uSeed * 64.0);
  vec3 sun = normalize(vec3(-0.75, 0.42, 0.25));
  vec3 c = vec3(0.35, -2.05, 2.55);
  float radius = 2.25;

  vec3 colour = uDark.rgb * 0.16;
  // A moon.
  vec3 mc = vec3(-1.5 + 0.4 * sin(uFlight * 0.02), 1.15, 4.4);
  float mb = dot(mc, rd), mh = dot(mc, mc) - mb * mb, mr = 0.42;
  float b = dot(c, rd), h = dot(c, c) - b * b, miss = sqrt(h) - radius;
  if (miss < 0.0) {
    // The planet hides whatever is behind it.
  } else if (mh < mr * mr) {
    vec3 n = normalize(rd * (mb - sqrt(mr * mr - mh)) - mc);
    float crater = noise3(n * 6.0 + world);
    colour = mix(uLow.rgb, vec3(0.6), 0.6) * (0.03 + max(dot(n, sun), 0.0)) * (0.55 + 0.6 * crater);
  } else {
    colour += stars(rd, 26.0) + 0.5 * stars(rd, 55.0);
    colour += uHigh.rgb * 0.02 / (length(rd - sun * vec3(1.0, 1.0, -1.0)) + 0.05);
  }

  if (miss < 0.0) {
    float t = b - sqrt(radius * radius - h);
    vec3 n = normalize(rd * t - c);
    // Turn the ground under us as we fly.
    vec3 q = n;
    q.yz *= rot(-uFlight * 0.05);
    q.xy *= rot(world);
    vec3 at = q * mix(1.8, 4.2, uDetail) + world * 3.7;
    at += 0.5 * noise3(at * 0.7);
    float height = land(at);
    float e = 0.03;
    float slope = land(at + sun * e) - height;
    float day = dot(n, sun), light = smoothstep(-0.12, 0.45, day);
    float sea = smoothstep(0.50, 0.485, height);
    vec3 water = mix(uDark.rgb, uLow.rgb, 0.55) * 0.55;
    vec3 soil = mix(uLow.rgb * 0.5 + uMid.rgb * 0.25, uHigh.rgb, smoothstep(0.5, 0.75, height));
    vec3 ground = mix(soil * (1.0 - clamp(slope * 9.0, -0.5, 0.6)), water, sea);
    vec3 half1 = normalize(sun - rd);
    ground += uHigh.rgb * sea * pow(max(dot(n, half1), 0.0), 60.0) * 0.8;
    float cloud = smoothstep(0.52, 0.75, land(q * 3.2 + vec3(uTime * 0.02, world, 0.0)));
    ground = mix(ground, vec3(0.9), cloud * 0.75);
    vec3 lit = ground * (0.015 + 1.05 * light);
    // Cities on the night side twinkle with the spectrum.
    float dark = (1.0 - sea) * (1.0 - light) * (1.0 - cloud);
    if (dark > 0.0) {
      vec3 g = q * 62.0;
      float busy = smoothstep(0.45, 0.65, noise3(q * 9.0));
      float town = step(0.55, noise3(floor(g) * 0.73)) * busy * smoothstep(0.62, 0.25, length(fract(g) - 0.5));
      float share = noise3(floor(g * 0.2) * 1.7 + 3.0);
      lit += pal(share) * town * dark * (0.15 + 1.4 * band(share));
    }
    float rim = pow(1.0 + dot(n, rd), 3.0);
    lit += mix(uLow.rgb, uMid.rgb, 0.4) * rim * (0.15 + light) * 1.1 * uGlow;
    // Northern lights near the edge of the day, following the bass.
    float veil = day < 0.25 ? noise(vec2(atan(q.x, q.z) * 7.0 + uTime * 0.15, q.y * 3.0)) : 0.0;
    lit += uMid.rgb * smoothstep(0.55, 0.8, veil) * smoothstep(0.25, -0.1, day) * rim * uSlow.x * 1.6;
    colour = lit;
  } else {
    float air = exp(-miss * 13.0);
    vec3 edge = normalize(rd * b - c);
    colour += mix(uLow.rgb, uMid.rgb, 0.4) * air * (0.12 + smoothstep(-0.3, 0.6, dot(edge, sun))) * 0.85 * uGlow;
  }
  // Rings on some worlds; each groove is a band.
  if (uVariant > 0.55) {
    vec3 up = normalize(vec3(0.35, 1.0, -0.25));
    float t = dot(c, up) / dot(rd, up);
    vec3 q = rd * t - c;
    float r = length(q), front = b - sqrt(max(radius * radius - h, 0.0));
    if (t > 0.0 && r > 2.7 && r < 4.1 && (miss > 0.0 || t < front)) {
      float at = (r - 2.7) / 1.4;
      float grain = 0.45 + 0.55 * noise(vec2(r * 40.0, 1.0));
      colour = mix(colour, pal(at) * (0.25 + 0.9 * band(at)) * grain, 0.55 * grain * smoothstep(0.0, 0.08, at) * smoothstep(1.0, 0.9, at));
    }
  }
  show(colour);
}

#version 460 core
// Night mountains built from the last seconds of the song: the newest sound is
// the range on the horizon, and you fly towards it.
#include "common.glsl"

const float DEPTH = 200.0; // History rows between the camera and the horizon.
const float ROWS = 12.0;   // Rows for each unit of ground.

// The highest ground() can be, with everything at its loudest.
const float HIGHEST = 4.15;

// The ground flown over so far, in whole and started rows.
float gFlown;

float ground(vec2 p) {
  // Bass in the valley you fly along, treble out on the slopes.
  float across = abs(p.x) / 9.0;
  float age = DEPTH - p.y * ROWS - uClock.y;
  float v = past(clamp(across, 0.0, 1.0), age);
  float ridge = noise(vec2(p.x * 1.3, p.y + gFlown) * 0.9 + uSeed * 50.0);
  float rock = noise(vec2(p.x, p.y + gFlown) * mix(2.0, 6.0, uDetail));
  float valley = smoothstep(0.35, 3.6, abs(p.x));
  return valley * (v * 2.3 * (0.55 + 0.7 * ridge) + ridge * 0.9 + rock * 0.16) + v * 0.16 + rock * 0.05;
}

vec3 sky(vec3 rd) {
  float up = max(rd.y, 0.0);
  vec3 colour = mix(uLow.rgb * 0.34 + uMid.rgb * 0.10, uDark.rgb * 0.5, smoothstep(0.0, 0.45, up));
  if (up > 0.03) colour += stars(rd, 26.0) * smoothstep(0.03, 0.2, up);
  // The moon, and curtains of northern lights that carry the spectrum.
  float moon = length(rd - normalize(vec3(0.42, 0.42, 1.0)));
  colour += uHigh.rgb * (smoothstep(0.075, 0.07, moon) * 0.8 + 0.018 * uGlow / (moon + 0.05));
  if (up <= 0.08) return colour;
  float x = rd.x * 0.8 + 0.5 + 0.10 * sin(rd.y * 9.0 + uTime * 0.25) + 0.05 * noise(vec2(rd.x * 7.0, uTime * 0.2));
  float curtain = band(abs(fract(x) * 2.0 - 1.0));
  colour += pal(fract(x)) * curtain * uGlow * 0.42 * smoothstep(0.08, 0.16, up) * exp(-max(up - 0.12, 0.0) * 6.0);
  return colour;
}

void main() {
  gFlown = floor(uFlight * ROWS) / ROWS + uClock.y / ROWS;
  vec2 p = centred();
  // Gentle banking on autopilot.
  float bank = 0.10 * sin(uFlight * 0.13);
  p *= rot(bank);
  vec3 ro = vec3(0.9 * sin(uFlight * 0.11), 1.45 + 0.12 * sin(uFlight * 0.17), 0.0);
  vec3 rd = normalize(vec3(p.x + bank * 1.2, p.y - 0.12, 1.5));
  vec3 colour;
  float t = 0.25, hit = -1.0, before = t;
  if (rd.y < 0.55) {
    for (int i = 0; i < 72; i++) {
      vec3 q = ro + rd * t;
      float above = q.y - ground(q.xz);
      if (above < 0.004 * t) { hit = t; break; }
      before = t;
      t += max(above * 0.46, 0.014 * t);
      if (t > 16.0 || (rd.y > 0.0 && q.y > HIGHEST)) break;
    }
  }
  if (hit > 0.0) {
    // Halve the last step a few times for a clean edge.
    for (int i = 0; i < 4; i++) {
      float m = 0.5 * (before + hit);
      vec3 q = ro + rd * m;
      if (q.y < ground(q.xz)) hit = m; else before = m;
    }
    vec3 q = ro + rd * hit;
    float e = 0.02 + 0.012 * hit;
    float here = ground(q.xz);
    vec3 n = normalize(vec3(here - ground(q.xz + vec2(e, 0.0)), e, here - ground(q.xz + vec2(0.0, e))));
    float moonlight = max(dot(n, normalize(vec3(0.5, 0.55, 0.45))), 0.0);
    float high = clamp(here / 3.0, 0.0, 1.0);
    vec3 rock = mix(uDark.rgb * 0.9 + 0.02, pal(high), 0.25 + 0.6 * high);
    vec3 lit = rock * (0.10 + 0.75 * moonlight);
    // Contour lines glow with the bass; a soft wave runs outwards on a beat.
    float line = abs(fract(here * 5.0) - 0.5) / 5.0;
    lit += pal(high + 0.2) * smoothstep(0.02 + 0.004 * hit, 0.0, line) * (0.10 + 0.25 * uSlow.x) * uGlow * exp(-hit * 0.45) * step(0.35, uVariant);
    lit += uHigh.rgb * smoothstep(0.75, 1.0, high) * moonlight * 0.5;
    float front = (1.0 - uPulse) * 9.0;
    lit += uMid.rgb * uPulse * 0.35 * exp(-abs(hit - front) * 1.6);
    colour = mix(lit, sky(normalize(vec3(rd.x, 0.02, rd.z))), smoothstep(3.0, 15.5, hit));
  } else {
    colour = sky(rd);
  }
  show(colour);
}

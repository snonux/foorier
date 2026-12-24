#version 460 core
// A flight through a neon city: every tower is a bar of the spectrum.
#include "common.glsl"

vec2 tower(vec2 cell) {
  // Height, and which part of the spectrum lives there.
  float h = hash2(cell + uSeed * 31.0);
  float share = fract(h * 7.3);
  return vec2(0.7 + 2.0 * h + 2.6 * band(share) * (0.4 + h), share);
}
const float TALLEST = 6.35; // What tower() can reach.

void main() {
  vec2 p = centred();
  float bank = 0.12 * sin(uFlight * 0.21);
  p *= rot(bank);
  vec3 ro = vec3(0.45 * sin(uFlight * 0.23), 1.25 + 0.45 * sin(uFlight * 0.09), uFlight * 1.6);
  vec3 rd = normalize(vec3(p.x + bank, p.y - 0.08, 1.35));
  vec3 night = mix(uLow.rgb * 0.42 + uMid.rgb * 0.12, uDark.rgb * 0.45, smoothstep(-0.05, 0.5, rd.y));
  float floorT = rd.y < 0.0 ? -ro.y / rd.y : 1e5;
  // Past this the ray is under the street, above every roof, or lost in the haze.
  float reach = min(30.0, rd.y < 0.0 ? floorT : (TALLEST - ro.y) / max(rd.y, 1e-5));

  // Walk the ground grid cell by cell: exact, and far cheaper than marching.
  vec2 cell = floor(ro.xz), dir = sign(rd.xz + 1e-5), inv = 1.0 / (abs(rd.xz) + 1e-5);
  vec2 next = (dir * (cell - ro.xz) + max(dir, 0.0)) * inv;
  float t = 0.0;
  vec2 side = vec2(0.0);
  float found = -1.0;
  vec2 info = vec2(0.0);
  vec3 normal = vec3(0.0);
  for (int i = 0; i < 46; i++) {
    // Keep the avenue the camera follows free.
    if (abs(cell.x + 0.5) > 1.0) {
      info = tower(cell);
      // A box inside the cell, with a gap for the side streets.
      vec3 lo = vec3(cell.x + 0.12, 0.0, cell.y + 0.12), hi = vec3(cell.x + 0.88, info.x, cell.y + 0.88);
      vec3 a = (lo - ro) / rd, b = (hi - ro) / rd;
      vec3 near = min(a, b), far = max(a, b);
      float enter = max(max(near.x, near.y), near.z), leave = min(min(far.x, far.y), far.z);
      if (enter < leave && leave > 0.0) {
        found = max(enter, 0.0);
        normal = enter == near.x ? vec3(1.0, 0.0, 0.0) : enter == near.y ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0);
        break;
      }
    }
    side = next.x < next.y ? vec2(1.0, 0.0) : vec2(0.0, 1.0);
    t = min(next.x, next.y);
    next += side * inv;
    cell += side * dir;
    if (t > reach) break;
  }
  vec3 colour;
  if (found >= 0.0 && found < floorT) {
    vec3 hue = pal(info.y);
    float v = band(info.y);
    vec3 q = ro + rd * found;
    if (normal.y > 0.5) {
      colour = hue * (0.10 + 0.25 * v);
    } else {
      float along = normal.x > 0.5 ? q.z : q.x;
      vec2 w = vec2(along * mix(10.0, 22.0, uDetail), q.y * mix(8.0, 18.0, uDetail));
      float room = hash2(floor(w) + cell * 13.0);
      vec2 f = abs(fract(w) - 0.5);
      float pane = smoothstep(0.38, 0.32, f.x) * smoothstep(0.34, 0.28, f.y);
      // Treble lights more windows.
      float on = smoothstep(0.0, 0.12, 0.22 + 0.30 * uSlow.z + 0.4 * v - room);
      colour = uDark.rgb * 0.4 + hue * 0.05;
      colour += mix(hue, vec3(1.0, 0.85, 0.6), 0.35) * pane * on * 0.8;
      // Neon along the roof and the corners.
      float roof = abs(q.y - info.x + 0.03);
      float corner = min(abs(fract(along) - 0.12), abs(fract(along) - 0.88));
      colour += hue * (smoothstep(0.035, 0.015, roof) + 0.025 * uGlow / (roof + 0.05)) * (0.25 + 1.1 * v);
      colour += hue * smoothstep(0.018, 0.006, corner) * (0.08 + 0.6 * v) * step(0.4, uVariant);
    }
    colour = mix(colour, night, 1.0 - exp(-found * 0.085));
  } else if (floorT < 60.0) {
    vec3 q = ro + rd * floorT;
    vec2 g = abs(fract(q.xz + 0.5) - 0.5);
    float lane = smoothstep(0.03, 0.0, min(g.x, g.y));
    float dash = smoothstep(0.03, 0.01, abs(q.x)) * step(0.5, fract(q.z * 0.8));
    // Cars: lights running along the avenue, faster than we fly.
    float carX = abs(abs(q.x) - 0.45), way = q.x > 0.0 ? 1.0 : -1.0;
    float carZ = fract((q.z - way * uTime * 1.5) * 0.22);
    float cars = smoothstep(0.07, 0.0, carX) * smoothstep(0.03, 0.0, abs(carZ - 0.5) - 0.01);
    vec3 street = uDark.rgb * 0.35 + uLow.rgb * lane * 0.25 + uHigh.rgb * dash * 0.35;
    street += (way > 0.0 ? vec3(1.0, 0.15, 0.1) : vec3(1.0, 0.95, 0.8)) * cars * 0.9;
    // A wave of light runs down the street with every beat.
    float ahead = q.z - ro.z;
    street += uMid.rgb * uPulse * 0.4 * exp(-abs(ahead - (1.0 - uPulse) * 12.0) * 1.2) * exp(-abs(q.x) * 0.8);
    colour = mix(street, night, 1.0 - exp(-floorT * 0.085));
  } else {
    colour = night;
    if (rd.y > 0.1) colour += stars(rd, 30.0) * 0.8 * smoothstep(0.1, 0.4, rd.y);
  }
  show(colour);
}

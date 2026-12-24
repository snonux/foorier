#version 460 core
// The disco: a lit floor, light beams and a mirror ball. The dancers are
// polygons drawn over it (lib/src/visuals/overlays/dancers.dart), which uses the
// same camera as eye() below.
#include "common.glsl"

void main() {
  vec2 p = centred();
  // Keep in step with DiscoCamera in dancers.dart.
  float a = uTime * 0.16;
  vec3 eye = vec3(sin(a) * 5.4, 1.9 + 0.5 * sin(uTime * 0.11), cos(a) * 5.4);
  vec3 f = normalize(vec3(0.0, 1.25, 0.0) - eye);
  vec3 r = normalize(cross(vec3(0.0, 1.0, 0.0), f)), u = cross(f, r);
  vec3 rd = normalize(p.x * r + p.y * u + 1.55 * f);

  float around = atan(rd.x, rd.z);
  vec3 colour = uDark.rgb * 0.30 + uLow.rgb * 0.10 * exp(-abs(rd.y) * 5.0);
  // A wall of tall equaliser columns all around the room.
  if (rd.y > -0.12) {
    float columns = floor(mix(40.0, 96.0, uDetail)), slot = fract(around / (2.0 * PI)) * columns;
    float share = abs(fract(floor(slot) / columns * 4.0) * 2.0 - 1.0);
    float high = band(share) * 0.34;
    float col = smoothstep(0.12, 0.2, fract(slot)) * smoothstep(0.88, 0.8, fract(slot));
    colour += pal(share) * col * smoothstep(high, high - 0.01, rd.y + 0.04) * smoothstep(-0.12, 0.0, rd.y) * 0.42;
  }

  if (rd.y < 0.0) {
    float t = -eye.y / rd.y;
    vec2 g = (eye + rd * t).xz;
    float inside = smoothstep(5.2, 5.1, max(abs(g.x), abs(g.y)));
    vec2 tile = floor(g), e = abs(fract(g) - 0.5);
    // Every other tile lights up, a new pattern on every beat.
    float beat = floor(uBeats), into = smoothstep(0.0, 0.25, fract(uBeats));
    float was = hash2(tile + beat - 1.0), now = hash2(tile + beat);
    float lit = mix(step(0.55, was), step(0.55, now), into);
    float v = band(hash2(tile * 1.7));
    vec3 hue = pal(hash2(tile + 3.0));
    float pane = smoothstep(0.48, 0.44, max(e.x, e.y));
    vec3 lamp = hue * pane * (0.05 + lit * (0.22 + 0.45 * v)) + hue * 0.03;
    // Spots thrown by the mirror ball wander over floor and room.
    vec2 s = g * 1.3 * rot(uTime * 0.15);
    lamp += uHigh.rgb * smoothstep(0.16, 0.08, length(fract(s) - 0.5)) * step(0.6, hash2(floor(s))) * 0.35;
    float fog = exp(-t * 0.035);
    colour = mix(colour * 0.6 + uDark.rgb * 0.1, lamp, inside * fog);
  }

  // Beams from the ceiling, swinging with the beat.
  for (int i = 0; i < 6; i++) {
    float k = float(i);
    float at = k / 6.0 * 2.0 * PI;
    vec3 from = vec3(sin(at) * 3.4, 6.0, cos(at) * 3.4);
    float swing = uBeats * PI * 0.25 + k * 1.3;
    vec3 dir = normalize(vec3(sin(swing) * 0.7 - sin(at) * 0.3, -1.7, cos(swing * 0.8) * 0.7 - cos(at) * 0.3));
    // The closest approach of the view ray and the beam.
    vec3 w = eye - from;
    float b = dot(rd, dir), d = dot(rd, w), e = dot(dir, w), den = max(1.0 - b * b, 1e-3);
    float along = (e - b * d) / den, seen = (b * e - d) / den;
    if (along < 0.0 || seen < 0.0 || from.y + dir.y * along < 0.0) continue;
    float gap = length(w + rd * seen - dir * along);
    float width = 0.05 + along * 0.075;
    colour += pal(k / 5.0) * exp(-gap * gap / (width * width)) * 0.13 * uGlow * (0.35 + 0.9 * band(k / 6.0 + 0.05)) * exp(-along * 0.12);
  }

  // The mirror ball.
  vec3 c = vec3(0.0, 3.3, 0.0) - eye;
  float b = dot(c, rd), h = dot(c, c) - b * b, size = 0.42;
  if (h < size * size) {
    vec3 n = normalize(rd * (b - sqrt(size * size - h)) - c);
    float turn = atan(n.x, n.z) + uTime * 0.4;
    vec2 facet = floor(vec2(turn / (2.0 * PI) * 28.0, asin(n.y) / PI * 14.0));
    float spark = hash2(facet + floor(uTime * 0.8));
    vec2 seam = abs(fract(vec2(turn / (2.0 * PI) * 28.0, asin(n.y) / PI * 14.0)) - 0.5);
    float pane = smoothstep(0.5, 0.42, max(seam.x, seam.y));
    colour = mix(uDark.rgb, pal(hash2(facet)), 0.6) * pane * (0.25 + 0.55 * spark) + vec3(0.9) * pane * step(0.93, spark) * 0.7;
  } else {
    colour += uHigh.rgb * 0.010 * uGlow / (sqrt(h) - size + 0.12);
  }
  show(colour);
}

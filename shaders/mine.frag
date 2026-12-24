#version 460 core
// Twisting mine tunnels, flown with six degrees of freedom. Our own look, in
// the spirit of the old shareware shooters.
#include "common.glsl"

vec3 path(float z) {
  return vec3(1.5 * sin(z * 0.17) + 0.8 * sin(z * 0.071 + 1.0), 1.1 * cos(z * 0.13) + 0.7 * sin(z * 0.093), z);
}
float section(vec2 q, float z) {
  // The corridor changes between a hexagon and a square, with wider halls.
  float hall = 1.0 + 0.32 * smoothstep(0.3, 0.9, sin(z * 0.11));
  vec2 a = abs(q);
  float hex = max(a.x * 0.866 + a.y * 0.5, a.y);
  float box = max(a.x, a.y);
  return hall - mix(hex, box, smoothstep(-0.4, 0.4, sin(z * 0.045 + uSeed * 6.0)));
}
// The walls without their grooves: all the march needs, and without its costly
// angle at every step.
float walls(vec2 q, float z) {
  float d = section(q, z);
  // Ribs every two units.
  float rib = abs(fract(z * 0.5) - 0.5);
  return d - 0.10 * smoothstep(0.10, 0.06, rib);
}
// With the grooves, for the light.
float mine(vec3 p) {
  vec2 q = p.xy - path(p.z).xy;
  float a = atan(q.y, q.x) / (2.0 * PI) * floor(mix(12.0, 30.0, uDetail));
  return (walls(q, p.z) + 0.025 * smoothstep(0.42, 0.5, abs(fract(a) - 0.5))) * 0.8;
}
void main() {
  vec2 p = centred();
  float z = uFlight * 1.9;
  vec3 ro = path(z), ahead = path(z + 1.6);
  vec3 f = normalize(ahead - ro);
  float roll = 0.55 * sin(z * 0.06) + (ahead.x - ro.x) * 0.35;
  vec3 r = normalize(cross(vec3(sin(roll), cos(roll), 0.0), f)), u = cross(f, r);
  vec3 rd = normalize(p.x * r + p.y * u + 1.15 * f);
  float t = 0.05;
  float gathered = 0.0;
  for (int i = 0; i < 56; i++) {
    vec3 q = ro + rd * t;
    float d = walls(q.xy - path(q.z).xy, q.z) * 0.85;
    if (d < 0.002 * t || t > 26.0) break;
    // Light from the lamps hangs in the dusty air.
    gathered += d * exp(-abs(fract(q.z * 0.25) - 0.5) * 18.0 - t * 0.16);
    t += d;
  }
  vec3 q = ro + rd * t;
  vec2 e = vec2(0.004, 0.0);
  float here = mine(q);
  vec3 n = normalize(vec3(mine(q + e.xyy) - here, mine(q + e.yxy) - here, mine(q + e.yyx) - here));
  vec2 local = q.xy - path(q.z).xy;
  float around = atan(local.y, local.x);
  float rockiness = noise(vec2(around * 6.0, q.z * 3.0)) * 0.6 + 0.4 * noise(vec2(around * 17.0, q.z * 9.0));
  float part = floor(q.z * 0.25);
  vec3 hue = pal(hash(part + uSeed * 10.0));
  float v = band(hash(part * 1.7 + 3.0));
  vec3 rock = mix(vec3(0.34), uDark.rgb + uLow.rgb * 0.7, 0.55) * (0.35 + 0.7 * rockiness);
  float lampLit = max(dot(n, -rd), 0.0);
  vec3 colour = rock * (1.15 * lampLit / (0.6 + 0.07 * t * t) + 0.06);
  // One lamp ring in every fourth unit; it carries a band and glows on.
  float ring = abs(fract(q.z * 0.25) - 0.5) * 4.0;
  colour += hue * smoothstep(0.10, 0.05, ring) * (0.45 + 1.4 * v);
  colour += hue * rock * 4.5 * exp(-ring * 1.6) * (0.25 + v) * uGlow;
  // Guide lights along the floor race ahead on the beat.
  float bolt = abs(q.z - z - (1.0 - uPulse) * 16.0);
  colour += uHigh.rgb * uPulse * 0.6 * exp(-bolt * 1.3);
  float stripe = smoothstep(0.05, 0.02, abs(abs(local.x) - 0.35)) * step(local.y, 0.0) * step(0.5, fract(q.z * 1.5));
  colour += uHigh.rgb * stripe * 0.25 * step(0.5, uVariant);
  colour = mix(colour, uDark.rgb * 0.25, 1.0 - exp(-t * 0.075));
  colour += uMid.rgb * gathered * 0.05 * uGlow * (0.4 + 0.6 * uNow.w);
  show(colour);
}

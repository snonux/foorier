// Shared by every scene: the uniforms, in the order SceneRenderer sets them
// (lib/src/visuals/scene_renderer.dart), and small helpers. Keep both in step.
#include <flutter/runtime_effect.glsl>
precision highp float;

uniform vec2 uSize;    // Pixels drawn.
uniform float uTime;   // Seconds, slowed down by reduced motion.
uniform float uFlight; // Distance flown; grows faster while the music is loud.
uniform vec4 uNow;     // Bass, mid, treble (1 = normal for the song), loudness 0..1.
uniform vec4 uSlow;    // Bass, mid, treble, damped; w is the beat pulse, 1 to 0.
uniform vec4 uMeter;   // Level left, level right, peak left, peak right.
uniform vec4 uLook;    // Detail, glow, variant (each 0..1), and a seed.
uniform vec4 uClock;   // Beats counted, progress to the next history row, spare, spare.
uniform vec4 uDark;    // The palette: background, then low to high.
uniform vec4 uLow;
uniform vec4 uMid;
uniform vec4 uHigh;
uniform sampler2D uAudio;   // 512x4: spectrum and notes, left wave, right wave.
uniform sampler2D uHistory; // 64x256: past spectra, the newest in the first row.
uniform sampler2D uPrev;    // This scene's previous frame.

out vec4 fragColor;

const float PI = 3.14159265;
const float HISTORY = 256.0;

#define uDetail uLook.x
#define uGlow (0.5 + uLook.y)
#define uVariant uLook.z
#define uSeed uLook.w
#define uPulse uSlow.w
#define uBeats uClock.x

// The palette from low (0) to high (1).
vec3 pal(float t) {
  t = clamp(t, 0.0, 1.0) * 2.0;
  return t < 1.0 ? mix(uLow.rgb, uMid.rgb, t) : mix(uMid.rgb, uHigh.rgb, t - 1.0);
}

vec4 audioRow(float x, float row) {
  return texture(uAudio, vec2((floor(clamp(x, 0.0, 0.9999) * 512.0) + 0.5) / 512.0, (row + 0.5) / 4.0));
}

// Spectrum, its peak and the notes at x = 0..1.
float band(float x) { return audioRow(x, 0.0).r; }
float peakAt(float x) { return audioRow(x, 0.0).g; }
float note(float i) { return audioRow((i + 0.5) / 12.0, 0.0).b; }

// Waveform -1..1. Two bytes a sample: one would show steps on a large screen.
float waveTexel(float i, float row) {
  vec4 t = texture(uAudio, vec2((clamp(i, 0.0, 511.0) + 0.5) / 512.0, (row + 0.5) / 4.0));
  return (t.r * 65280.0 + t.g * 255.0) / 65535.0 * 2.0 - 1.0;
}
float wave(float x, float row) {
  float at = clamp(x, 0.0, 1.0) * 511.0;
  return mix(waveTexel(floor(at), row), waveTexel(floor(at) + 1.0, row), fract(at));
}
float waveMono(float x) { return 0.5 * (wave(x, 1.0) + wave(x, 2.0)); }
// The waveform as a closed loop, for x = 0..1 around a circle: the last quarter
// blends into the stretch just before the start, so both ends meet.
float waveLoop(float x) {
  float w = waveMono(0.2 + 0.8 * x);
  return x > 0.75 ? mix(w, waveMono(0.8 * x - 0.6), smoothstep(0.75, 1.0, x)) : w;
}

// The spectrum `age` rows ago.
float past(float x, float age) {
  // Eased between bands, or curves would show their 64 corners.
  float at = clamp(x, 0.0, 1.0) * 63.0;
  at = floor(at) + smoothstep(0.0, 1.0, fract(at));
  vec2 uv = vec2(at + 0.5, clamp(age, 0.0, HISTORY - 2.0) + 0.5) / vec2(64.0, HISTORY);
  return texture(uHistory, uv).r;
}

float hash(float n) { return fract(sin(n * 127.1) * 43758.5453); }
float hash2(vec2 p) {
  vec3 q = fract(vec3(p.xyx) * 0.1031);
  q += dot(q, q.yzx + 33.33);
  return fract((q.x + q.y) * q.z);
}
// hash2() at the corners of a cell: p, one to the right, one up, and both. The
// corners share their coordinates, so this costs far less than four calls, and
// noise is where the sceneries spend most of their time.
vec4 hashCorners(vec2 p) {
  vec4 q = fract(vec4(p.x, p.x + 1.0, p.y, p.y + 1.0) * 0.1031);
  vec4 a = q.xyxy, b = q.zzww;
  vec4 d = a * (b + 33.33) + b * (a + 33.33) + a * (a + 33.33);
  return fract((a + b + 2.0 * d) * (a + d));
}
float noise(vec2 p) {
  vec2 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  vec4 h = hashCorners(floor(p));
  vec2 across = mix(h.xz, h.yw, f.x);
  return mix(across.x, across.y, f.y);
}
float fbm(vec2 p) {
  float sum = 0.0, amp = 0.5;
  for (int i = 0; i < 5; i++) {
    sum += amp * noise(p);
    p = mat2(1.6, 1.2, -1.2, 1.6) * p + 3.1;
    amp *= 0.5;
  }
  return sum;
}
float noise3(vec3 p) {
  vec3 i = floor(p), f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  vec2 a = i.xy + i.z * vec2(37.0, 17.0);
  vec4 h = mix(hashCorners(a), hashCorners(a + vec2(37.0, 17.0)), f.z);
  vec2 across = mix(h.xz, h.yw, f.x);
  return mix(across.x, across.y, f.y);
}
mat2 rot(float a) {
  float c = cos(a), s = sin(a);
  return mat2(c, s, -s, c);
}

// Stars in the direction rd, `size` cells to a unit; each twinkles with a band.
float stars(vec3 rd, float size) {
  vec2 q = rd.xy / max(rd.z, 0.2) * size, cell = floor(q);
  float h = hash2(cell);
  if (h < 0.93) return 0.0; // Most cells are empty.
  vec2 at = fract(q) - 0.5 - 0.3 * (vec2(hash2(cell + 7.0), hash2(cell + 13.0)) * 2.0 - 1.0);
  return smoothstep(0.13, 0.02, length(at)) * (0.35 + 0.65 * band(fract(h * 97.0)));
}

// 0..1 across the screen, y up.
vec2 screenUv() {
  vec2 p = FlutterFragCoord().xy / uSize;
  return vec2(p.x, 1.0 - p.y);
}
// Centred, y up, the shorter side spanning -1..1, so shapes stay round and fit
// in portrait as well as landscape.
vec2 centred() {
  vec2 p = FlutterFragCoord().xy * 2.0 - uSize;
  return vec2(p.x, -p.y) / min(uSize.x, uSize.y);
}
// The previous frame at a centred() position, black outside it.
vec3 previous(vec2 p) {
  vec2 uv = vec2(p.x, -p.y) * min(uSize.x, uSize.y) / uSize * 0.5 + 0.5;
  vec2 inside = step(vec2(0.0), uv) * step(uv, vec2(1.0));
  return texture(uPrev, clamp(uv, 0.0, 1.0)).rgb * inside.x * inside.y;
}

// Bright colours roll off instead of clipping to flat patches; a little noise
// hides the banding of dark gradients.
void show(vec3 colour) {
  colour = 1.0 - exp(-max(colour, 0.0) * 1.35);
  colour += (hash2(FlutterFragCoord().xy) - 0.5) / 255.0;
  fragColor = vec4(clamp(colour, 0.0, 1.0), 1.0);
}
// For scenes that read their previous frame: no roll-off or noise, which would
// add up frame after frame.
void showRaw(vec3 colour) { fragColor = vec4(clamp(colour, 0.0, 1.0), 1.0); }

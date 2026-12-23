#version 460 core
// Fades the previous frame, like the glow of a tube. Lines and particles are
// drawn over it (lib/src/visuals/overlays/), so their trails linger.
#include "common.glsl"

void main() {
  vec2 p = centred();
  float keep = mix(0.80, 0.94, uGlow - 0.5);
  // The constant takes the last faint trace away: 8 bits would never reach 0.
  vec3 colour = max(previous(p * 0.998) * keep - 1.2 / 255.0, 0.0);
  showRaw(max(colour, uDark.rgb * 0.35 * (1.0 - 0.4 * length(p))));
}

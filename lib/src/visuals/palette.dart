import 'dart:ui';

/// Four colours a scene draws with: its background, then low to high.
class Palette {
  const Palette(this.name, this.dark, this.low, this.mid, this.high);

  final String name;
  final Color dark, low, mid, high;

  /// The colour at [t], 0 (low) to 1 (high); the shaders' pal() does the same.
  Color at(double t) {
    final x = t.clamp(0.0, 1.0) * 2;
    return x < 1 ? Color.lerp(low, mid, x)! : Color.lerp(mid, high, x - 1)!;
  }

  static Palette lerp(Palette a, Palette b, double t) => Palette(
    b.name,
    Color.lerp(a.dark, b.dark, t)!,
    Color.lerp(a.low, b.low, t)!,
    Color.lerp(a.mid, b.mid, t)!,
    Color.lerp(a.high, b.high, t)!,
  );
}

/// Saturated red stays out of all of them: fast changes to and from it are the
/// riskiest for people with photosensitive epilepsy.
const palettes = [
  Palette('Afterglow', Color(0xff120a2a), Color(0xff3b32d6), Color(0xffe0389a), Color(0xffffc857)),
  Palette('Lagoon', Color(0xff04161f), Color(0xff0b6fb8), Color(0xff19c9b0), Color(0xffe6ff9a)),
  Palette('Ember', Color(0xff180a08), Color(0xff7a2f1c), Color(0xffe8782a), Color(0xffffe08a)),
  Palette('Aurora', Color(0xff06121a), Color(0xff1f8f6a), Color(0xff57e08a), Color(0xffb79cff)),
  Palette('Ultraviolet', Color(0xff0c0618), Color(0xff5a22c8), Color(0xffa85cff), Color(0xff7ff6ff)),
  Palette('Moonlight', Color(0xff080c14), Color(0xff34507e), Color(0xff8fb2dc), Color(0xfff7f4e6)),
  Palette('Sherbet', Color(0xff1a1220), Color(0xffff7a9c), Color(0xffffb86b), Color(0xff8ff0d0)),
  Palette('Phosphor', Color(0xff020c06), Color(0xff0d6b32), Color(0xff35e06a), Color(0xffd8ffd0)),
];

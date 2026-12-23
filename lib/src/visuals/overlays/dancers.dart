import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import '../palette.dart';
import '../scene.dart';
import '../visual_inputs.dart';
import 'dance_moves.dart';
import 'scene_overlay.dart';
import 'vec3.dart';

/// The camera of disco.frag, so polygons stand on the shader's floor.
class DiscoCamera {
  DiscoCamera(double time, this.size)
    : eye = Vec3(math.sin(time * 0.16) * 5.4, 1.9 + 0.5 * math.sin(time * 0.11), math.cos(time * 0.16) * 5.4) {
    _forward = (const Vec3(0, 1.25, 0) - eye).normalized;
    _right = const Vec3(0, 1, 0).cross(_forward).normalized;
    _up = _forward.cross(_right);
  }

  static const double _zoom = 1.55;
  final Size size;
  final Vec3 eye;
  late final Vec3 _forward, _right, _up;

  double depth(Vec3 p) => (p - eye).dot(_forward);

  Offset project(Vec3 p) {
    final v = p - eye;
    final scale = _zoom / math.max(v.dot(_forward), 0.05) * size.shortestSide / 2;
    return Offset(size.width / 2 + v.dot(_right) * scale, size.height / 2 - v.dot(_up) * scale);
  }
}

/// Low-poly people dancing in time with the tracked tempo. Real polygons, flat
/// shaded and sorted back to front, which costs the GPU next to nothing.
class Dancers implements SceneOverlay {
  final _mesh = _Mesh();

  @override
  void paint(Canvas canvas, Size size, VisualInputs inputs, Palette palette, Look look, double dt) {
    final camera = DiscoCamera(inputs.time, size);
    // Beams of coloured light sweep over the crowd.
    final sweep = inputs.time * 0.5;
    _mesh.begin(camera, Vec3(math.sin(sweep) * 0.6, 1, math.cos(sweep) * 0.6).normalized);
    final count = 5 + (look.detail * 6).round();
    for (var i = 0; i < count; i++) {
      _addDancer(i, inputs, palette, look);
    }
    _mesh.draw(canvas);
  }

  void _addDancer(int i, VisualInputs inputs, Palette palette, Look look) {
    // A sunflower pattern: evenly spread, never in rows.
    final angle = i * 2.399963, radius = 0.35 + 1.22 * math.sqrt(i.toDouble());
    final at = Vec3(math.sin(angle) * radius, 0, math.cos(angle) * radius);
    final person = _Person(i);
    final frame = inputs.frame;
    // In silence people stand and sway instead of freezing in mid-air.
    final energy = frame.silentFor > 1.5
        ? 0.12
        : (0.45 + 0.55 * frame.bassSlow.clamp(0.0, 1.4)) * (0.6 + 0.4 * inputs.motion);
    final pose = DanceMoves.pose(person: i, beat: frame.beatClock, energy: energy);
    final turn = i * 1.9 + pose.turn;
    final height = person.height;
    Vec3 place(Vec3 p) => at + p.rotatedY(turn) * height;

    final light = 0.95 + 0.45 * inputs.band((i % 7) / 7 + 0.05);
    final top = palette.at((i * 0.37 + 0.2) % 1),
        bottom = Color.lerp(palette.dark, palette.at((i * 0.61 + 0.3) % 1), 0.4)!;
    void limb(Vec3 a, Vec3 b, double from, double to, Color color, {int sides = 5, bool closed = false}) =>
        _mesh.addTube(place(a), place(b), from * height, to * height, color, light, sides: sides, closed: closed);

    _addLegs(limb, pose, person, bottom, palette.high);
    _addArms(limb, pose, person, top);
    if (person.skirt) limb(pose.waist, pose.pelvis + const Vec3(0, -0.24, 0), 0.10, 0.26, top, sides: 8, closed: true);
    limb(pose.pelvis, pose.waist, 0.13, 0.105, person.skirt ? top : bottom, sides: 6);
    limb(pose.waist, pose.chest, 0.105, 0.17, top, sides: 6);
    limb(pose.chest, pose.neck, 0.17, 0.05, top, sides: 6);
    limb(pose.neck, pose.head, 0.04, 0.045, person.skin);
    _mesh.addHead(
      place(pose.head + const Vec3(0, 0.10, 0)),
      turn,
      0.115 * height,
      person.skin,
      person.hair,
      light,
      long: person.skirt,
    );
  }

  void _addLegs(_Limb limb, Pose pose, _Person person, Color trousers, Color shoes) {
    for (final (hip, knee, foot) in [(pose.hipL, pose.kneeL, pose.footL), (pose.hipR, pose.kneeR, pose.footR)]) {
      limb(hip, knee, 0.085, 0.06, trousers);
      limb(knee, foot + const Vec3(0, 0.05, 0), 0.06, 0.04, person.skirt ? person.skin : trousers);
      limb(
        foot + const Vec3(0, 0.035, -0.05),
        foot + const Vec3(0, 0.03, 0.15),
        0.045,
        0.035,
        shoes,
        sides: 4,
        closed: true,
      );
    }
  }

  void _addArms(_Limb limb, Pose pose, _Person person, Color top) {
    for (final (shoulder, elbow, hand) in [
      (pose.shoulderL, pose.elbowL, pose.handL),
      (pose.shoulderR, pose.elbowR, pose.handR),
    ]) {
      limb(shoulder, elbow, 0.055, 0.042, top);
      limb(elbow, hand, 0.04, 0.03, person.skin);
      limb(hand, hand + (hand - elbow) * 0.32, 0.042, 0.02, person.skin, sides: 4, closed: true);
    }
  }
}

/// Adds one part of a body: from [a] to [b], in the person's own coordinates.
typedef _Limb = void Function(Vec3 a, Vec3 b, double from, double to, Color color, {int sides, bool closed});

/// What stays the same about one dancer.
class _Person {
  _Person(int i)
    : height = 0.92 + 0.16 * ((i * 0.618) % 1),
      skirt = i % 3 == 1,
      skin = _skins[i * 5 % _skins.length],
      hair = _hairs[i * 3 % _hairs.length];

  static const _skins = [Color(0xfff1c9a5), Color(0xff8d5a3b), Color(0xffd9a066), Color(0xff5c3a28), Color(0xffe8b48c)];
  static const _hairs = [Color(0xff2a1a12), Color(0xffc9a15a), Color(0xff121014), Color(0xff7a3b1e)];
  final double height;
  final bool skirt;
  final Color skin, hair;
}

/// Triangles collected for one draw call.
class _Mesh {
  late DiscoCamera _camera;
  late Vec3 _light;
  final List<_Triangle> _triangles = [];

  void begin(DiscoCamera camera, Vec3 light) {
    _camera = camera;
    _light = light;
    _triangles.clear();
  }

  /// A tapered prism from [a] to [b]. Only a [closed] one gets end faces: the
  /// ends of limbs are hidden in the next limb.
  void addTube(
    Vec3 a,
    Vec3 b,
    double from,
    double to,
    Color color,
    double light, {
    int sides = 5,
    bool closed = false,
  }) {
    final axis = (b - a).normalized;
    final side = axis.cross(axis.y.abs() > 0.9 ? const Vec3(0, 0, 1) : const Vec3(0, 1, 0)).normalized;
    final other = axis.cross(side), inside = (a + b) * 0.5;
    var a0 = a + side * from, b0 = b + side * to;
    for (var i = 1; i <= sides; i++) {
      final angle = i / sides * 2 * math.pi;
      final out = side * math.cos(angle) + other * math.sin(angle);
      final a1 = a + out * from, b1 = b + out * to;
      _add(a0, a1, b1, inside, color, light);
      _add(a0, b1, b0, inside, color, light);
      if (closed) {
        _add(a, a0, a1, inside, color, light);
        _add(b, b0, b1, inside, color, light);
      }
      a0 = a1;
      b0 = b1;
    }
  }

  /// A faceted ball: hair on top and at the back, a face in front.
  void addHead(Vec3 centre, double turn, double radius, Color skin, Color hair, double light, {required bool long}) {
    const rings = 4, sides = 7;
    Vec3 corner(int ring, int i) {
      final v = ring / rings * math.pi, h = i / sides * 2 * math.pi;
      final p = Vec3(math.sin(v) * math.sin(h) * 0.86, math.cos(v) * 1.12, math.sin(v) * math.cos(h));
      return centre + p.rotatedY(turn) * radius;
    }

    for (var ring = 0; ring < rings; ring++) {
      for (var i = 0; i < sides; i++) {
        final a = corner(ring, i), b = corner(ring, i + 1), c = corner(ring + 1, i), d = corner(ring + 1, i + 1);
        final middle = (((a + b + c + d) * 0.25) - centre).rotatedY(-turn) * (1 / radius);
        final color = middle.y > 0.5 || middle.z < (middle.y > -0.3 || long ? 0.1 : -2) ? hair : skin;
        _add(a, b, d, centre, color, light);
        _add(a, d, c, centre, color, light);
      }
    }
    if (long) {
      final back = const Vec3(0, -0.4, -0.75).rotatedY(turn) * radius;
      addTube(centre + back, centre + back + Vec3(0, -radius * 1.5, 0), radius * 0.6, radius * 0.25, hair, light);
    }
  }

  void _add(Vec3 a, Vec3 b, Vec3 c, Vec3 inside, Color color, double light) {
    var normal = (b - a).cross(c - a);
    final centre = (a + b + c) * (1 / 3);
    if (normal.dot(centre - inside) < 0) normal = normal * -1;
    // Facing away: the front of the same body hides it.
    if (normal.dot(centre - _camera.eye) >= 0) return;
    final depth = _camera.depth(centre);
    if (depth < 0.4) return;
    final n = normal.normalized;
    final shade = light * (0.36 + 0.68 * math.max(0, n.dot(_light))) * math.exp(-math.max(0, depth - 5) * 0.05);
    final flat = Color.from(
      alpha: 1,
      red: math.min(1, color.r * shade),
      green: math.min(1, color.g * shade),
      blue: math.min(1, color.b * shade),
    );
    _triangles.add(_Triangle(_camera.project(a), _camera.project(b), _camera.project(c), depth, flat.toARGB32()));
  }

  void draw(Canvas canvas) {
    if (_triangles.isEmpty) return;
    _triangles.sort((a, b) => b.depth.compareTo(a.depth));
    final positions = Float32List(_triangles.length * 6), colors = Int32List(_triangles.length * 3);
    for (var i = 0; i < _triangles.length; i++) {
      final t = _triangles[i];
      positions.setAll(6 * i, [t.a.dx, t.a.dy, t.b.dx, t.b.dy, t.c.dx, t.c.dy]);
      colors.fillRange(3 * i, 3 * i + 3, t.color);
    }
    final vertices = Vertices.raw(VertexMode.triangles, positions, colors: colors);
    canvas.drawVertices(vertices, BlendMode.dst, Paint());
    vertices.dispose();
  }
}

class _Triangle {
  const _Triangle(this.a, this.b, this.c, this.depth, this.color);

  final Offset a, b, c;
  final double depth;
  final int color;
}

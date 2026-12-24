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
}

/// Low-poly people dancing in time with the tracked tempo. Real polygons, flat
/// shaded and sorted back to front, which costs the GPU next to nothing.
class Dancers extends SceneOverlay {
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

/// Triangles collected for one draw call. A crowd is some two thousand of them,
/// sixty times a second, so they live in flat lists that are kept from frame to
/// frame rather than in an object each.
class _Mesh {
  late Vec3 _eye, _light, _forward, _right, _up;
  double _middleX = 0, _middleY = 0, _zoom = 1;

  // The corners of the body part being added: in the room, and on screen with
  // their distance from the camera.
  static const int _mostCorners = 64;
  final Float64List _x = Float64List(_mostCorners), _y = Float64List(_mostCorners), _z = Float64List(_mostCorners);
  final Float64List _screenX = Float64List(_mostCorners), _screenY = Float64List(_mostCorners);
  final Float64List _depth = Float64List(_mostCorners);
  int _corners = 0;

  // The triangles seen: six screen coordinates, a colour and a sorting key each.
  Float32List _points = Float32List(6 * 2048);
  Int32List _colors = Int32List(2048);
  Uint16List _keys = Uint16List(2048);
  int _count = 0;

  void begin(DiscoCamera camera, Vec3 light) {
    _eye = camera.eye;
    _forward = camera._forward;
    _right = camera._right;
    _up = camera._up;
    _middleX = camera.size.width / 2;
    _middleY = camera.size.height / 2;
    _zoom = DiscoCamera._zoom * camera.size.shortestSide / 2;
    _light = light;
    _count = 0;
  }

  void _corner(double x, double y, double z) {
    final i = _corners++, dx = x - _eye.x, dy = y - _eye.y, dz = z - _eye.z;
    final depth = dx * _forward.x + dy * _forward.y + dz * _forward.z, scale = _zoom / math.max(depth, 0.05);
    _x[i] = x;
    _y[i] = y;
    _z[i] = z;
    _depth[i] = depth;
    _screenX[i] = _middleX + (dx * _right.x + dy * _right.y + dz * _right.z) * scale;
    _screenY[i] = _middleY - (dx * _up.x + dy * _up.y + dz * _up.z) * scale;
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
    final other = axis.cross(side), inside = (a + b) * 0.5, circle = _circles[sides]!;
    _corners = 0;
    for (var i = 0; i < sides; i++) {
      final c = circle[2 * i], s = circle[2 * i + 1];
      final x = side.x * c + other.x * s, y = side.y * c + other.y * s, z = side.z * c + other.z * s;
      _corner(a.x + x * from, a.y + y * from, a.z + z * from);
      _corner(b.x + x * to, b.y + y * to, b.z + z * to);
    }
    if (closed) {
      _corner(a.x, a.y, a.z);
      _corner(b.x, b.y, b.z);
    }
    for (var i = 0; i < sides; i++) {
      final a0 = 2 * i, b0 = a0 + 1, a1 = i + 1 == sides ? 0 : a0 + 2, b1 = a1 + 1;
      _add(a0, a1, b1, inside, color, light);
      _add(a0, b1, b0, inside, color, light);
      if (closed) {
        _add(2 * sides, a0, a1, inside, color, light);
        _add(2 * sides + 1, b0, b1, inside, color, light);
      }
    }
  }

  /// Cosine and sine of the corners of each prism used.
  static final Map<int, Float64List> _circles = {
    for (final sides in const [4, 5, 6, 8])
      sides: Float64List.fromList([
        for (var i = 0; i < sides; i++) ...[math.cos(i / sides * 2 * math.pi), math.sin(i / sides * 2 * math.pi)],
      ]),
  };

  static const int _headRings = 4, _headSides = 7;

  /// The corners of a head of radius 1 that looks along +z, ring by ring.
  static final List<Vec3> _head = [
    for (var ring = 0; ring <= _headRings; ring++)
      for (var i = 0; i < _headSides; i++) _headCorner(ring / _headRings * math.pi, i / _headSides * 2 * math.pi),
  ];
  static Vec3 _headCorner(double v, double h) =>
      Vec3(math.sin(v) * math.sin(h) * 0.86, math.cos(v) * 1.12, math.sin(v) * math.cos(h));

  /// The four corners of a facet of [_head].
  static (int, int, int, int) _facet(int ring, int i) {
    final row = ring * _headSides, next = (i + 1) % _headSides;
    return (row + i, row + next, row + _headSides + i, row + _headSides + next);
  }

  /// Which facets are hair: the top and the back, further down if it is long.
  static List<bool> _hairOf({required bool long}) => [
    for (var ring = 0; ring < _headRings; ring++)
      for (var i = 0; i < _headSides; i++) _isHair(_facet(ring, i), long: long),
  ];
  static bool _isHair((int, int, int, int) facet, {required bool long}) {
    final middle = (_head[facet.$1] + _head[facet.$2] + _head[facet.$3] + _head[facet.$4]) * 0.25;
    return middle.y > 0.5 || middle.z < (middle.y > -0.3 || long ? 0.1 : -2);
  }

  static final List<bool> _longHair = _hairOf(long: true), _shortHair = _hairOf(long: false);

  /// A faceted ball: hair on top and at the back, a face in front.
  void addHead(Vec3 centre, double turn, double radius, Color skin, Color hair, double light, {required bool long}) {
    final cos = math.cos(turn) * radius, sin = math.sin(turn) * radius, isHair = long ? _longHair : _shortHair;
    _corners = 0;
    for (final p in _head) {
      _corner(centre.x + p.x * cos + p.z * sin, centre.y + p.y * radius, centre.z + p.z * cos - p.x * sin);
    }
    for (var ring = 0; ring < _headRings; ring++) {
      for (var i = 0; i < _headSides; i++) {
        final (a, b, c, d) = _facet(ring, i);
        final color = isHair[ring * _headSides + i] ? hair : skin;
        _add(a, b, d, centre, color, light);
        _add(a, d, c, centre, color, light);
      }
    }
    if (long) {
      final back = const Vec3(0, -0.4, -0.75).rotatedY(turn) * radius;
      addTube(centre + back, centre + back + Vec3(0, -radius * 1.5, 0), radius * 0.6, radius * 0.25, hair, light);
    }
  }

  /// Adds the triangle between three corners, if it can be seen.
  void _add(int a, int b, int c, Vec3 inside, Color color, double light) {
    final ax = _x[a], ay = _y[a], az = _z[a];
    final ux = _x[b] - ax, uy = _y[b] - ay, uz = _z[b] - az, vx = _x[c] - ax, vy = _y[c] - ay, vz = _z[c] - az;
    var nx = uy * vz - uz * vy, ny = uz * vx - ux * vz, nz = ux * vy - uy * vx;
    final x = ax + (ux + vx) / 3, y = ay + (uy + vy) / 3, z = az + (uz + vz) / 3;
    if (nx * (x - inside.x) + ny * (y - inside.y) + nz * (z - inside.z) < 0) {
      nx = -nx;
      ny = -ny;
      nz = -nz;
    }
    // Facing away: the front of the same body hides it.
    if (nx * (x - _eye.x) + ny * (y - _eye.y) + nz * (z - _eye.z) >= 0) return;
    final depth = (_depth[a] + _depth[b] + _depth[c]) / 3;
    if (depth < 0.4) return;
    final facing = (nx * _light.x + ny * _light.y + nz * _light.z) / math.sqrt(nx * nx + ny * ny + nz * nz);
    final shade = light * (0.36 + 0.68 * math.max(0.0, facing)) * math.exp(-math.max(0.0, depth - 5) * 0.05);
    if (_count == _colors.length) _grow();
    final i = _count++, at = 6 * i;
    _points[at] = _screenX[a];
    _points[at + 1] = _screenY[a];
    _points[at + 2] = _screenX[b];
    _points[at + 3] = _screenY[b];
    _points[at + 4] = _screenX[c];
    _points[at + 5] = _screenY[c];
    _colors[i] = 0xff000000 | _byte(color.r * shade) << 16 | _byte(color.g * shade) << 8 | _byte(color.b * shade);
    // The furthest first. The room is less than 16 deep; steps are 0.25 mm.
    _keys[i] = 65535 - math.min(65535, (depth * 4096).toInt());
  }

  static int _byte(double v) => v >= 1 ? 255 : (v * 255 + 0.5).toInt();

  void _grow() {
    final more = 2 * _count;
    _points = Float32List(6 * more)..setAll(0, _points);
    _colors = Int32List(more)..setAll(0, _colors);
    _keys = Uint16List(more)..setAll(0, _keys);
  }

  void draw(Canvas canvas) {
    if (_count == 0) return;
    final order = _sorted(), positions = Float32List(_count * 6), colors = Int32List(_count * 3);
    for (var i = 0; i < _count; i++) {
      final from = 6 * order[i], to = 6 * i, color = _colors[order[i]];
      for (var k = 0; k < 6; k++) {
        positions[to + k] = _points[from + k];
      }
      colors[3 * i] = colors[3 * i + 1] = colors[3 * i + 2] = color;
    }
    final vertices = Vertices.raw(VertexMode.triangles, positions, colors: colors);
    canvas.drawVertices(vertices, BlendMode.dst, Paint());
    vertices.dispose();
  }

  /// The triangles by their keys: a radix sort, a byte at a time. Several times
  /// faster than sort() with a function that compares two.
  Uint32List _sorted() {
    var from = Uint32List(_count), to = Uint32List(_count);
    for (var i = 0; i < _count; i++) {
      from[i] = i;
    }
    for (final shift in const [0, 8]) {
      final starts = Uint32List(257);
      for (var i = 0; i < _count; i++) {
        starts[(_keys[i] >> shift & 255) + 1]++;
      }
      for (var b = 0; b < 256; b++) {
        starts[b + 1] += starts[b];
      }
      for (var i = 0; i < _count; i++) {
        to[starts[_keys[from[i]] >> shift & 255]++] = from[i];
      }
      (from, to) = (to, from);
    }
    return from;
  }
}

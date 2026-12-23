import 'dart:math' as math;

import 'vec3.dart';

/// Where a dancer's joints are, for a person 1.8 units tall at the origin,
/// facing +z; left is -x.
class Pose {
  Pose({
    required this.pelvis,
    required this.lean,
    required this.footL,
    required this.footR,
    required this.handL,
    required this.handR,
    required this.turn,
  }) {
    waist = pelvis + Vec3(lean * 0.3, 0.20, 0);
    chest = pelvis + Vec3(lean * 0.8, 0.46, 0.01);
    neck = pelvis + Vec3(lean, 0.60, 0.01);
    head = pelvis + Vec3(lean * 1.15, 0.68, 0.03);
    hipL = pelvis + const Vec3(-0.095, -0.03, 0);
    hipR = pelvis + const Vec3(0.095, -0.03, 0);
    shoulderL = chest + const Vec3(-0.19, 0.03, 0);
    shoulderR = chest + const Vec3(0.19, 0.03, 0);
    kneeL = _bend(hipL, footL, 0.45, const Vec3(-0.15, 0, 1));
    kneeR = _bend(hipR, footR, 0.45, const Vec3(0.15, 0, 1));
    // Reach no further than the arm allows, or the elbow has nowhere to go.
    handL = _within(shoulderL, handL, 0.52);
    handR = _within(shoulderR, handR, 0.52);
    elbowL = _bend(shoulderL, handL, 0.27, const Vec3(-0.8, -0.6, -0.4));
    elbowR = _bend(shoulderR, handR, 0.27, const Vec3(0.8, -0.6, -0.4));
  }

  final Vec3 pelvis, footL, footR;
  final double lean, turn;
  Vec3 handL, handR;
  late final Vec3 waist, chest, neck, head, hipL, hipR, shoulderL, shoulderR, kneeL, kneeR, elbowL, elbowR;

  static Vec3 _within(Vec3 from, Vec3 to, double reach) {
    final d = to - from, l = d.length;
    return l <= reach ? to : from + d * (reach / l);
  }

  /// The joint between two bones of length [bone], bent towards [hint].
  static Vec3 _bend(Vec3 a, Vec3 b, double bone, Vec3 hint) {
    final d = b - a, half = d.length / 2, axis = d.normalized;
    final out = math.sqrt(math.max(0, bone * bone - half * half));
    final side = (hint - axis * hint.dot(axis)).normalized;
    return (a + b) * 0.5 + side * out;
  }
}

/// Six moves, all driven by the beat clock. Only hands, feet and hips are
/// described; knees and elbows follow from those.
abstract final class DanceMoves {
  static const int count = 6;

  /// Every dancer changes to another move after 16 beats, not all at once.
  static Pose pose({required int person, required double beat, required double energy}) {
    final shifted = beat + person * 3;
    final part = (shifted / 16).floor(), into = shifted - part * 16;
    int move(int part) => (person * 5 + part * (person.isEven ? 1 : 5)) % count;
    final now = _move(move(part), beat, energy);
    if (into >= 1) return now;
    // Blend over one beat; the eye accepts that as a step in between.
    final before = _move(move(part - 1), beat, energy), t = into * into * (3 - 2 * into);
    return Pose(
      pelvis: Vec3.lerp(before.pelvis, now.pelvis, t),
      lean: before.lean + (now.lean - before.lean) * t,
      footL: Vec3.lerp(before.footL, now.footL, t),
      footR: Vec3.lerp(before.footR, now.footR, t),
      handL: Vec3.lerp(before.handL, now.handL, t),
      handR: Vec3.lerp(before.handR, now.handR, t),
      turn: before.turn + (now.turn - before.turn) * t,
    );
  }

  static Pose _move(int move, double beat, double energy) => switch (move) {
    0 => _twoStep(beat, energy),
    1 => _saturdayNight(beat, energy),
    2 => _handsUp(beat, energy),
    3 => _robot(beat, energy),
    4 => _twist(beat, energy),
    _ => _jump(beat, energy),
  };

  /// Down on the beat, up in between.
  static double _bounce(double beat) => 0.5 + 0.5 * math.cos(beat * 2 * math.pi);

  static Pose _twoStep(double beat, double e) {
    final sway = math.sin(beat * math.pi),
        step = math.max(0, math.sin(beat * math.pi)),
        back = math.max(0, -math.sin(beat * math.pi));
    return Pose(
      pelvis: Vec3(sway * 0.13 * e, 0.86 - 0.06 * e * _bounce(beat), 0),
      lean: -sway * 0.05 * e,
      footL: Vec3(-0.16 + 0.12 * step * e, 0.10 * step * e, 0.02),
      footR: Vec3(0.16 - 0.12 * back * e, 0.10 * back * e, 0.02),
      handL: Vec3(-0.30, 1.12 + 0.16 * sway * e, 0.26 + 0.10 * sway * e),
      handR: Vec3(0.30, 1.12 - 0.16 * sway * e, 0.26 - 0.10 * sway * e),
      turn: sway * 0.18 * e,
    );
  }

  /// One arm points at the ceiling, then down across the body.
  static Pose _saturdayNight(double beat, double e) {
    final t = (0.5 - 0.5 * math.cos(beat * math.pi)), up = t * t * (3 - 2 * t), left = (beat / 8).floor().isOdd;
    final raised = Vec3.lerp(const Vec3(-0.12, 0.95, 0.24), const Vec3(0.55, 1.95, 0.12), up);
    const hip = Vec3(-0.27, 0.98, 0.05);
    Vec3 mirrored(Vec3 v) => Vec3(-v.x, v.y, v.z);
    return Pose(
      pelvis: Vec3((left ? 1 : -1) * (0.10 - 0.16 * up) * e, 0.86 - 0.05 * e * _bounce(beat), 0),
      lean: (left ? -1 : 1) * 0.08 * (up - 0.4) * e,
      footL: const Vec3(-0.22, 0, 0),
      footR: const Vec3(0.22, 0, 0.04),
      handL: left ? mirrored(raised) : hip,
      handR: left ? mirrored(hip) : raised,
      turn: (left ? -0.35 : 0.35) * e,
    );
  }

  static Pose _handsUp(double beat, double e) {
    final sway = math.sin(beat * math.pi);
    return Pose(
      pelvis: Vec3(-sway * 0.10 * e, 0.87 - 0.07 * e * _bounce(beat), 0),
      lean: sway * 0.10 * e,
      footL: const Vec3(-0.17, 0, 0),
      footR: const Vec3(0.17, 0, 0),
      handL: Vec3(-0.22 + 0.22 * sway * e, 1.45 + 0.42 * e, 0.10),
      handR: Vec3(0.22 + 0.22 * sway * e, 1.45 + 0.42 * e, 0.10),
      turn: 0.1 * sway,
    );
  }

  /// Snaps from one stance to the next and holds it.
  static Pose _robot(double beat, double e) {
    final whole = beat.floorToDouble(), snap = math.min(1, (beat - whole) * 5), s = snap * snap * (3 - 2 * snap);
    double held(double Function(double) f) => f(whole - 1) + (f(whole) - f(whole - 1)) * s;
    final a = held((b) => b % 2 == 0 ? 1 : -1), c = held((b) => b % 4 < 2 ? 1 : -1);
    return Pose(
      pelvis: Vec3(0.05 * c * e, 0.87, 0),
      lean: 0.05 * a * e,
      footL: const Vec3(-0.15, 0, 0),
      footR: const Vec3(0.15, 0, 0),
      handL: Vec3(-0.34, 1.28 + 0.24 * a * e, 0.26),
      handR: Vec3(0.34, 1.28 - 0.24 * a * e, 0.26),
      turn: 0.45 * c * e,
    );
  }

  static Pose _twist(double beat, double e) {
    final swing = math.sin(beat * 2 * math.pi), low = 0.5 + 0.5 * math.sin(beat * math.pi / 4);
    return Pose(
      pelvis: Vec3(0, 0.86 - 0.17 * low * e, 0),
      lean: 0.03 * swing * e,
      footL: Vec3(-0.15, 0, 0.06 * swing * e),
      footR: Vec3(0.15, 0, -0.06 * swing * e),
      handL: Vec3(-0.34 + 0.14 * swing * e, 1.10 - 0.14 * low * e, 0.24 + 0.08 * swing),
      handR: Vec3(0.34 + 0.14 * swing * e, 1.10 - 0.14 * low * e, 0.24 - 0.08 * swing),
      turn: 0.42 * swing * e,
    );
  }

  static Pose _jump(double beat, double e) {
    // Lands on the beat: in the air in between.
    final air = math.sin((beat % 1) * math.pi), lift = 0.20 * air * e;
    return Pose(
      pelvis: Vec3(0, 0.80 + 0.08 * air + lift, 0),
      lean: 0,
      footL: Vec3(-0.17, lift * 0.9, -0.05 * air),
      footR: Vec3(0.17, lift * 0.9, -0.05 * air),
      handL: Vec3(-0.26 - 0.08 * air, 1.35 + (0.35 * air + 0.1) * e + lift, 0.16),
      handR: Vec3(0.26 + 0.08 * air, 1.35 + (0.35 * air + 0.1) * e + lift, 0.16),
      turn: 0.25 * math.sin(beat * math.pi / 2) * e,
    );
  }
}

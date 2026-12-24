import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import '../palette.dart';
import '../scene.dart';
import '../visual_inputs.dart';
import 'scene_overlay.dart';

/// Particles thrown up by the bands: bass in the middle, treble at the sides,
/// with gravity and trails from the phosphor shader.
class Fountain extends SceneOverlay {
  static const int _count = 700, _tints = 6;

  // Position and speed in shares of the screen's height; life in seconds.
  final Float32List _x = Float32List(_count), _y = Float32List(_count);
  final Float32List _vx = Float32List(_count), _vy = Float32List(_count);
  final Float32List _life = Float32List(_count);
  final Uint8List _tint = Uint8List(_count);
  final math.Random _random = math.Random();

  /// The live particles of one tint, as drawRawPoints takes them.
  final Float32List _points = Float32List(_count * 2);
  int _next = 0;
  double _owed = 0;

  @override
  void paint(Canvas canvas, Size size, VisualInputs inputs, Palette palette, Look look, double dt) {
    // A long pause must not throw everything off screen in one step.
    final step = math.min(dt, 0.05);
    _emit(inputs, look, step);
    _move(step, 0.75 + 0.5 * look.variant);
    _draw(canvas, size, palette, look);
  }

  void _emit(VisualInputs inputs, Look look, double dt) {
    _owed += dt * (120 + 260 * look.detail) * inputs.frame.level * inputs.sensitivity.clamp(0.5, 1.5);
    while (_owed >= 1) {
      _owed--;
      final share = _random.nextDouble();
      final power = inputs.band(share);
      if (power < 0.08) continue;
      final i = _next = (_next + 1) % _count;
      final side = _random.nextBool() ? 1 : -1;
      _x[i] = side * share * 0.55 + (_random.nextDouble() - 0.5) * 0.03;
      _y[i] = 0.02;
      _vx[i] = side * (0.03 + 0.12 * _random.nextDouble()) * (1 - share);
      _vy[i] = (0.55 + 0.75 * power) * (0.85 + 0.3 * _random.nextDouble());
      _life[i] = 2.6;
      _tint[i] = (share * _tints).floor().clamp(0, _tints - 1);
    }
  }

  void _move(double dt, double gravity) {
    for (var i = 0; i < _count; i++) {
      if (_life[i] <= 0) continue;
      _life[i] -= dt;
      _vy[i] -= gravity * dt;
      _x[i] += _vx[i] * dt;
      _y[i] += _vy[i] * dt;
      if (_y[i] < 0) _life[i] = 0;
    }
  }

  void _draw(Canvas canvas, Size size, Palette palette, Look look) {
    // Narrow screens squeeze the spread so the outer jets stay visible.
    final spread = math.min(size.height, size.width * 0.8);
    for (var tint = 0; tint < _tints; tint++) {
      var used = 0;
      for (var i = 0; i < _count; i++) {
        if (_life[i] <= 0 || _tint[i] != tint) continue;
        _points[used++] = size.width / 2 + _x[i] * spread;
        _points[used++] = size.height * (1 - _y[i]);
      }
      if (used == 0) continue;
      final raw = Float32List.sublistView(_points, 0, used), color = palette.at(tint / (_tints - 1));
      void dots(double width, double alpha) => canvas.drawRawPoints(
        PointMode.points,
        raw,
        Paint()
          ..color = color.withValues(alpha: alpha)
          ..strokeWidth = width * size.shortestSide / 1000
          ..strokeCap = StrokeCap.round
          ..blendMode = BlendMode.plus,
      );
      dots(24, 0.07 + 0.12 * look.glow);
      dots(7, 0.9);
    }
  }
}

import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../palette.dart';
import '../scene.dart';
import '../visual_inputs.dart';
import 'scene_overlay.dart';

/// The letters around the note wheel, each as bright as its note.
class NoteLabels extends SceneOverlay {
  static const _names = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];

  /// Steps of brightness, too fine to see. Laying out text is slow, so each
  /// letter is kept in every brightness it has had.
  static const int _steps = 48;
  final Map<int, TextPainter> _letters = {};

  /// What the kept letters were made for.
  (double, int, int)? _madeFor;

  @override
  void paint(Canvas canvas, Size size, VisualInputs inputs, Palette palette, Look look, double dt) {
    final centre = size.center(Offset.zero), radius = size.shortestSide / 2;
    final now = (radius, palette.low.toARGB32(), palette.high.toARGB32());
    if (now != _madeFor) {
      dispose();
      _madeFor = now;
    }
    for (var i = 0; i < 12; i++) {
      // The same order as chroma.frag: by fifths for the second variant.
      final note = look.variant > 0.5 ? i * 7 % 12 : i;
      final angle = i / 12 * 2 * math.pi, step = (inputs.frame.chroma[note].clamp(0.0, 1.0) * _steps).round();
      final painter = _letters[note * (_steps + 1) + step] ??= _letter(note, step / _steps, palette, radius);
      final at = centre + Offset(math.sin(angle), -math.cos(angle)) * radius * 0.83;
      painter.paint(canvas, at - painter.size.center(Offset.zero));
    }
  }

  TextPainter _letter(int note, double strength, Palette palette, double radius) => TextPainter(
    text: TextSpan(
      text: _names[note],
      style: TextStyle(
        color: Color.lerp(palette.low, palette.high, strength)!.withValues(alpha: 0.45 + 0.55 * strength),
        // Android's own; Linux falls back to its default.
        fontFamily: 'Roboto',
        fontSize: radius * 0.085,
        fontWeight: FontWeight.w600,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  @override
  void dispose() {
    for (final letter in _letters.values) {
      letter.dispose();
    }
    _letters.clear();
  }
}

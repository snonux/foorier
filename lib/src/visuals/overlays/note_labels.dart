import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../palette.dart';
import '../scene.dart';
import '../visual_inputs.dart';
import 'scene_overlay.dart';

/// The letters around the note wheel, each as bright as its note.
class NoteLabels implements SceneOverlay {
  static const _names = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];

  @override
  void paint(Canvas canvas, Size size, VisualInputs inputs, Palette palette, Look look, double dt) {
    final centre = size.center(Offset.zero), radius = size.shortestSide / 2;
    for (var i = 0; i < 12; i++) {
      // The same order as chroma.frag: by fifths for the second variant.
      final note = look.variant > 0.5 ? i * 7 % 12 : i;
      final angle = i / 12 * 2 * math.pi, strength = inputs.frame.chroma[note].clamp(0.0, 1.0);
      final painter = TextPainter(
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
      final at = centre + Offset(math.sin(angle), -math.cos(angle)) * radius * 0.83;
      painter
        ..paint(canvas, at - painter.size.center(Offset.zero))
        ..dispose();
    }
  }
}

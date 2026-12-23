import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:audio_analysis/audio_analysis.dart';

import '../palette.dart';
import '../scene.dart';
import '../visual_inputs.dart';
import 'scene_overlay.dart';

/// Left against right, turned by 45 degrees: mono is a vertical line, wide
/// stereo a cloud. The phosphor shader below makes the trace linger.
class XyScope implements SceneOverlay {
  final Float32List _points = Float32List(waveCount * 2);

  @override
  void paint(Canvas canvas, Size size, VisualInputs inputs, Palette palette, Look look, double dt) {
    final reach = size.shortestSide * 0.62, centre = size.center(Offset.zero);
    final frame = inputs.frame;
    for (var i = 0; i < waveCount; i++) {
      final l = frame.left[i] * inputs.sensitivity, r = frame.right[i] * inputs.sensitivity;
      _points[2 * i] = centre.dx + (r - l) * math.sqrt1_2 * reach;
      _points[2 * i + 1] = centre.dy - (l + r) * math.sqrt1_2 * 0.72 * reach;
    }
    final unit = size.shortestSide / 1000;
    void stroke(double width, Color color) => canvas.drawRawPoints(
      PointMode.polygon,
      _points,
      Paint()
        ..color = color
        ..strokeWidth = width * unit
        ..strokeCap = StrokeCap.round
        ..blendMode = BlendMode.plus,
    );
    stroke(9 + 10 * look.detail, palette.low.withValues(alpha: 0.10 + 0.12 * look.glow));
    stroke(4, palette.mid.withValues(alpha: 0.35));
    stroke(1.6, palette.high.withValues(alpha: 0.8));
  }
}

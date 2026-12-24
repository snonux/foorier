import 'dart:ui';

import '../palette.dart';
import '../scene.dart';
import '../visual_inputs.dart';

/// Draws over a scene's shader, into the same image: lines, particles and
/// polygons are cheap for a canvas and costly for a fragment shader.
abstract class SceneOverlay {
  void paint(Canvas canvas, Size size, VisualInputs inputs, Palette palette, Look look, double dt);

  /// Gives back what it keeps between frames.
  void dispose() {}
}

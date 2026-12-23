// Photosensitivity: no scene may flash more than three times in a second over
// a quarter of the picture (after WCAG 2.3.1), whatever the music does.
//
// Needs the real shaders: flutter test --enable-impeller
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:audio_analysis/audio_analysis.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foorier/src/visuals/palette.dart';
import 'package:foorier/src/visuals/scene.dart';
import 'package:foorier/src/visuals/scene_renderer.dart';
import 'package:foorier/src/visuals/visual_inputs.dart';

const width = 96, height = 64, block = 8, fps = 30;

/// The nastiest input: full-scale noise bursts with silence between, [rate]
/// times a second.
Float32List bursts(int from, int frames, double rate, math.Random random) {
  final out = Float32List(frames * 2);
  for (var i = 0; i < frames; i++) {
    final on = ((from + i) / 48000 * rate) % 1 < 0.35;
    if (on) out[2 * i] = out[2 * i + 1] = random.nextDouble() * 1.9 - 0.95;
  }
  return out;
}

double linear(int v) {
  final c = v / 255;
  return c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
}

/// Mean relative luminance of each block. Blocks rather than pixels: a thin
/// line passing by is movement, not a flash.
List<double> blocks(ByteData data) {
  final out = List<double>.filled(width ~/ block * (height ~/ block), 0);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final at = 4 * (y * width + x);
      out[y ~/ block * (width ~/ block) + x ~/ block] +=
          (0.2126 * linear(data.getUint8(at)) +
              0.7152 * linear(data.getUint8(at + 1)) +
              0.0722 * linear(data.getUint8(at + 2))) /
          (block * block);
    }
  }
  return out;
}

/// The frames at which one block's luminance turned, by a tenth of full white
/// or more with the darker side below 0.8: WCAG's definition.
List<int> turns(List<double> values) {
  final out = <int>[];
  var low = values.first, high = values.first, direction = 0;
  for (var i = 1; i < values.length; i++) {
    final v = values[i];
    low = math.min(low, v);
    high = math.max(high, v);
    if (direction <= 0 && v - low >= 0.1 && low < 0.8) {
      out.add(i);
      direction = 1;
      high = v;
    } else if (direction >= 0 && high - v >= 0.1 && v < 0.8) {
      out.add(i);
      direction = -1;
      low = v;
    }
    if (direction > 0) low = v < high ? low : v;
    if (direction < 0) high = v > low ? high : v;
    if (direction > 0 && v >= high) low = v;
    if (direction < 0 && v <= low) high = v;
  }
  return out;
}

int mostInOneSecond(List<int> frames) {
  var most = 0;
  for (var i = 0; i < frames.length; i++) {
    most = math.max(most, frames.skip(i).takeWhile((f) => f < frames[i] + fps).length);
  }
  return most;
}

void main() {
  test('the flash counter counts', () {
    final square = [for (var i = 0; i < 90; i++) (i ~/ 3).isEven ? 0.0 : 0.6];
    expect(mostInOneSecond(turns(square)), 10);
    expect(turns([for (var i = 0; i < 90; i++) 0.3 + 0.04 * (i % 2)]), isEmpty);
  });

  for (final scene in scenes) {
    testWidgets('${scene.id} does not flash', (tester) async {
      await tester.runAsync(() async {
        final program = await ShaderLibrary().load(scene);
        for (final rate in [5.0, 9.0]) {
          final renderer = SceneRenderer(scene, program, seed: 0.37);
          final inputs = VisualInputs()..sensitivity = 1.5, analyzer = AudioAnalyzer(), random = math.Random(1);
          final history = <List<double>>[];
          for (var f = 0; f < 4 * fps; f++) {
            analyzer.add(bursts(f * 1600, 1600, rate, random));
            inputs
              ..advance(analyzer.frame, 1 / fps, reducedMotion: false)
              ..upload({scene.history});
            renderer.render(
              inputs,
              palettes[5], // Moonlight, the brightest.
              const Look(detail: 0.5, glow: 0.9, variant: 0.6),
              const ui.Size(width * 1.0, height * 1.0),
              1 / fps,
            );
            // The first second is automatic gain finding its level.
            if (f >= fps) history.add(blocks((await renderer.image!.toByteData())!));
          }
          final count = history.first.length;
          var flashing = 0;
          for (var b = 0; b < count; b++) {
            // Three flashes are six turns.
            if (mostInOneSecond(turns([for (final h in history) h[b]])) > 6) flashing++;
          }
          expect(flashing / count, lessThan(0.25), reason: '$flashing of $count blocks flash at $rate bursts a second');
          renderer.dispose();
          inputs.dispose();
        }
      });
    });
  }
}

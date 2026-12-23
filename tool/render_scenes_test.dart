// Draws scenes to files without a display. Not a test, but `flutter test` is
// what can run the real shaders headless:
//
//   OUT=build/scenes SIZE=640x360 AT=9 flutter test --enable-impeller tool/render_scenes_test.dart
//
// SCENES=a,b picks scenes, PALETTE an index, VARIANT/DETAIL/GLOW a look.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:audio_analysis/audio_analysis.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foorier/src/visuals/palette.dart';
import 'package:foorier/src/visuals/scene.dart';
import 'package:foorier/src/visuals/scene_renderer.dart';
import 'package:foorier/src/visuals/visual_inputs.dart';

void main() {
  final env = Platform.environment;
  final size = env['SIZE']?.split('x').map(double.parse).toList() ?? [640, 360];
  final only = env['SCENES']?.split(','), at = double.parse(env['AT'] ?? '9');
  final out = Directory(env['OUT'] ?? 'build/scenes')..createSync(recursive: true);
  double? number(String key) => env[key] == null ? null : double.parse(env[key]!);

  setUpAll(() async {
    // Without a real font the test framework draws boxes for letters.
    final fonts = Directory('${env['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts');
    final bytes = File('${fonts.path}/Roboto-Medium.ttf').readAsBytesSync();
    await (FontLoader('Roboto')..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  });

  for (final scene in scenes) {
    if (only != null && !only.contains(scene.id)) continue;
    testWidgets(scene.id, (tester) async {
      await tester.runAsync(() async {
        final renderer = SceneRenderer(scene, await ShaderLibrary().load(scene), seed: number('SEED') ?? 0.37);
        final inputs = VisualInputs(), analyzer = AudioAnalyzer(), song = SyntheticSong();
        final palette = palettes[int.parse(env['PALETTE'] ?? '${scenes.indexOf(scene) % palettes.length}')];
        final look = scene.look.copyWith(detail: number('DETAIL'), glow: number('GLOW'), variant: number('VARIANT'));
        const dt = 1 / 60;
        // Only feedback needs the frames before the one we keep.
        final first = scene.feedback ? at - 3 : at;
        for (var t = 0.0; t <= at; t += dt) {
          analyzer.add(song.next(800));
          inputs.advance(analyzer.frame, dt, reducedMotion: false);
          if (t + dt < first) continue;
          inputs.upload({scene.history});
          renderer.render(inputs, palette, look, ui.Size(size[0], size[1]), dt);
        }
        final png = await renderer.image!.toByteData(format: ui.ImageByteFormat.png);
        File('${out.path}/${scene.id}.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    });
  }
}

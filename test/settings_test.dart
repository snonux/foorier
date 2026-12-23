import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:foorier/src/state/settings_store.dart';
import 'package:foorier/src/state/visualizer_state.dart';
import 'package:foorier/src/version.dart';
import 'package:foorier/src/visuals/scene.dart';

void main() {
  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync('foorier'));
  tearDown(() => folder.deleteSync(recursive: true));

  test('settings survive a restart', () async {
    final state = const VisualizerState().copyWith(
      scene: 5,
      palette: 2,
      sensitivity: 1.5,
      auto: AutoMode.shuffle,
      looks: {'mine': const Look(detail: 0.8)},
    );
    await SettingsStore(folder).save(state.toJson());
    final read = VisualizerState.fromJson(SettingsStore(folder).load());
    expect(read.toJson(), state.toJson());
  });

  test('a missing or damaged file gives the defaults', () {
    expect(VisualizerState.fromJson(SettingsStore(folder).load()).scene, 0);
    File('${folder.path}/settings.json').writeAsStringSync('{"scene": ');
    expect(VisualizerState.fromJson(SettingsStore(folder).load()).scene, 0);
    final odd = VisualizerState.fromJson({'scene': 'gone', 'sensitivity': 99, 'auto': 3, 'looks': 'x'});
    expect(odd.scene, 0);
    expect(odd.sensitivity, 3);
    expect(odd.auto, AutoMode.off);
  });

  test('a value of the wrong kind gives the default, whichever it is', () {
    final defaults = VisualizerState.fromJson({}).toJson();
    for (final key in defaults.keys) {
      for (final wrong in <Object?>[null, 5, 'x', true, <Object?>[], <String, Object?>{}]) {
        if (wrong.runtimeType == defaults[key].runtimeType || (wrong is Map && key == 'looks')) continue;
        if (wrong is num && defaults[key] is num) continue;
        if (wrong is bool && defaults[key] is bool) continue;
        expect(VisualizerState.fromJson({key: wrong}).toJson(), defaults, reason: '$key: $wrong');
      }
    }
  });

  test('every scene has its shader and preview in the app', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    for (final scene in scenes) {
      expect(pubspec, contains('- ${scene.asset}\n'));
      expect(File(scene.preview).existsSync(), isTrue, reason: '${scene.preview}: run make previews');
    }
    expect(scenes.map((s) => s.id).toSet(), hasLength(scenes.length));
  });

  test('the version is the same everywhere', () {
    expect(File('pubspec.yaml').readAsStringSync(), contains('\nversion: $appVersion+'));
    expect(File('CHANGELOG.md').readAsStringSync(), contains('## $appVersion'));
  });
}

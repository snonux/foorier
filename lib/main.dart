import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'src/app.dart';
import 'src/audio/audio_engine.dart';
import 'src/audio/sound_source.dart';
import 'src/options.dart';
import 'src/state/providers.dart';
import 'src/state/settings_store.dart';
import 'src/state/visualizer_state.dart';
import 'src/state/window.dart';
import 'src/visuals/scene.dart';
import 'src/visuals/visualizer_view.dart';

Future<void> main(List<String> args) async {
  final options = Options.parse(args);
  if (options.help) {
    stdout.writeln(Options.usage);
    await stdout.flush();
    exit(0);
  }
  WidgetsFlutterBinding.ensureInitialized();
  final store = await SettingsStore.open();
  final container = ProviderContainer(
    overrides: [
      settingsStoreProvider.overrideWithValue(store),
      audioEngineProvider.overrideWithValue(AudioEngine(target: options.target)),
      windowProvider.overrideWithValue(AppWindow()),
    ],
  );
  _start(container, options, firstStart: store.load().isEmpty);
  runApp(UncontrolledProviderScope(container: container, child: const FoorierApp()));
}

void _start(ProviderContainer container, Options options, {required bool firstStart}) {
  final controller = container.read(visualizerProvider.notifier);
  container.read(windowProvider).listen(onFullscreenChanged: controller.fullscreenChanged);
  if (Platform.isAndroid) {
    unawaited(SystemChrome.setPreferredOrientations(const []));
  }
  if (options.scene != null) controller.showScene(sceneIndexOf(options.scene), announce: false);
  if (options.fullscreen || container.read(visualizerProvider).fullscreen) controller.setFullscreen(true);

  if (options.demo) {
    unawaited(container.read(audioEngineProvider).start(SoundSource.demo));
  } else if (Platform.isAndroid && firstStart) {
    controller.open(Panel.welcome);
  } else {
    unawaited(container.read(audioEngineProvider).start(container.read(visualizerProvider).source));
  }
  // Compile the other scenes once the first one is up.
  final shaders = container.read(shaderLibraryProvider);
  unawaited(shaders.load(container.read(visualizerProvider).currentScene).then((_) => shaders.loadAll()));
  if (options.probe) _probe(container);
  if (options.tour case final seconds?) _tour(container, seconds);
}

void _tour(ProviderContainer container, int seconds) {
  final controller = container.read(visualizerProvider.notifier);
  Timer.periodic(Duration(seconds: seconds), (_) {
    final at = container.read(visualizerProvider).scene;
    at + 1 < scenes.length ? controller.showScene(at + 1, announce: false) : unawaited(controller.quit());
  });
}

void _probe(ProviderContainer container) {
  // Time spent in Dart and in the raster thread, averaged over each second.
  var build = 0, raster = 0, count = 0;
  WidgetsBinding.instance.addTimingsCallback((timings) {
    for (final t in timings) {
      build += t.buildDuration.inMicroseconds;
      raster += t.rasterDuration.inMicroseconds;
      count++;
    }
  });
  String average(int sum) => (count == 0 ? 0 : sum / count / 1000).toStringAsFixed(1);
  final engine = container.read(audioEngineProvider);
  Timer.periodic(const Duration(seconds: 1), (_) {
    final f = engine.frame;
    var loudest = 0;
    for (var i = 1; i < f.bands.length; i++) {
      if (f.bands[i] > f.bands[loudest]) loudest = i;
    }
    stdout.writeln(
      'probe scene=${container.read(visualizerProvider).currentScene.id} size=${renderStats.size} fps=${renderStats.fps.toStringAsFixed(1)} '
      'dart=${average(build)}ms raster=${average(raster)}ms scale=${renderStats.scale.toStringAsFixed(2)} level=${f.level.toStringAsFixed(2)} band=$loudest '
      'silent=${f.silentFor.toStringAsFixed(1)} device="${engine.device.value}" problem="${engine.problem.value}"',
    );
    build = raster = count = 0;
  });
}

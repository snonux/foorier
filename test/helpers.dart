import 'package:audio_capture/audio_capture.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foorier/src/app.dart';
import 'package:foorier/src/audio/audio_engine.dart';
import 'package:foorier/src/state/providers.dart';
import 'package:foorier/src/state/settings_store.dart';
import 'package:foorier/src/state/window.dart';

/// Records what the app asks for instead of doing it.
class FakeWindow extends AppWindow {
  bool? fullscreen;
  bool quitted = false;

  @override
  Future<void> setFullscreen(bool full) async => fullscreen = full;
  @override
  Future<void> setKeepAwake(bool awake) async {}
  @override
  Future<void> quit() async => quitted = true;
}

/// Remembers in memory what was saved, for tests of when that happens.
class RecordingStore extends SettingsStore {
  RecordingStore() : super.inMemory();

  final List<Map<String, Object?>> saved = [];

  @override
  Future<void> save(Map<String, Object?> json) async => saved.add(json);
}

class FakeCapture extends AudioCapture {
  final List<CaptureSource> started = [];
  CaptureException? refusal;

  /// Set to keep Android's questions open until it completes.
  Future<void>? questions;

  @override
  Stream<CaptureEvent> get events => const Stream.empty();
  @override
  Future<void> start(CaptureSource source, {String? target}) async {
    started.add(source);
    await questions;
    if (refusal != null) throw refusal!;
  }

  @override
  Future<void> stop() async {}
}

class TestApp {
  TestApp() {
    addTearDown(container.dispose);
  }

  final window = FakeWindow();
  final capture = FakeCapture();
  final store = RecordingStore();
  late final engine = AudioEngine(capture: capture);
  late final container = ProviderContainer(
    overrides: [
      settingsStoreProvider.overrideWithValue(store),
      audioEngineProvider.overrideWithValue(engine),
      windowProvider.overrideWithValue(window),
    ],
  );

  late final Widget widget = UncontrolledProviderScope(container: container, child: const FoorierApp());
}

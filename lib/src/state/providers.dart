import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../audio/audio_engine.dart';
import '../visuals/scene_renderer.dart';
import 'settings_store.dart';
import 'visualizer_controller.dart';
import 'visualizer_state.dart';
import 'window.dart';

/// main() provides these; tests put in their own.
final settingsStoreProvider = Provider<SettingsStore>((ref) => throw UnimplementedError());
final audioEngineProvider = Provider<AudioEngine>((ref) => throw UnimplementedError());
final windowProvider = Provider<AppWindow>((ref) => throw UnimplementedError());

final shaderLibraryProvider = Provider<ShaderLibrary>((ref) => ShaderLibrary());

final visualizerProvider = NotifierProvider<VisualizerController, VisualizerState>(VisualizerController.new);

/// The short label shown after a change. The number makes the same text twice
/// in a row two notices.
class Notice {
  const Notice(this.text, this.number);

  final String text;
  final int number;
}

class NoticeController extends Notifier<Notice?> {
  int _count = 0;

  @override
  Notice? build() => null;

  void show(String text) => state = Notice(text, ++_count);
}

final noticeProvider = NotifierProvider<NoticeController, Notice?>(NoticeController.new);

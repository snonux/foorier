import 'dart:async';
import 'dart:math' as math;

import 'package:audio_analysis/audio_analysis.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../audio/sound_source.dart';
import '../visuals/palette.dart';
import '../visuals/scene.dart';
import 'providers.dart';
import 'visualizer_state.dart';

/// Everything a key, a swipe or a menu entry can do.
class VisualizerController extends Notifier<VisualizerState> {
  /// Choices of the time between automatic changes, in seconds.
  static const autoChoices = [10, 20, 30, 60, 120, 300];

  math.Random random = math.Random();
  Timer? _saving;
  double _sceneAge = 0;
  int _lastBeat = 0;
  int _sectionStart = 0;

  @override
  VisualizerState build() {
    // Whoever ends the app calls saveNow() first; see home_screen.dart.
    ref.onDispose(() => _saving?.cancel());
    return VisualizerState.fromJson(ref.read(settingsStoreProvider).load());
  }

  void _say(String text) => ref.read(noticeProvider.notifier).show(text);

  /// Shows another picture. That ends a freeze: the label would otherwise name a
  /// scene or colours that are not on screen.
  void _show(VisualizerState next) => _set(next.copyWith(frozen: false));

  void _set(VisualizerState next) {
    state = next;
    _saving?.cancel();
    _saving = Timer(const Duration(milliseconds: 600), saveNow);
  }

  Future<void> saveNow() {
    _saving?.cancel();
    return ref.read(settingsStoreProvider).save(state.toJson());
  }

  // Scenes

  void showScene(int index, {bool announce = true}) {
    final next = index % scenes.length;
    _sceneAge = 0;
    _show(state.copyWith(scene: next, turn: state.turn + 1));
    if (announce) _say(scenes[next].name);
  }

  void nextScene() => showScene(state.scene + 1);
  void previousScene() => showScene(state.scene - 1);
  void firstScene() => showScene(0);
  void lastScene() => showScene(scenes.length - 1);

  /// Jumps between the classics and the sceneries.
  void otherGroup() => showScene(scenes.indexWhere((s) => s.group != state.currentScene.group));

  // Colours and looks

  void nextPalette([int step = 1]) {
    final next = (state.palette + step) % palettes.length;
    _show(state.copyWith(palette: next));
    _say(palettes[next].name);
  }

  void setLook(Look look) => _show(state.copyWith(looks: {...state.looks, state.currentScene.id: look}));

  void changeSensitivity(int steps) {
    // Equal steps to the eye: each is a fifth more or less.
    final next = (state.sensitivity * math.pow(1.2, steps)).clamp(0.25, 3.0).toDouble();
    // Land exactly on 100% when passing it.
    final snapped = (next - 1).abs() < 0.05 ? 1.0 : next;
    _set(state.copyWith(sensitivity: snapped));
    _say('Sensitivity ${(snapped * 100).round()}%');
  }

  // Random

  /// A random scene, palette and look. The ranges stay away from the extremes,
  /// where some looks are nearly black or a blur. Sound source, sensitivity,
  /// full screen and reduced motion are never touched.
  void surprise({bool announce = true}) {
    final before = state.mix;
    var scene = random.nextInt(scenes.length - 1);
    if (scene >= state.scene) scene++; // Never the same scene again.
    double within(double low, double high) => low + random.nextDouble() * (high - low);
    final look = Look(detail: within(0.1, 0.95), glow: within(0.25, 0.9), variant: within(0, 1));
    _apply(Mix(scene, random.nextInt(palettes.length), look), [...state.history, before]);
    if (announce) _say('${scenes[scene].name} · ${palettes[state.palette].name}');
  }

  void undo() {
    if (state.history.isEmpty) return _say('Nothing to undo');
    final history = [...state.history], mix = history.removeLast();
    _apply(mix, history);
    _say('Back to ${scenes[mix.scene].name}');
  }

  void _apply(Mix mix, List<Mix> history) {
    _sceneAge = 0;
    _show(
      state.copyWith(
        scene: mix.scene,
        palette: mix.palette,
        looks: {...state.looks, scenes[mix.scene].id: mix.look},
        // Twenty steps back is plenty.
        history: history.length > 20 ? history.sublist(history.length - 20) : history,
        turn: state.turn + 1,
      ),
    );
  }

  // Automatic changes

  void toggleAuto(AutoMode mode) {
    final next = state.auto == mode ? AutoMode.off : mode;
    _sceneAge = 0;
    _set(state.copyWith(auto: next));
    _say(switch (next) {
      AutoMode.off => 'Staying on this scene',
      AutoMode.rotate => 'Changing scenes every ${state.autoSeconds} s',
      AutoMode.shuffle => 'Shuffling everything every ${state.autoSeconds} s',
    });
  }

  void changeAutoSeconds(int step) {
    final at = autoChoices.indexWhere((s) => s >= state.autoSeconds);
    final next = autoChoices[((at < 0 ? 0 : at) + step).clamp(0, autoChoices.length - 1)];
    _set(state.copyWith(autoSeconds: next));
  }

  /// Called once a drawn frame. Changes scenes on a beat, or after four more
  /// seconds if the music has none.
  void onFrame(AudioFrame frame, double dt) {
    if (state.frozen || state.panel != Panel.none) return;
    _sceneAge += dt;
    final beat = frame.beatNumber != _lastBeat;
    _lastBeat = frame.beatNumber;
    final overdue = _sceneAge - state.autoSeconds;
    if (state.auto != AutoMode.off && overdue > 0 && (beat || overdue > 4)) {
      state.auto == AutoMode.shuffle ? surprise(announce: false) : showScene(state.scene + 1, announce: false);
      return;
    }
    _newWorldOnNewPart(frame, beat);
  }

  /// 64 beats are 16 bars, the usual length of a part of a song.
  void _newWorldOnNewPart(AudioFrame frame, bool beat) {
    if (_sceneAge < 1) _sectionStart = frame.beatClock.floor();
    if (!state.currentScene.newWorlds || !beat || frame.beatClock - _sectionStart < 64) return;
    _sectionStart = frame.beatClock.floor();
    state = state.copyWith(turn: state.turn + 1);
  }

  // The rest

  void cycleSource([int step = 1]) =>
      unawaited(setSource(SoundSource.values[(state.source.index + step) % SoundSource.values.length]));

  /// Done once the system has asked whatever it asks for this source.
  Future<void> setSource(SoundSource source) {
    _set(state.copyWith(source: source));
    _say(source.label);
    return ref.read(audioEngineProvider).start(source);
  }

  void toggleFrozen() {
    _set(state.copyWith(frozen: !state.frozen));
    _say(state.frozen ? 'Frozen' : 'Moving again');
  }

  void toggleReducedMotion() {
    _set(state.copyWith(reducedMotion: !state.reducedMotion));
    _say(state.reducedMotion ? 'Reduced motion on' : 'Reduced motion off');
  }

  void toggleFullscreen() => setFullscreen(!state.fullscreen);

  void setFullscreen(bool full) {
    _set(state.copyWith(fullscreen: full));
    unawaited(ref.read(windowProvider).setFullscreen(full));
  }

  /// The window manager did it; only take note.
  void fullscreenChanged(bool full) => _set(state.copyWith(fullscreen: full));

  void open(Panel panel) => state = state.copyWith(panel: state.panel == panel ? Panel.none : panel);
  void closePanel() => state = state.copyWith(panel: Panel.none);

  /// Esc: closes what is open, then leaves full screen.
  void back() {
    if (state.panel != Panel.none) {
      closePanel();
    } else if (state.fullscreen) {
      setFullscreen(false);
    }
  }

  Future<void> quit() async {
    await saveNow();
    await ref.read(windowProvider).quit();
  }
}

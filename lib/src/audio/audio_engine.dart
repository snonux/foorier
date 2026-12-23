import 'dart:async';

import 'package:audio_analysis/audio_analysis.dart';
import 'package:audio_capture/audio_capture.dart';
import 'package:flutter/foundation.dart';

import 'sound_source.dart';

/// Runs the capture and the analysis, and says in words how that is going.
class AudioEngine {
  AudioEngine({AudioCapture? capture, this.target}) : _capture = capture ?? AudioCapture();

  final AudioCapture _capture;

  /// One PipeWire node to listen to instead of the default output (Linux).
  final String? target;

  final AudioAnalyzer _analyzer = AudioAnalyzer();
  AudioFrame get frame => _analyzer.frame;

  /// The device really heard, once known.
  final ValueNotifier<String?> device = ValueNotifier(null);

  /// Something the user should know: a refused permission, a lost capture, the
  /// microphone where an output was asked for.
  final ValueNotifier<String?> problem = ValueNotifier(null);

  StreamSubscription<CaptureEvent>? _events;
  SyntheticSong? _song;
  double _sinceSound = 0;
  double _songOwed = 0;
  int _request = 0;
  SoundSource? _wanted;

  /// True while Android shows its questions. They cover the app, which must not
  /// be taken for the user leaving it.
  bool get starting => _starting;
  bool _starting = false;
  bool _running = false;
  bool get running => _running;

  Future<void> start(SoundSource source) async {
    final request = ++_request;
    _wanted = source;
    problem.value = null;
    device.value = null;
    _song = source == SoundSource.demo ? SyntheticSong() : null;
    if (source == SoundSource.demo) {
      _starting = false; // Of an earlier start, which no longer counts.
      _running = true;
      await _capture.release();
      return;
    }
    _events ??= _capture.events.listen(_onEvent, onError: (Object e) => problem.value = 'Sound capture failed: $e');
    _starting = true;
    try {
      await _capture.start(
        source == SoundSource.microphone ? CaptureSource.microphone : CaptureSource.system,
        target: source == SoundSource.system ? target : null,
      );
      if (request == _request) _running = true;
    } on CaptureException catch (e) {
      if (request == _request) {
        _running = false;
        problem.value = _explain(e, source);
      }
    } finally {
      if (request == _request) _starting = false;
    }
  }

  static String _explain(CaptureException e, SoundSource source) => switch (e.code) {
    'denied' => '${e.message}. Press s or open the menu to choose another source.',
    'unsupported' => '${e.message}. Choose the microphone instead.',
    _ => '${source.label} is not available: ${e.message}',
  };

  /// Pauses: on Android the consent is kept for coming back.
  Future<void> stop() async {
    _request++;
    _starting = _running = false;
    await _capture.stop();
  }

  void _onEvent(CaptureEvent event) {
    switch (event) {
      case CapturedAudio(:final samples):
        // Sound still under way from the source before the last change.
        if (_song != null) return;
        _sinceSound = 0;
        _analyzer.add(samples);
      case CaptureConnected(device: final name, :final isOutput):
        device.value = name;
        final surprise = _wanted == SoundSource.system && !isOutput;
        problem.value = surprise ? 'Listening to $name, not to what is playing' : null;
      case CaptureEnded(:final reason):
        _running = false;
        problem.value = '$reason. Press s or open the menu to choose a source.';
    }
  }

  /// Call once a frame with the time since the last one.
  void advance(double dt) {
    final song = _song;
    if (song != null) {
      // After a pause, go on from here rather than catch up.
      _songOwed += dt.clamp(0.0, 0.1) * AudioCapture.sampleRate;
      final frames = _songOwed.floor();
      _songOwed -= frames;
      _analyzer.add(song.next(frames));
      return;
    }
    // An idle output sends nothing at all, which has to look like silence.
    _sinceSound += dt;
    if (_sinceSound > 0.15) _analyzer.addSilence(dt);
  }

  void dispose() {
    unawaited(_events?.cancel());
    unawaited(_capture.stop());
    device.dispose();
    problem.dispose();
  }
}

import 'dart:async';
import 'dart:typed_data';

import 'package:audio_analysis/audio_analysis.dart';
import 'package:audio_capture/audio_capture.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foorier/src/audio/audio_engine.dart';
import 'package:foorier/src/audio/sound_source.dart';

import 'helpers.dart';

void main() {
  late FakeCapture capture;
  late AudioEngine engine;
  setUp(() => engine = AudioEngine(capture: capture = FakeCapture()));

  void play(double seconds) => capture.reports.add(CapturedAudio(SyntheticSong().next((48000 * seconds).round())));

  test('captured sound reaches the picture', () async {
    await engine.start(SoundSource.system);
    expect(engine.running, true);
    play(1);
    expect(engine.frame.level, greaterThan(0.3));
    expect(engine.problem.value, null);
  });

  test('no sound at all looks like silence', () async {
    await engine.start(SoundSource.system);
    play(1);
    for (var i = 0; i < 180; i++) {
      engine.advance(1 / 60);
    }
    expect(engine.frame.silentFor, greaterThan(2));
    expect(engine.frame.level, lessThan(0.05));
  });

  test('sound that keeps coming is not mixed with silence', () async {
    await engine.start(SoundSource.system);
    for (var i = 0; i < 60; i++) {
      play(1 / 60);
      engine.advance(1 / 60);
    }
    expect(engine.frame.silentFor, 0);
  });

  test('a microphone where the output was asked for is pointed out', () async {
    await engine.start(SoundSource.system);
    capture.reports.add(const CaptureConnected('Webcam', isOutput: false));
    expect(engine.device.value, 'Webcam');
    expect(engine.problem.value, contains('Webcam'));
    capture.reports.add(const CaptureConnected('Speaker', isOutput: true));
    expect(engine.device.value, 'Speaker');
    expect(engine.problem.value, null);
  });

  test('a microphone that was asked for is no problem', () async {
    await engine.start(SoundSource.microphone);
    capture.reports.add(const CaptureConnected('Webcam', isOutput: false));
    expect(engine.problem.value, null);
  });

  test('a capture that ends is explained, and can be started again', () async {
    await engine.start(SoundSource.system);
    capture.reports.add(const CaptureEnded('Capture was stopped'));
    expect(engine.running, false);
    expect(engine.problem.value, startsWith('Capture was stopped'));
    await engine.start(SoundSource.system);
    expect(engine.running, true);
    expect(engine.problem.value, null);
  });

  test('each refusal is explained in words', () async {
    for (final (code, words) in [
      ('denied', 'choose another source'),
      ('unsupported', 'microphone'),
      ('failed', 'why'),
    ]) {
      capture.refusal = CaptureException(code, 'why');
      await engine.start(SoundSource.system);
      expect(engine.running, false);
      expect(engine.starting, false);
      expect(engine.problem.value, contains(words));
    }
  });

  test('the demo gives the capture back and plays alone', () async {
    await engine.start(SoundSource.system);
    await engine.start(SoundSource.demo);
    expect(capture.released, 1);
    final silent = AudioAnalyzer().frame.level;
    capture.reports.add(CapturedAudio(Float32List(96000)..fillRange(0, 96000, 0.9)));
    expect(engine.frame.level, silent, reason: 'late sound of the old source');
    for (var i = 0; i < 60; i++) {
      engine.advance(1 / 60);
    }
    expect(engine.frame.level, greaterThan(0.3));
  });

  test('out of sight it only pauses, so that Android need not ask again', () async {
    await engine.start(SoundSource.system);
    await engine.stop();
    expect(engine.running, false);
    expect((capture.stopped, capture.released), (1, 0));
  });

  test('a start that is overtaken is over', () async {
    final answer = Completer<void>();
    capture.questions = answer.future;
    final first = engine.start(SoundSource.microphone);
    expect(engine.starting, true);
    await engine.start(SoundSource.demo);
    expect(engine.starting, false);
    answer.complete();
    await first;
    expect((engine.starting, engine.running), (false, true));
  });

  test('stopping while a start waits leaves nothing running', () async {
    final answer = Completer<void>();
    capture.questions = answer.future;
    final first = engine.start(SoundSource.microphone);
    await engine.stop();
    answer.complete();
    await first;
    expect((engine.starting, engine.running), (false, false));
  });
}

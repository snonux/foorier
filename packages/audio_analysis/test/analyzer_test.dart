import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audio_analysis/audio_analysis.dart';
import 'package:test/test.dart';

Float32List sine(double hz, double seconds, {double amplitude = 0.5, double right = 1}) {
  final n = (seconds * 48000).round();
  final out = Float32List(n * 2);
  for (var i = 0; i < n; i++) {
    final v = amplitude * math.sin(2 * math.pi * hz * i / 48000);
    out[2 * i] = v;
    out[2 * i + 1] = v * right;
  }
  return out;
}

int loudest(List<double> values) {
  var best = 0;
  for (var i = 1; i < values.length; i++) {
    if (values[i] > values[best]) best = i;
  }
  return best;
}

int bandOf(double hz) =>
    (math.log(hz / AudioAnalyzer.lowHz) / math.log(AudioAnalyzer.highHz / AudioAnalyzer.lowHz) * bandCount).floor();

void main() {
  test('the FFT finds a sine and its amplitude', () {
    final fft = Fft(1024);
    final ring = Float32List.fromList([for (var i = 0; i < 1024; i++) 0.5 * math.sin(2 * math.pi * 32 * i / 1024)]);
    fft.run(ring, 0);
    expect(loudest(fft.magnitudes), 32);
    expect(fft.magnitudes[32], closeTo(0.5, 0.01));
  });

  test('the FFT agrees with the plain sum it stands for', () {
    const size = 64, head = 17;
    final random = math.Random(3),
        ring = Float32List.fromList([for (var i = 0; i < size; i++) random.nextDouble() - 0.5]);
    final fft = Fft(size)..run(ring, head);
    for (var k = 0; k < size ~/ 2; k++) {
      var re = 0.0, im = 0.0;
      for (var i = 0; i < size; i++) {
        final v = ring[(head + i) % size] * (0.5 - 0.5 * math.cos(2 * math.pi * i / size));
        re += v * math.cos(2 * math.pi * k * i / size);
        im -= v * math.sin(2 * math.pi * k * i / size);
      }
      expect(fft.magnitudes[k], closeTo(math.sqrt(re * re + im * im) * 4 / size, 1e-9), reason: 'bin $k');
    }
  });

  test('a sine sweep moves through the bands from low to high', () {
    for (final hz in [60.0, 110.0, 220.0, 440.0, 1000.0, 3000.0, 9000.0]) {
      final a = AudioAnalyzer()..add(sine(hz, 0.6));
      expect(loudest(a.frame.bands), closeTo(bandOf(hz), 2), reason: '$hz Hz');
    }
  });

  test('automatic gain brings quiet and loud music to a similar height', () {
    double top(double amplitude) {
      final a = AudioAnalyzer()..add(sine(440, 8, amplitude: amplitude));
      return a.frame.bands.reduce(math.max);
    }

    expect(top(0.02), greaterThan(0.7));
    expect(top(0.9), greaterThan(0.7));
  });

  test('silence stays dark, is timed, and does not raise the gain', () {
    final a = AudioAnalyzer()..add(Float32List(48000 * 4));
    expect(a.frame.bands.reduce(math.max), 0);
    expect(a.frame.silentFor, closeTo(2, 0.05));
    expect(a.frame.beatNumber, 0);
    a.add(sine(440, 0.2));
    expect(a.frame.silentFor, 0);
  });

  test('bars fall to nothing after the music stops', () {
    final a = AudioAnalyzer()..add(sine(440, 1));
    a.addSilence(0.08);
    for (var i = 0; i < 25; i++) {
      a.addSilence(0.08);
    }
    expect(a.frame.bands.reduce(math.max), lessThan(0.02));
  });

  test('channels are measured apart', () {
    final a = AudioAnalyzer()..add(sine(440, 1, right: 0));
    expect(a.frame.levelLeft, greaterThan(0.7));
    expect(a.frame.levelRight, 0);
  });

  test('an A lights up the A on the chroma wheel', () {
    final a = AudioAnalyzer()..add(sine(440, 1));
    expect(loudest(a.frame.chroma), 9);
    expect(a.frame.chroma[9], greaterThan(0.8));
  });

  test('levels are relative to the song: steady music reads about 1', () {
    final a = AudioAnalyzer()..add(SyntheticSong().next(48000 * 10));
    expect(a.frame.midSlow, closeTo(1, 0.4));
    expect(a.frame.bassSlow, closeTo(1, 0.4));
  });

  test('chunk sizes make no difference', () {
    final song = SyntheticSong().next(48000);
    final whole = AudioAnalyzer()..add(song);
    final parts = AudioAnalyzer();
    for (var i = 0; i < song.length; i += 314) {
      parts.add(Float32List.sublistView(song, i, math.min(i + 314, song.length)));
    }
    expect(parts.frame.bands, whole.frame.bands);
  });

  for (final tempo in [90.0, 120.0, 140.0]) {
    test('tempo and beats at $tempo', () {
      final a = AudioAnalyzer(), song = SyntheticSong(tempo: tempo);
      a.add(song.next(48000 * 12));
      expect(a.frame.tempo, closeTo(tempo, 3));
      expect(a.frame.beatNumber, greaterThan(12 * tempo / 60 * 0.7));
    });
  }

  test('the beat clock stays on the beat, so that dancers keep time', () {
    // Kicks at 120 a minute that begin off the clock's own whole beats.
    final a = AudioAnalyzer()..add(Float32List(2 * 10000));
    final song = SyntheticSong();
    final off = <double>[];
    var beats = 0;
    for (var i = 0; i < 48000 * 30 ~/ 480; i++) {
      a.add(song.next(480));
      if (a.frame.beatNumber == beats) continue;
      beats = a.frame.beatNumber;
      if (i > 48000 * 15 ~/ 480) off.add((a.frame.beatClock - a.frame.beatClock.round()).abs());
    }
    expect(off.length, greaterThan(20));
    expect(off.reduce((x, y) => x + y) / off.length, lessThan(0.08));
  });

  test('a steady tone stands still on the oscilloscope', () {
    final a = AudioAnalyzer(), tone = sine(217, 2);
    a.add(Float32List.sublistView(tone, 0, 96000));
    final before = [...a.frame.left];
    // Three hops on, where the tone is at another point of its cycle.
    a.add(Float32List.sublistView(tone, 96000, 96000 + 3 * 2 * AudioAnalyzer.hop));
    for (var i = 0; i < waveCount; i += 16) {
      expect(a.frame.left[i], closeTo(before[i], 0.1));
    }
  });

  test('bars fall over a moment, neither at once nor for ever', () {
    final a = AudioAnalyzer()..add(sine(440, 4));
    final bar = bandOf(440), full = a.frame.bands[bar];
    expect(full, greaterThan(0.7));
    a.add(Float32List(2 * 4800)); // 0.1 s
    expect(a.frame.bands[bar], greaterThan(full * 0.9));
    a.add(Float32List(2 * 48000)); // 1.1 s
    expect(a.frame.bands[bar], lessThan(0.05));
  });

  test('a click does not throw a bar as high as a note does', () {
    final a = AudioAnalyzer(), tone = sine(3000, 4), bar = bandOf(3000);
    a.add(tone);
    final note = a.frame.bands[bar];
    a
      ..add(Float32List(2 * 48000 * 2))
      ..add(Float32List.sublistView(tone, 0, 2 * AudioAnalyzer.hop))
      ..add(Float32List(2 * AudioAnalyzer.hop));
    expect(a.frame.bands[bar], inInclusiveRange(0.1 * note, 0.5 * note));
  });

  test('a long note that fades is one beat', () {
    final beats = BeatTracker(100);
    for (var i = 0; i < 300; i++) {
      beats.add(0);
    }
    for (var i = 0; i < 200; i++) {
      beats.add(1 - i / 200);
    }
    expect(beats.beatNumber, 1);
  });

  test('the needle takes a tenth of a second for two thirds of the way', () {
    final a = AudioAnalyzer(), tone = sine(440, 2);
    a.add(Float32List.sublistView(tone, 0, 2 * 4800));
    final early = a.frame.levelLeft;
    a.add(Float32List.sublistView(tone, 2 * 4800));
    expect(early / a.frame.levelLeft, closeTo(0.63, 0.06));
  });

  for (final odd in [double.nan, double.infinity, -1e30]) {
    test('one sample of $odd is forgotten within seconds', () {
      final a = AudioAnalyzer(), song = SyntheticSong(), untouched = AudioAnalyzer();
      a.add(song.next(48000));
      a.add(song.next(512)..[100] = odd);
      final rest = song.next(48000 * 10);
      a.add(rest);
      untouched.add(rest);
      final f = a.frame;
      for (final v in [...f.bands, ...f.peaks, ...f.left, f.level, f.bass, f.midSlow, f.pulse, f.beatClock]) {
        expect(v.isFinite, isTrue);
      }
      expect(f.midSlow, closeTo(untouched.frame.midSlow, 0.3));
      expect(f.bands.reduce(math.max), greaterThan(0.2));
      expect(f.beatNumber, greaterThan(12));
    });
  }

  test('the pulse never fires more than twice and a half a second', () {
    // 10 clicks a second, far faster than the limit.
    final a = AudioAnalyzer(), clicks = Float32List(48000 * 2 * 10);
    for (var i = 0; i < 100; i++) {
      for (var k = 0; k < 400; k++) {
        clicks[(i * 4800 + k) * 2] = clicks[(i * 4800 + k) * 2 + 1] = k.isEven ? 0.9 : -0.9;
      }
    }
    a.add(clicks);
    expect(a.frame.beatNumber, lessThanOrEqualTo(25));
  });
}

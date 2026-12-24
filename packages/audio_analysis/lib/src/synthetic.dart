import 'dart:math' as math;
import 'dart:typed_data';

/// A little made-up song: kick, snare, hi-hat, bass line, chords and a lead.
/// It drives the tests, the gallery's still pictures and the demo source, so
/// none of them need a recording with someone else's rights on it.
class SyntheticSong {
  SyntheticSong({this.sampleRate = 48000, this.tempo = 120});

  final int sampleRate;
  final double tempo;
  int _sample = 0;
  final math.Random _noise = math.Random(7);

  static const _chords = [
    [57, 60, 64],
    [53, 57, 60],
    [48, 52, 55],
    [55, 59, 62],
  ];
  static const _lead = [76, 72, 74, 69, 72, 76, 79, 74, 76, 81, 79, 76, 74, 72, 71, 67];

  static final Float64List _pitches = Float64List.fromList([
    for (var note = 0; note < 128; note++) 440 * math.pow(2, (note - 69) / 12).toDouble(),
  ]);
  static double _hz(int note) => _pitches[note];

  /// The next [frames] stereo samples, interleaved.
  Float32List next(int frames) {
    final out = Float32List(frames * 2);
    for (var i = 0; i < frames; i++) {
      final t = _sample++ / sampleRate;
      final beat = t * tempo / 60, inBeat = beat % 1, seconds = inBeat * 60 / tempo;
      final chord = _chords[(beat ~/ 4) % 4];
      final kick =
          math.sin(2 * math.pi * (48 * seconds + 9 * (1 - math.exp(-seconds * 28)))) * math.exp(-seconds * 9) * 0.6;
      final hiss = _noise.nextDouble() * 2 - 1;
      final snare = beat.floor().isOdd ? hiss * math.exp(-seconds * 18) * 0.22 : 0.0;
      final hat = hiss * math.exp(-((beat * 2) % 1) * 14) * 0.07;
      final bass = _bass(_hz(chord[0] - 24) * t) * 0.16 * (0.4 + 0.6 * inBeat);
      // The chords are wide: each side has its own phase.
      var pad = 0.0, padRight = 0.0;
      for (final n in chord) {
        pad += math.sin(2 * math.pi * _hz(n) * t) * 0.07;
        padRight += math.sin(2 * math.pi * _hz(n) * t + n) * 0.07;
      }
      final step = (beat * 2).floor(), noteTime = (beat * 2) % 1;
      final lead = math.sin(2 * math.pi * _hz(_lead[step % 16]) * t) * math.exp(-noteTime * 3) * 0.15;
      final pan = 0.5 + 0.4 * math.sin(t * 0.7);
      out[2 * i] = kick + snare + hat * 0.6 + bass + pad + lead * pan;
      out[2 * i + 1] = kick + snare + hat + bass + padRight + lead * (1 - pan);
    }
    return out;
  }

  /// Four overtones: rich enough for the spectrum, without a sawtooth's jumps.
  static double _bass(double cycles) {
    var sum = 0.0;
    for (var n = 1; n <= 4; n++) {
      sum += math.sin(2 * math.pi * cycles * n) / n;
    }
    return sum;
  }
}

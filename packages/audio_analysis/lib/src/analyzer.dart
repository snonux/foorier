import 'dart:math' as math;
import 'dart:typed_data';

import 'audio_frame.dart';
import 'beat_tracker.dart';
import 'fft.dart';

/// Feeds on interleaved stereo PCM and keeps [frame] up to date.
///
/// Works in fixed hops of [hop] samples whatever the chunk sizes, so the result
/// does not depend on how the platform delivers sound or how fast we draw.
class AudioAnalyzer {
  AudioAnalyzer({this.sampleRate = 48000}) {
    _planBands();
  }

  final int sampleRate;
  static const int hop = 512;

  /// The spectrum covered: the range where music has its energy.
  static const double lowHz = 40, highHz = 14000;

  /// Below this a chunk counts as silence (about -66 dB).
  static const double _silence = 0.0005;

  final AudioFrame frame = AudioFrame();

  // Two transforms, as cava does it: a long one for the bass, where notes are
  // close together, and a short one for the rest, which then reacts quicker.
  final Fft _long = Fft(4096), _short = Fft(1024);
  static const double _splitHz = 500;

  final Float32List _mono = Float32List(4096), _left = Float32List(4096), _right = Float32List(4096);
  int _head = 0, _pending = 0;

  final Float64List _edges = Float64List(bandCount + 1);
  final Float64List _raw = Float64List(bandCount), _memory = Float64List(bandCount);
  final Float64List _fall = Float64List(bandCount), _last = Float64List(bandCount);
  final Float64List _peakSpeed = Float64List(bandCount), _notes = Float64List(12);
  final Float64List _average = Float64List(3);

  double _gain = 1, _waveGain = 1;
  bool _settling = true;
  late final BeatTracker _beats = BeatTracker(sampleRate / hop);

  void _planBands() {
    for (var i = 0; i <= bandCount; i++) {
      _edges[i] = lowHz * math.pow(highHz / lowHz, i / bandCount);
    }
  }

  /// Adds interleaved left/right samples in -1..1.
  void add(Float32List stereo) {
    for (var i = 0; i + 1 < stereo.length; i += 2) {
      final l = _sane(stereo[i]), r = _sane(stereo[i + 1]);
      _left[_head] = l;
      _right[_head] = r;
      _mono[_head] = (l + r) * 0.5;
      _head = (_head + 1) % _mono.length;
      if (++_pending == hop) {
        _pending = 0;
        _analyseHop();
      }
    }
  }

  /// Players can send anything, NaN too, and the averages kept here would never
  /// get rid of it. Beyond full scale a sound card clips as well.
  static double _sane(double sample) {
    if (sample.isNaN) return 0;
    if (sample > 1) return 1;
    return sample < -1 ? -1 : sample;
  }

  /// Tells the analyzer that [seconds] passed without any sound arriving, so
  /// the picture settles when the source stops sending at all.
  void addSilence(double seconds) {
    final samples = math.min((seconds * sampleRate).round(), _mono.length);
    if (samples > 0) add(Float32List(samples * 2));
  }

  void _analyseHop() {
    const dtHop = hop;
    final dt = dtHop / sampleRate;
    final loud = _levels(dt);
    frame.silentFor = loud > _silence ? 0 : frame.silentFor + dt;
    _long.run(_mono, _head);
    _short.run(_mono, _head);
    _readBands();
    final onset = _onset();
    _smoothBands(dt, loud > _silence);
    _relativeLevels(dt, loud > _silence);
    _chroma(dt);
    _waveform(dt);
    _beats.add(loud > _silence ? onset : 0);
    frame
      ..pulse = _beats.pulse
      ..beatClock = _beats.clock
      ..beatNumber = _beats.beatNumber
      ..tempo = _beats.tempo;
  }

  /// Channel loudness; returns the hop's peak sample.
  double _levels(double dt) {
    var sumL = 0.0, sumR = 0.0, maxL = 0.0, maxR = 0.0;
    for (var i = 1; i <= hop; i++) {
      final at = (_head - i + _mono.length) % _mono.length;
      final l = _left[at], r = _right[at];
      sumL += l * l;
      sumR += r * r;
      maxL = math.max(maxL, l.abs());
      maxR = math.max(maxR, r.abs());
    }
    // A VU needle takes about 300 ms to settle; the peak bars jump up at once
    // and fall over about two seconds.
    final needle = 1 - math.exp(-dt / 0.1);
    frame.levelLeft += (_decibels(math.sqrt(sumL / hop)) - frame.levelLeft) * needle;
    frame.levelRight += (_decibels(math.sqrt(sumR / hop)) - frame.levelRight) * needle;
    frame.level = math.max(frame.levelLeft, frame.levelRight);
    frame.peakLeft = math.max(_decibels(maxL), frame.peakLeft - dt * 0.5);
    frame.peakRight = math.max(_decibels(maxR), frame.peakRight - dt * 0.5);
    return math.max(maxL, maxR);
  }

  /// -48 dB..0 dB as 0..1.
  static double _decibels(double amplitude) {
    if (amplitude < 1e-6) return 0;
    return (1 + 20 * math.log(amplitude) / math.ln10 / 48).clamp(0.0, 1.0);
  }

  void _readBands() {
    for (var b = 0; b < bandCount; b++) {
      final low = _edges[b], high = _edges[b + 1];
      final fft = high < _splitHz ? _long : _short;
      final perBin = sampleRate / fft.size;
      final from = low / perBin, to = high / perBin;
      double value;
      if (to - from < 1.5) {
        // Narrower than a bin or so: interpolate, or neighbouring bass bars
        // would move as one block.
        final centre = (from + to) / 2, i = centre.floor();
        final t = centre - i;
        value = fft.magnitudes[i] * (1 - t) + fft.magnitudes[i + 1] * t;
      } else {
        var peak = 0.0, sum = 0.0;
        final first = from.floor(), last = math.min(to.ceil(), fft.magnitudes.length);
        for (var i = first; i < last; i++) {
          sum += fft.magnitudes[i];
          peak = math.max(peak, fft.magnitudes[i]);
        }
        value = 0.5 * peak + 0.5 * sum / (last - first);
      }
      // Music falls off towards high notes; lift them so all bars take part.
      // The square root tames the range between quiet and loud.
      _raw[b] = math.sqrt(value * math.pow((low + high) / 2 / 200, 0.65));
    }
  }

  /// How much the spectrum grew since the last hop, bass counting most.
  double _onset() {
    var sum = 0.0;
    for (var b = 0; b < bandCount; b++) {
      final rise = _raw[b] * _gain - _last[b];
      if (rise > 0) sum += rise * (b < 16 ? 2.0 : 0.6);
      _last[b] = _raw[b] * _gain;
    }
    return sum / bandCount;
  }

  /// cava's idea of smoothing: a leaky sum against flicker, a fall-off that
  /// speeds up as a bar drops, and gain that backs off fast and grows slowly.
  void _smoothBands(double dt, bool sound) {
    var overshoot = false;
    final leak = math.exp(-dt / 0.045);
    for (var b = 0; b < bandCount; b++) {
      _memory[b] = _memory[b] * leak + _raw[b] * _gain * (1 - leak);
      var value = _memory[b];
      if (value > 1) {
        overshoot = true;
        value = 1;
      }
      final previous = frame.bands[b];
      if (value < previous) {
        _fall[b] += dt * 7;
        value = math.max(value, previous - _fall[b] * dt);
      } else {
        _fall[b] = 0;
      }
      frame.bands[b] = value;
      if (value >= frame.peaks[b]) {
        frame.peaks[b] = value;
        _peakSpeed[b] = -0.35; // Hangs for a moment before it falls.
      } else {
        _peakSpeed[b] += dt * 0.9;
        frame.peaks[b] = math.max(value, frame.peaks[b] - math.max(0, _peakSpeed[b]) * dt);
      }
    }
    if (overshoot) {
      _settling = false;
      _gain *= math.exp(-dt * 1.6);
    } else if (sound) {
      // No growth in silence, or hiss would be blown up to full height. At the
      // start it climbs quickly until the first bar reaches the top.
      _gain *= math.exp(dt * (_settling ? 2.5 : 0.08));
    }
    _gain = _gain.clamp(0.05, 60.0);
  }

  void _relativeLevels(double dt, bool sound) {
    double mean(int from, int to) {
      var sum = 0.0;
      for (var b = from; b < to; b++) {
        sum += _raw[b];
      }
      return sum / (to - from);
    }

    // About 40-250 Hz, 250-2500 Hz and the rest.
    final now = [mean(0, 20), mean(20, 45), mean(45, bandCount)];
    final values = List<double>.filled(3, 0);
    for (var i = 0; i < 3; i++) {
      if (sound) {
        // The song's average over about five seconds; it starts at the first
        // sound it hears rather than climbing from zero.
        _average[i] = _average[i] == 0 ? now[i] : _average[i] + (now[i] - _average[i]) * dt / 5;
      }
      values[i] = _average[i] < 1e-5 ? 0 : (now[i] / _average[i]).clamp(0.0, 3.0);
    }
    final fast = 1 - math.exp(-dt / 0.03), slow = 1 - math.exp(-dt / 0.25);
    frame
      ..bass += (values[0] - frame.bass) * fast
      ..mid += (values[1] - frame.mid) * fast
      ..treble += (values[2] - frame.treble) * fast
      ..bassSlow += (values[0] - frame.bassSlow) * slow
      ..midSlow += (values[1] - frame.midSlow) * slow
      ..trebleSlow += (values[2] - frame.trebleSlow) * slow;
  }

  void _chroma(double dt) {
    _notes.fillRange(0, 12, 0);
    final perBin = sampleRate / _long.size;
    // 130 Hz to 2 kHz: below, bins are wider than a semitone; above, mostly
    // overtones.
    for (var i = (130 / perBin).ceil(); i < 2000 / perBin; i++) {
      final m = _long.magnitudes[i];
      // Only spectral peaks count, or a loud note would smear onto its
      // neighbours.
      if (m < _long.magnitudes[i - 1] || m < _long.magnitudes[i + 1]) continue;
      final a = _long.magnitudes[i - 1], c = _long.magnitudes[i + 1], d = a - 2 * m + c;
      final hz = (i + (d == 0 ? 0 : 0.5 * (a - c) / d)) * perBin;
      final note = (69 + 12 * math.log(hz / 440) / math.ln2).round();
      _notes[note % 12] += m;
    }
    var top = 1e-4;
    for (final n in _notes) {
      top = math.max(top, n);
    }
    final k = 1 - math.exp(-dt / 0.12);
    for (var i = 0; i < 12; i++) {
      final target = _notes[i] / top * math.min(1, top * 200);
      frame.chroma[i] += (target - frame.chroma[i]) * k;
    }
  }

  void _waveform(double dt) {
    // Search back for a rising zero crossing, for a steady picture.
    const span = waveCount * 2; // Every second sample: about 21 ms at 48 kHz.
    var start = _head - span;
    for (var back = 0; back < 1200; back++) {
      final at = (_head - span - back + 2 * _mono.length) % _mono.length;
      final next = (at + 1) % _mono.length;
      if (_mono[at] <= 0 && _mono[next] > 0) {
        start = at;
        break;
      }
    }
    var peak = 0.0;
    for (var i = 0; i < waveCount; i++) {
      final at = (start + i * 2 + 2 * _mono.length) % _mono.length;
      frame.left[i] = (_left[at] * _waveGain).clamp(-1.0, 1.0);
      frame.right[i] = (_right[at] * _waveGain).clamp(-1.0, 1.0);
      peak = math.max(peak, math.max(_left[at].abs(), _right[at].abs()));
    }
    if (peak < _silence) return;
    final wanted = (0.85 / peak).clamp(0.5, 20.0);
    _waveGain += (wanted - _waveGain) * (wanted < _waveGain ? 0.2 : dt * 0.6);
  }
}

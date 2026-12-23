import 'dart:math' as math;
import 'dart:typed_data';

/// Finds beats and tempo in the onset strength, fed at a fixed rate.
///
/// Beats are onsets well above the recent average. The tempo is the lag where
/// the onset history best matches itself (autocorrelation), and a clock running
/// at that tempo is nudged towards each beat, so dancers keep time through
/// breaks and missed beats.
class BeatTracker {
  BeatTracker(this.rate) : _history = Float64List((rate * 6).round());

  /// Calls to [add] a second.
  final double rate;

  /// Seconds between two pulses, at least. 0.4 s is 2.5 a second, safely under
  /// WCAG 2.3.1's limit of three flashes in any one second.
  static const double minPulseGap = 0.4;

  final Float64List _history;
  int _index = 0, _count = 0;
  double _candidate = 0;
  double _mean = 0, _deviation = 0, _sincePulse = 1, _previous = 0;

  double pulse = 0, clock = 0, tempo = 120;
  int beatNumber = 0;

  void add(double onset) {
    final dt = 1 / rate;
    _history[_index] = onset;
    _index = (_index + 1) % _history.length;
    _count++;
    _sincePulse += dt;
    pulse *= math.exp(-dt / 0.18);

    // The threshold adapts within about a second. The onset must also be
    // rising, or a long loud note would read as many beats.
    final isBeat = onset > _mean + 1.4 * _deviation && onset > 0.02 && onset > _previous;
    final k = dt / 1.2;
    _mean += (onset - _mean) * k;
    _deviation += ((onset - _mean).abs() - _deviation) * k;
    _previous = onset;

    clock += tempo / 60 * dt;
    if (isBeat && _sincePulse >= minPulseGap) {
      _sincePulse = 0;
      pulse = 1;
      beatNumber++;
      // Pull the clock towards the nearest whole beat, gently, so an off-beat
      // hit does not throw it.
      clock += (clock.roundToDouble() - clock) * 0.35;
    }
    if (_count % (rate ~/ 2) == 0 && _count > rate * 3) _updateTempo();
  }

  void _updateTempo() {
    final onsets = _smoothedHistory();
    final minLag = (rate * 60 / 190).floor(), maxLag = (rate * 60 / 60).ceil();
    double match(int lag) {
      var sum = 0.0;
      for (var i = 0; i + lag < onsets.length; i++) {
        sum += onsets[i] * onsets[i + lag];
      }
      return sum / (onsets.length - lag);
    }

    final scores = Float64List(maxLag + 2);
    for (var lag = minLag; lag <= maxLag + 1; lag++) {
      // Prefer tempos near 120 so half and double time do not win by a hair.
      final octaves = math.log(60 * rate / lag / 120) / math.ln2;
      // A real beat also matches two beats later; a chance match does not.
      scores[lag] = (match(lag) + 0.5 * match(2 * lag)) * math.exp(-0.5 * octaves * octaves / 0.49);
    }
    var bestLag = 0.0, best = 0.0;
    for (var lag = minLag + 1; lag <= maxLag; lag++) {
      if (scores[lag] <= best) continue;
      best = scores[lag];
      // Fit a parabola through the peak: whole lags alone would be up to 2% off.
      final a = scores[lag - 1], c = scores[lag + 1], d = a - 2 * best + c;
      bestLag = lag + (d == 0 ? 0 : (0.5 * (a - c) / d).clamp(-0.5, 0.5));
    }
    if (bestLag > 0) _follow(60 * rate / bestLag);
  }

  /// The onset history, oldest first, around zero and blurred by a few hops:
  /// onsets are one hop wide, and a beat that is not a whole number of hops
  /// long would otherwise hardly match itself.
  Float64List _smoothedHistory() {
    final length = math.min(_count, _history.length);
    final out = Float64List(length);
    double at(int i) => _history[(_index - length + i + _history.length) % _history.length];
    const kernel = [0.06, 0.24, 0.4, 0.24, 0.06];
    var mean = 0.0;
    for (var i = 0; i < length; i++) {
      for (var k = 0; k < 5; k++) {
        out[i] += at((i + k - 2).clamp(0, length - 1)) * kernel[k];
      }
      mean += out[i] / length;
    }
    for (var i = 0; i < length; i++) {
      out[i] -= mean;
    }
    return out;
  }

  /// Small corrections glide. A clearly different tempo is taken on once it has
  /// been found twice running, so a drum fill does not throw the dancers.
  void _follow(double found) {
    if ((found - tempo).abs() < 6) {
      tempo += (found - tempo) * 0.3;
    } else if ((found - _candidate).abs() < 6) {
      tempo = found;
    }
    _candidate = found;
  }
}

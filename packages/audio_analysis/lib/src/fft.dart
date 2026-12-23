import 'dart:math' as math;
import 'dart:typed_data';

/// In-place radix-2 FFT with a Hann window, reused between calls so the
/// analysis allocates nothing while music plays.
///
/// Our own code rather than FFTW: FFTW is GPL, and these sizes cost well under
/// a millisecond in Dart.
class Fft {
  Fft(this.size)
    : assert(size > 1 && size & (size - 1) == 0, 'size must be a power of two'),
      _re = Float64List(size),
      _im = Float64List(size),
      _window = Float64List(size),
      _cos = Float64List(size ~/ 2),
      _sin = Float64List(size ~/ 2),
      _reversed = Int32List(size),
      magnitudes = Float64List(size ~/ 2) {
    final bits = size.bitLength - 1;
    for (var i = 0; i < size; i++) {
      _window[i] = 0.5 - 0.5 * math.cos(2 * math.pi * i / size);
      var r = 0;
      for (var b = 0; b < bits; b++) {
        if (i & (1 << b) != 0) r |= 1 << (bits - 1 - b);
      }
      _reversed[i] = r;
    }
    for (var i = 0; i < size ~/ 2; i++) {
      _cos[i] = math.cos(2 * math.pi * i / size);
      _sin[i] = -math.sin(2 * math.pi * i / size);
    }
  }

  final int size;
  final Float64List _re, _im, _window, _cos, _sin;
  final Int32List _reversed;

  /// Amplitude of each bin after [run]; a full-scale sine reads about 1.
  final Float64List magnitudes;

  /// Transforms the newest [size] samples of [ring], whose oldest sample is at
  /// [head] (a circular buffer at least [size] long).
  void run(Float32List ring, int head) {
    final offset = head + ring.length - size;
    for (var i = 0; i < size; i++) {
      _re[_reversed[i]] = ring[(offset + i) % ring.length] * _window[i];
    }
    _im.fillRange(0, size, 0);
    _butterflies();
    // 4 / size: 2 for the mirrored half, 2 for the Hann window's mean of 0.5.
    final scale = 4 / size;
    for (var i = 0; i < size ~/ 2; i++) {
      magnitudes[i] = math.sqrt(_re[i] * _re[i] + _im[i] * _im[i]) * scale;
    }
  }

  void _butterflies() {
    for (var span = 1; span < size; span *= 2) {
      final step = size ~/ (span * 2);
      for (var start = 0; start < size; start += span * 2) {
        for (var k = 0; k < span; k++) {
          final a = start + k, b = a + span, t = k * step;
          final re = _re[b] * _cos[t] - _im[b] * _sin[t];
          final im = _re[b] * _sin[t] + _im[b] * _cos[t];
          _re[b] = _re[a] - re;
          _im[b] = _im[a] - im;
          _re[a] += re;
          _im[a] += im;
        }
      }
    }
  }
}

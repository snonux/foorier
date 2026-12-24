import 'dart:math' as math;
import 'dart:typed_data';

/// FFT of real samples with a Hann window, reused between calls so the analysis
/// allocates nothing while music plays.
///
/// Even and odd samples go in as the real and imaginary parts of a transform
/// half as long, which is taken apart afterwards: half the work of treating the
/// samples as complex numbers.
///
/// Our own code rather than FFTW: FFTW is GPL, and these sizes cost well under
/// a millisecond in Dart.
class Fft {
  Fft(this.size)
    : assert(size >= 8 && size & (size - 1) == 0, 'size must be a power of two'),
      _re = Float64List(size ~/ 2),
      _im = Float64List(size ~/ 2),
      _window = Float64List(size),
      _cos = Float64List(size ~/ 2),
      _sin = Float64List(size ~/ 2),
      _reversed = Int32List(size ~/ 2),
      magnitudes = Float64List(size ~/ 2) {
    final half = size ~/ 2, bits = half.bitLength - 1;
    for (var i = 0; i < size; i++) {
      _window[i] = 0.5 - 0.5 * math.cos(2 * math.pi * i / size);
    }
    for (var i = 0; i < half; i++) {
      var r = 0;
      for (var b = 0; b < bits; b++) {
        if (i & (1 << b) != 0) r |= 1 << (bits - 1 - b);
      }
      _reversed[i] = r;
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
    final re = _re, im = _im, window = _window, reversed = _reversed;
    var at = (head + ring.length - size) % ring.length;
    for (var i = 0; i < size; i += 2) {
      final to = reversed[i >> 1];
      re[to] = ring[at] * window[i];
      if (++at == ring.length) at = 0;
      im[to] = ring[at] * window[i + 1];
      if (++at == ring.length) at = 0;
    }
    _firstStages();
    _butterflies();
    _readMagnitudes();
  }

  /// What [run] would find in nothing but zeros.
  void clear() => magnitudes.fillRange(0, magnitudes.length, 0);

  /// The first two stages, whose factors are only 1 and -i: no multiplying.
  void _firstStages() {
    final re = _re, im = _im;
    for (var i = 0; i < re.length; i += 4) {
      final re0 = re[i] + re[i + 1], im0 = im[i] + im[i + 1];
      final re1 = re[i] - re[i + 1], im1 = im[i] - im[i + 1];
      final re2 = re[i + 2] + re[i + 3], im2 = im[i + 2] + im[i + 3];
      final re3 = re[i + 2] - re[i + 3], im3 = im[i + 2] - im[i + 3];
      re[i] = re0 + re2;
      im[i] = im0 + im2;
      re[i + 1] = re1 + im3;
      im[i + 1] = im1 - re3;
      re[i + 2] = re0 - re2;
      im[i + 2] = im0 - im2;
      re[i + 3] = re1 - im3;
      im[i + 3] = im1 + re3;
    }
  }

  void _butterflies() {
    final re = _re, im = _im, cos = _cos, sin = _sin, half = re.length;
    for (var span = 4; span < half; span *= 2) {
      final step = half ~/ span;
      for (var start = 0; start < half; start += span * 2) {
        for (var a = start, b = start + span, t = 0; a < start + span; a++, b++, t += step) {
          final c = cos[t], s = sin[t], reB = re[b], imB = im[b], reA = re[a], imA = im[a];
          final x = reB * c - imB * s, y = reB * s + imB * c;
          re[b] = reA - x;
          im[b] = imA - y;
          re[a] = reA + x;
          im[a] = imA + y;
        }
      }
    }
  }

  /// Takes the spectra of the even and the odd samples apart and joins them into
  /// that of all samples.
  void _readMagnitudes() {
    final re = _re, im = _im, half = re.length;
    // 4 / size: 2 for the mirrored half, 2 for the Hann window's mean of 0.5.
    // Half of that, as the sums below come out doubled.
    final scale = 2 / size;
    for (var i = 0; i < half; i++) {
      final m = i == 0 ? 0 : half - i;
      final evenRe = re[i] + re[m], evenIm = im[i] - im[m];
      final oddRe = im[i] + im[m], oddIm = re[m] - re[i];
      final x = evenRe + oddRe * _cos[i] - oddIm * _sin[i];
      final y = evenIm + oddRe * _sin[i] + oddIm * _cos[i];
      magnitudes[i] = math.sqrt(x * x + y * y) * scale;
    }
  }
}

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:audio_analysis/audio_analysis.dart';

import 'scene.dart';

/// What all scenes draw from in one frame: the sound, packed into textures, and
/// the clocks that move the pictures. One instance feeds every live scene, so
/// two scenes stay in step while one fades into the other.
class VisualInputs {
  /// The analyzer's latest numbers.
  AudioFrame frame = AudioFrame();

  /// Scales how strongly the picture answers; 1 is normal.
  double sensitivity = 1;

  /// Seconds and distance, both slowed down by reduced motion.
  double time = 0, flight = 0;

  /// Shrinks beat pulses in reduced motion.
  double motion = 1;

  double _speed = 0.3;

  final _audio = DataTexture(512, 4);
  final timeHistory = SpectrumHistory(rowsPerUnit: 40);
  final flightHistory = SpectrumHistory(rowsPerUnit: 12);

  // Where each texel of the spectrum row lies between two bands. The same every
  // frame, so worked out once: band() for 512 texels took a quarter of a
  // millisecond.
  static final Uint8List _texelBand = Uint8List.fromList([
    for (var i = 0; i < 512; i++) math.min(i * (bandCount - 1) ~/ 511, bandCount - 2),
  ]);
  static final Float64List _texelPart = Float64List.fromList([
    for (var i = 0; i < 512; i++) i / 511 * (bandCount - 1) - _texelBand[i],
  ]);

  ui.Image? get audioTexture => _audio.image;

  double get pulse => frame.pulse * motion;

  /// The spectrum at [x], 0..1, as the shaders' band() reads it.
  double band(double x) {
    final at = x.clamp(0.0, 1.0) * (bandCount - 1), i = at.floor().clamp(0, bandCount - 2);
    // Eased between bands, or curves would show their 64 corners.
    final t = at - i, eased = t * t * (3 - 2 * t);
    final v = frame.bands[i] + (frame.bands[i + 1] - frame.bands[i]) * eased;
    return (v * sensitivity).clamp(0.0, 1.0);
  }

  void advance(AudioFrame newFrame, double dt, {required bool reducedMotion}) {
    frame = newFrame;
    motion = reducedMotion ? 0.35 : 1;
    // Reduced motion slows the flight more than the rest: gliding through a
    // landscape is what makes people queasy.
    time += dt * (reducedMotion ? 0.5 : 1);
    // Loudness sets the speed; in silence it settles into a calm drift.
    final wanted = frame.silentFor > 0.5 ? 0.22 : 0.35 + 1.1 * frame.level * (0.6 + 0.4 * frame.bassSlow.clamp(0, 2));
    _speed += (wanted - _speed) * (1 - math.exp(-dt / 0.9));
    final flown = dt * _speed * motion;
    flight += flown;
    timeHistory.advance(dt, this);
    flightHistory.advance(flown, this);
  }

  /// Uploads the audio texture. Call once a frame, after [advance].
  void upload(Set<HistoryKind> histories) {
    final bytes = _audio.bytes, bands = frame.bands, peaks = frame.peaks;
    for (var i = 0; i < 512; i++) {
      final b = _texelBand[i], t = _texelPart[i], eased = t * t * (3 - 2 * t); // As band() does.
      bytes[4 * i] = _byte((bands[b] + (bands[b + 1] - bands[b]) * eased) * sensitivity);
      bytes[4 * i + 1] = _byte((peaks[b] + (peaks[b + 1] - peaks[b]) * t) * sensitivity);
      bytes[4 * i + 2] = _byte(frame.chroma[i * 12 ~/ 512]);
      _putWave(bytes, 512 + i, frame.left[i]);
      _putWave(bytes, 1024 + i, frame.right[i]);
    }
    _audio.upload();
    if (histories.contains(HistoryKind.time)) timeHistory.upload();
    if (histories.contains(HistoryKind.flight)) flightHistory.upload();
  }

  SpectrumHistory? historyFor(HistoryKind kind) => switch (kind) {
    HistoryKind.time => timeHistory,
    HistoryKind.flight => flightHistory,
    HistoryKind.none => null,
  };

  /// Two bytes, high then low: see waveTexel() in common.glsl.
  void _putWave(Uint8List bytes, int texel, double value) {
    final loud = value * sensitivity, clipped = loud > 1 ? 1.0 : (loud < -1 ? -1.0 : loud);
    final v = ((clipped + 1) / 2 * 65535 + 0.5).toInt();
    bytes[4 * texel] = v >> 8;
    bytes[4 * texel + 1] = v & 255;
  }

  /// Without clamp() and round(), which are slow calls for a loop like this.
  static int _byte(double v) => v <= 0 ? 0 : (v >= 1 ? 255 : (v * 255 + 0.5).toInt());

  void dispose() {
    _audio.dispose();
    timeHistory.texture.dispose();
    flightHistory.texture.dispose();
  }
}

/// Past spectra, the newest in the first row.
class SpectrumHistory {
  SpectrumHistory({required this.rowsPerUnit});

  static const int rows = 256;

  /// Rows for each second, or for each unit flown.
  final double rowsPerUnit;
  final DataTexture texture = DataTexture(bandCount, rows);

  /// Whether rows came since the last [upload].
  bool _changed = true;

  /// Progress towards the next row, 0..1, so scrolling is smooth between rows.
  double progress = 0;

  void advance(double units, VisualInputs inputs) {
    progress += units * rowsPerUnit;
    // After a long pause a handful of rows is plenty.
    final due = math.min(progress.floor(), 8);
    for (var i = 0; i < due; i++) {
      _push(inputs);
    }
    progress -= progress.floor();
  }

  /// Sends the rows to the GPU, but only when there is a new one: most frames
  /// add none, and the flight's history grows by just a few a second.
  void upload() {
    if (_changed && texture.upload()) _changed = false;
  }

  void _push(VisualInputs inputs) {
    const rowBytes = bandCount * 4;
    _changed = true;
    final bytes = texture.bytes;
    bytes.setRange(rowBytes, bytes.length, bytes);
    for (var b = 0; b < bandCount; b++) {
      bytes[4 * b] = VisualInputs._byte(inputs.frame.bands[b] * inputs.sensitivity);
    }
  }
}

/// Bytes on their way to the GPU as an RGBA image. Alpha stays 255: Flutter
/// multiplies the other channels with it.
class DataTexture {
  DataTexture(this.width, this.height) : bytes = Uint8List(width * height * 4) {
    for (var i = 3; i < bytes.length; i += 4) {
      bytes[i] = 255;
    }
  }

  final int width, height;
  final Uint8List bytes;
  ui.Image? image;

  /// Impeller can take an image at once. The older Skia renderer cannot, and
  /// gets it a frame later through the asynchronous call.
  static bool _immediate = true;
  bool _busy = false, _disposed = false;

  /// False if the one before is still on its way, so this one was left out.
  bool upload() {
    if (_immediate) {
      try {
        _replace(ui.decodeImageFromPixelsSync(bytes, width, height, ui.PixelFormat.rgba8888));
        return true;
      } catch (_) {
        // dart:ui throws a plain string here, "not implemented on Skia".
        _immediate = false;
      }
    }
    if (_busy) return false;
    _busy = true;
    ui.decodeImageFromPixels(Uint8List.fromList(bytes), width, height, ui.PixelFormat.rgba8888, (image) {
      _busy = false;
      _disposed ? image.dispose() : _replace(image);
    });
    return true;
  }

  void _replace(ui.Image next) {
    image?.dispose();
    image = next;
  }

  void dispose() {
    _disposed = true;
    image?.dispose();
    image = null;
  }
}

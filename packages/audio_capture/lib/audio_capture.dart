/// Captures the sound the device is playing, or its microphone.
///
/// Every platform delivers the same thing: interleaved stereo float samples at
/// [AudioCapture.sampleRate]. Nothing is stored or sent anywhere.
library;

import 'dart:typed_data';

import 'package:flutter/services.dart';

enum CaptureSource {
  /// What the device plays: the default output's monitor on Linux, playback
  /// capture on Android 10 and later.
  system,
  microphone,
}

/// Something the native side reports: sound, or news about where it is from.
sealed class CaptureEvent {
  const CaptureEvent();
}

class CapturedAudio extends CaptureEvent {
  const CapturedAudio(this.samples);

  /// Interleaved left/right, -1..1.
  final Float32List samples;
}

/// The device the sound really comes from. PipeWire decides on the link, and
/// can pick the microphone although an output was asked for, so the app shows
/// this rather than what it requested.
class CaptureConnected extends CaptureEvent {
  const CaptureConnected(this.device, {required this.isOutput});

  final String device;
  final bool isOutput;
}

/// Capture ended without being asked to, such as the user stopping it from
/// Android's status bar.
class CaptureEnded extends CaptureEvent {
  const CaptureEnded(this.reason);

  final String reason;
}

/// Why [AudioCapture.start] failed. The code is `denied` (the user said no),
/// `unsupported` (this system cannot do it) or `failed`.
class CaptureException implements Exception {
  const CaptureException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'CaptureException($code): $message';
}

class AudioCapture {
  static const int sampleRate = 48000;
  static const _methods = MethodChannel('org.snonux.audio_capture');
  static const _events = EventChannel('org.snonux.audio_capture/events');

  /// Listen before calling [start].
  late final Stream<CaptureEvent> events = _events.receiveBroadcastStream().map(_decode);

  /// Starts capturing, replacing a capture that is running. On Android this can
  /// ask for permissions, so it completes only once the user has answered.
  ///
  /// [target] names one PipeWire node instead of the default device (Linux).
  Future<void> start(CaptureSource source, {String? target}) async {
    try {
      await _methods.invokeMethod<void>('start', {'source': source.name, 'target': target});
    } on PlatformException catch (e) {
      throw CaptureException(e.code, e.message ?? '');
    }
  }

  /// Stops capturing. On Android the consent is kept, so [start] can resume
  /// without asking again.
  Future<void> stop() => _methods.invokeMethod<void>('stop');

  /// Stops, and gives back Android's consent with its notification: for when
  /// another source is chosen, rather than the app being out of sight.
  Future<void> release() => _methods.invokeMethod<void>('release');

  static CaptureEvent _decode(Object? event) => switch (event) {
    final Float32List samples => CapturedAudio(samples),
    {'device': final String device, 'output': final bool output} => CaptureConnected(device, isOutput: output),
    {'ended': final String reason} => CaptureEnded(reason),
    _ => throw FormatException('Unknown capture event: $event'),
  };
}

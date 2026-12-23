/// Turns raw PCM into the numbers the scenes draw: bands, waveform, notes,
/// loudness and beats. Pure Dart, so it is tested without a device.
library;

export 'src/analyzer.dart';
export 'src/audio_frame.dart';
export 'src/beat_tracker.dart';
export 'src/fft.dart';
export 'src/synthetic.dart';

// How long one frame's work on the processor takes, without any drawing:
//   dart compile exe tool/bench_analysis.dart -o build/bench && build/bench
// ignore_for_file: avoid_print

import 'package:audio_analysis/audio_analysis.dart';

void main() {
  final song = SyntheticSong().next(48000 * 30), analyzer = AudioAnalyzer()..add(song);
  final watch = Stopwatch()..start();
  analyzer.add(song);
  final perSecond = watch.elapsedMicroseconds / 30;
  print('Analysis: ${(perSecond / 1000).toStringAsFixed(2)} ms for each second of music');
  print(
    'That is ${(perSecond / 10000).toStringAsFixed(2)}% of one core, or ${(perSecond / 60).round()} us a frame at 60 fps',
  );
}

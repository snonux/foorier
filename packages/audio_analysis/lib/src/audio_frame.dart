import 'dart:typed_data';

/// How many log-spaced spectrum bands a frame has.
const int bandCount = 64;

/// How many samples of each channel's waveform a frame has.
const int waveCount = 512;

/// One moment of sound, as the scenes see it. The analyzer keeps a single
/// instance and overwrites it, so copy anything that must outlive a frame.
class AudioFrame {
  /// Smoothed spectrum, 0..1, low to high.
  final Float32List bands = Float32List(bandCount);

  /// Slowly falling peak of each band, 0..1.
  final Float32List peaks = Float32List(bandCount);

  /// The newest waveform of each channel, -1..1, after automatic gain, starting
  /// at a rising zero crossing so the oscilloscope stands still.
  final Float32List left = Float32List(waveCount);
  final Float32List right = Float32List(waveCount);

  /// Strength of the twelve pitch classes from C, 0..1.
  final Float32List chroma = Float32List(12);

  /// Bass, mid and treble relative to the song so far: 1 is normal, below 0.7
  /// quiet, above 1.3 loud (MilkDrop's convention, so a scene works for a soft
  /// recording as well as a loud one).
  double bass = 0, mid = 0, treble = 0;

  /// The same, damped, for movement that should not twitch.
  double bassSlow = 0, midSlow = 0, trebleSlow = 0;

  /// Loudness of each channel, 0..1, moving like a VU needle.
  double levelLeft = 0, levelRight = 0;

  /// Peak of each channel, 0..1, falling slowly.
  double peakLeft = 0, peakRight = 0;

  /// Overall loudness, 0..1.
  double level = 0;

  /// 1 on a beat, fading to 0. Never fires more than 2.5 times a second, so
  /// brightness driven by it stays under the three flashes a second limit.
  double pulse = 0;

  /// Counts beats, moving smoothly between them: 3.5 is half way from the third
  /// to the fourth. Follows the tempo even where a beat is missing.
  double beatClock = 0;

  /// The tracked tempo in beats a minute.
  double tempo = 120;

  /// How many beats [pulse] has fired for; a change means "a beat, now".
  int beatNumber = 0;

  /// How long the input has been silent, in seconds; 0 while sound plays.
  double silentFor = 0;
}

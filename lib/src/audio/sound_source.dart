/// Where the sound comes from.
enum SoundSource {
  system('System sound'),
  microphone('Microphone'),

  /// A made-up tune nobody hears: to look around with no music playing, or
  /// without granting any permission.
  demo('Silent demo');

  const SoundSource(this.label);
  final String label;
}

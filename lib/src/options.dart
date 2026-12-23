/// What the command line can set for one run, without touching the settings.
class Options {
  const Options({
    this.scene,
    this.target,
    this.demo = false,
    this.fullscreen = false,
    this.probe = false,
    this.tour,
    this.help = false,
  });

  factory Options.parse(List<String> args) {
    String? after(String name) {
      final at = args.indexOf(name);
      return at >= 0 && at + 1 < args.length ? args[at + 1] : null;
    }

    return Options(
      scene: after('--scene'),
      target: after('--target'),
      demo: args.contains('--demo'),
      fullscreen: args.contains('--fullscreen'),
      probe: args.contains('--probe'),
      tour: int.tryParse(after('--tour') ?? ''),
      help: args.contains('--help') || args.contains('-h'),
    );
  }

  /// A scene's id, such as `mountains`.
  final String? scene;

  /// The PipeWire node to listen to instead of the default output.
  final String? target;
  final bool demo, fullscreen;

  /// Print a line of measurements a second, for tool/e2e_linux.sh.
  final bool probe;

  /// Seconds on each scene from [scene] to the last, then quit: with [probe], a
  /// speed test of the device.
  final int? tour;

  /// Print [usage] and quit without opening a window.
  final bool help;

  static const usage = '''
Usage: foorier [options]

  --scene ID       start with this scene, such as mountains
  --fullscreen     start in full screen
  --demo           draw a made-up tune instead of what is playing
  --target NODE    listen to this PipeWire node instead of the default output
  --tour SECONDS   show each scene for this long, then quit
  --probe          print measurements each second
  -h, --help       print this and quit

In the app, ? lists the keys.''';
}

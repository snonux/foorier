import '../audio/sound_source.dart';
import '../visuals/palette.dart';
import '../visuals/scene.dart';

/// What lies over the picture.
enum Panel {
  none,
  menu,
  gallery,
  help,

  /// The first start on Android: which sound, before Android asks for it.
  welcome,
}

/// How scenes follow each other by themselves.
enum AutoMode {
  off,

  /// Through the list in order, leaving colours and looks alone.
  rotate,

  /// A new random mix each time.
  shuffle,
}

/// A scene with its colours and look: what "random" picks and "undo" restores.
class Mix {
  const Mix(this.scene, this.palette, this.look);

  final int scene, palette;
  final Look look;
}

class VisualizerState {
  const VisualizerState({
    this.scene = 0,
    this.palette = 0,
    this.looks = const {},
    this.sensitivity = 1,
    this.auto = AutoMode.off,
    this.autoSeconds = 30,
    this.reducedMotion = false,
    this.frozen = false,
    this.fullscreen = false,
    this.source = SoundSource.system,
    this.panel = Panel.none,
    this.history = const [],
    this.turn = 0,
  });

  /// Anything missing or odd in the file falls back to its default.
  factory VisualizerState.fromJson(Map<String, Object?> json, {bool fullscreen = false}) {
    final looks = json['looks'];
    double number(String key, double otherwise, double low, double high) => switch (json[key]) {
      final num v => v.toDouble().clamp(low, high),
      _ => otherwise,
    };
    final palette = palettes.indexWhere((p) => p.name == json['palette']);
    return VisualizerState(
      scene: sceneIndexOf(json['scene'] as String?),
      palette: palette < 0 ? 0 : palette,
      looks: {
        if (looks is Map<String, Object?>)
          for (final MapEntry(:key, :value) in looks.entries)
            if (value is Map<String, Object?>) key: Look.fromJson(value),
      },
      sensitivity: number('sensitivity', 1, 0.25, 3),
      auto: AutoMode.values.asNameMap()[json['auto']] ?? AutoMode.off,
      autoSeconds: number('autoSeconds', 30, 10, 300).round(),
      reducedMotion: json['reducedMotion'] == true,
      fullscreen: json['fullscreen'] is bool ? json['fullscreen']! as bool : fullscreen,
      source: SoundSource.values.asNameMap()[json['source']] ?? SoundSource.system,
    );
  }

  final int scene, palette;

  /// Looks the user changed, by scene id.
  final Map<String, Look> looks;
  final double sensitivity;
  final AutoMode auto;
  final int autoSeconds;
  final bool reducedMotion, frozen, fullscreen;
  final SoundSource source;
  final Panel panel;

  /// Earlier mixes, the latest last.
  final List<Mix> history;

  /// Grows whenever a scene has to start afresh, also for the same scene.
  final int turn;

  Scene get currentScene => scenes[scene];
  Look get look => looks[currentScene.id] ?? currentScene.look;
  Mix get mix => Mix(scene, palette, look);

  Map<String, Object?> toJson() => {
    'scene': currentScene.id,
    'palette': palettes[palette].name,
    'looks': {for (final MapEntry(:key, :value) in looks.entries) key: value.toJson()},
    'sensitivity': sensitivity,
    'auto': auto.name,
    'autoSeconds': autoSeconds,
    'reducedMotion': reducedMotion,
    'fullscreen': fullscreen,
    'source': source.name,
  };

  VisualizerState copyWith({
    int? scene,
    int? palette,
    Map<String, Look>? looks,
    double? sensitivity,
    AutoMode? auto,
    int? autoSeconds,
    bool? reducedMotion,
    bool? frozen,
    bool? fullscreen,
    SoundSource? source,
    Panel? panel,
    List<Mix>? history,
    int? turn,
  }) => VisualizerState(
    scene: scene ?? this.scene,
    palette: palette ?? this.palette,
    looks: looks ?? this.looks,
    sensitivity: sensitivity ?? this.sensitivity,
    auto: auto ?? this.auto,
    autoSeconds: autoSeconds ?? this.autoSeconds,
    reducedMotion: reducedMotion ?? this.reducedMotion,
    frozen: frozen ?? this.frozen,
    fullscreen: fullscreen ?? this.fullscreen,
    source: source ?? this.source,
    panel: panel ?? this.panel,
    history: history ?? this.history,
    turn: turn ?? this.turn,
  );
}

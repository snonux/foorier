import 'overlays/dancers.dart';
import 'overlays/fountain.dart';
import 'overlays/note_labels.dart';
import 'overlays/scene_overlay.dart';
import 'overlays/xy_scope.dart';

enum SceneGroup {
  classics('Classics'),
  sceneries('Sceneries');

  const SceneGroup(this.title);
  final String title;
}

/// Which past the scene's history texture holds.
enum HistoryKind {
  none,

  /// A row every fixed bit of time, for the spectrogram and its relatives.
  time,

  /// A row for every bit of ground flown over, so the landscape moves exactly
  /// as fast as the camera.
  flight,
}

/// The three looks of a scene that can be adjusted and shuffled, each 0..1.
/// What they do differs a little from scene to scene.
class Look {
  const Look({this.detail = 0.5, this.glow = 0.5, this.variant = 0.3});

  factory Look.fromJson(Map<String, Object?> json) {
    double read(String key, double otherwise) => switch (json[key]) {
      final num v => v.toDouble().clamp(0.0, 1.0),
      _ => otherwise,
    };
    return Look(detail: read('detail', 0.5), glow: read('glow', 0.5), variant: read('variant', 0.3));
  }

  final double detail, glow, variant;

  Look copyWith({double? detail, double? glow, double? variant}) =>
      Look(detail: detail ?? this.detail, glow: glow ?? this.glow, variant: variant ?? this.variant);

  Map<String, Object?> toJson() => {'detail': detail, 'glow': glow, 'variant': variant};
}

class Scene {
  const Scene(
    this.id,
    this.name,
    this.group, {
    String? shader,
    this.history = HistoryKind.none,
    this.feedback = false,
    this.overlay,
    this.look = const Look(),
    this.startScale = 1,
    this.newWorlds = false,
  }) : shader = shader ?? id;

  /// Kept in the settings file and in the preview's file name; do not change.
  final String id;
  final String name;
  final SceneGroup group;

  /// The file in shaders/, without .frag.
  final String shader;
  final HistoryKind history;

  /// Whether the shader reads its own previous frame.
  final bool feedback;

  /// Draws on top of the shader, for what triangles and lines do better.
  final SceneOverlay Function()? overlay;
  final Look look;

  /// The share of the screen's resolution to begin with. The costly sceneries
  /// start lower, so their first second does not stutter; FrameGovernor then
  /// finds what the device can really do.
  final double startScale;

  /// Whether a new part of the song brings a new world (a fresh seed).
  final bool newWorlds;

  String get asset => 'shaders/$shader.frag';
  String get preview => 'assets/previews/$id.jpg';
}

const scenes = [
  Scene('bars', 'Spectrum bars', SceneGroup.classics),
  Scene('mirror', 'Mirrored bars', SceneGroup.classics),
  Scene('curve', 'Spectrum curve', SceneGroup.classics, history: HistoryKind.time),
  Scene('ring', 'Spectrum ring', SceneGroup.classics),
  Scene('led', 'LED wall', SceneGroup.classics),
  Scene('scope', 'Oscilloscope', SceneGroup.classics),
  Scene('circle', 'Circular scope', SceneGroup.classics),
  Scene('xy', 'Stereo scope', SceneGroup.classics, shader: 'phosphor', feedback: true, overlay: XyScope.new),
  Scene('spectrogram', 'Spectrogram', SceneGroup.classics, history: HistoryKind.time),
  Scene('waterfall', 'Waterfall', SceneGroup.classics, history: HistoryKind.time),
  Scene('vu', 'VU meters', SceneGroup.classics),
  Scene('levels', 'Level bars', SceneGroup.classics),
  Scene('chroma', 'Note wheel', SceneGroup.classics, overlay: NoteLabels.new),
  Scene('flow', 'Liquid feedback', SceneGroup.classics, feedback: true),
  Scene('kaleido', 'Kaleidoscope', SceneGroup.classics, feedback: true),
  Scene('fountain', 'Fountain', SceneGroup.classics, shader: 'phosphor', feedback: true, overlay: Fountain.new),
  Scene('plasma', 'Plasma', SceneGroup.classics),
  Scene('blobs', 'Metaballs', SceneGroup.classics),
  Scene('shapes', 'Pulsing shapes', SceneGroup.classics),
  Scene(
    'mountains',
    'Night mountains',
    SceneGroup.sceneries,
    history: HistoryKind.flight,
    look: Look(variant: 0.6),
    startScale: 0.6,
  ),
  Scene('city', 'Neon city', SceneGroup.sceneries, startScale: 0.8, look: Look(variant: 0.6)),
  Scene('mine', 'Mine tunnels', SceneGroup.sceneries, startScale: 0.6, look: Look(variant: 0.6)),
  Scene('space', 'Deep space', SceneGroup.sceneries, startScale: 0.7),
  Scene('planet', 'Planets', SceneGroup.sceneries, startScale: 0.6, newWorlds: true),
  Scene('fractal', 'Abstract', SceneGroup.sceneries, startScale: 0.6),
  Scene('disco', 'Disco', SceneGroup.sceneries, startScale: 0.8, overlay: Dancers.new),
];

int sceneIndexOf(String? id) {
  final index = scenes.indexWhere((s) => s.id == id);
  return index < 0 ? 0 : index;
}

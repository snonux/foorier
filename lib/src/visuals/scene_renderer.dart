import 'dart:ui' as ui;

import 'overlays/scene_overlay.dart';
import 'palette.dart';
import 'scene.dart';
import 'visual_inputs.dart';

/// Compiled shaders, kept for the life of the app.
class ShaderLibrary {
  final Map<String, ui.FragmentProgram> _programs = {};
  final Map<String, Future<ui.FragmentProgram>> _loading = {};

  ui.FragmentProgram? ready(Scene scene) => _programs[scene.asset];

  Future<ui.FragmentProgram> load(Scene scene) =>
      _loading[scene.asset] ??= ui.FragmentProgram.fromAsset(scene.asset).then((p) => _programs[scene.asset] = p);

  /// Loads every scene ahead of time, so that switching never waits.
  Future<void> loadAll() async {
    for (final scene in scenes) {
      await load(scene);
    }
  }
}

/// One live scene: its shader, its previous frame and its overlay. Draws into
/// an image rather than straight to the screen, which lets a scene read its own
/// last frame, fade into another, and run below the screen's resolution.
class SceneRenderer {
  SceneRenderer(this.scene, ui.FragmentProgram program, {required this.seed})
    : _shader = program.fragmentShader(),
      _overlay = scene.overlay?.call() {
    _audioSlot = _slot('uAudio');
    _historySlot = _slot('uHistory');
    _previousSlot = _slot('uPrev');
  }

  final Scene scene;

  /// 0..1; picks the world a scene generates.
  final double seed;

  final ui.FragmentShader _shader;
  final SceneOverlay? _overlay;
  late final int? _audioSlot, _historySlot, _previousSlot;

  /// Textures are bound by name: the shader compiler drops those a scene never
  /// reads and renumbers the rest, so indexes would differ from scene to scene.
  int? _slot(String name) {
    try {
      return _shader.getImageSampler(name).shaderIndex;
    } on ArgumentError {
      return null;
    }
  }

  /// The latest frame, or null before the first [render].
  ui.Image? image;

  void render(VisualInputs inputs, Palette palette, Look look, ui.Size size, double dt) {
    final audio = inputs.audioTexture;
    if (audio == null) return;
    final history = inputs.historyFor(scene.history);
    _setUniforms(inputs, history, palette, look, size);
    void bind(int? slot, ui.Image image, ui.FilterQuality quality) {
      if (slot != null) _shader.setImageSampler(slot, image, filterQuality: quality);
    }

    // The audio texture packs numbers side by side that must not blend.
    bind(_audioSlot, audio, ui.FilterQuality.none);
    bind(_historySlot, history?.texture.image ?? audio, ui.FilterQuality.low);
    bind(_previousSlot, image ?? audio, ui.FilterQuality.low);
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    // The first frame has no previous one to read: start from black.
    if (scene.feedback && image == null) {
      canvas.drawColor(const ui.Color(0xff000000), ui.BlendMode.src);
    } else {
      canvas.drawRect(ui.Offset.zero & size, ui.Paint()..shader = _shader);
    }
    _overlay?.paint(canvas, size, inputs, palette, look, dt);
    final picture = recorder.endRecording();
    final next = picture.toImageSync(size.width.round(), size.height.round());
    picture.dispose();
    image?.dispose();
    image = next;
  }

  /// In the order common.glsl declares them.
  void _setUniforms(VisualInputs inputs, SpectrumHistory? history, Palette palette, Look look, ui.Size size) {
    var i = 0;
    void put(double v) => _shader.setFloat(i++, v);
    void color(ui.Color c) {
      put(c.r);
      put(c.g);
      put(c.b);
      put(1);
    }

    final f = inputs.frame, s = inputs.sensitivity;
    // Around 1, sensitivity exaggerates or calms how far a value strays.
    double relative(double v) => (1 + (v - 1) * s).clamp(0.0, 3.0);
    double level(double v) => (v * (0.6 + 0.4 * s)).clamp(0.0, 1.0);
    put(size.width);
    put(size.height);
    put(inputs.time);
    put(inputs.flight);
    put(relative(f.bass));
    put(relative(f.mid));
    put(relative(f.treble));
    put(level(f.level));
    put(relative(f.bassSlow));
    put(relative(f.midSlow));
    put(relative(f.trebleSlow));
    put(inputs.pulse);
    // The meters show true levels, whatever the sensitivity.
    put(f.levelLeft);
    put(f.levelRight);
    put(f.peakLeft);
    put(f.peakRight);
    put(look.detail);
    put(look.glow);
    put(look.variant);
    put(seed);
    put(f.beatClock);
    put(history?.progress ?? 0);
    put(0);
    put(0);
    color(palette.dark);
    color(palette.low);
    color(palette.mid);
    color(palette.high);
  }

  void dispose() {
    image?.dispose();
    image = null;
    _overlay?.dispose();
    _shader.dispose();
  }
}

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/providers.dart';
import '../state/visualizer_state.dart';
import 'frame_governor.dart';
import 'frame_pacer.dart';
import 'palette.dart';
import 'scene.dart';
import 'scene_renderer.dart';
import 'visual_inputs.dart';

/// What the view measured lately, for `--probe`.
class RenderStats {
  double fps = 0, scale = 1;

  /// Pixels drawn, such as 1920x1200.
  String size = '';
}

final renderStats = RenderStats();

/// The picture: draws the current scene each frame and fades into the next.
class VisualizerView extends ConsumerStatefulWidget {
  const VisualizerView({super.key});

  @override
  ConsumerState<VisualizerView> createState() => _VisualizerViewState();
}

class _VisualizerViewState extends ConsumerState<VisualizerView> {
  static const double _fadeSeconds = 0.7;

  /// The longest side drawn, in pixels. Laptop graphics cannot fill 2560x1600
  /// sixty times a second even for plain bars: such a scene began with a
  /// stutter and ended up near this size anyway.
  static const double _longestSide = 1920;

  final VisualInputs _inputs = VisualInputs();
  final _Picture _picture = _Picture();
  final math.Random _random = math.Random();

  /// What each scene turned out to manage, so coming back starts right.
  final Map<String, FrameGovernor> _governors = {};
  late final FramePacer _pacer = FramePacer(_tick, refreshGap: () => 1 / math.max(_refreshRate, 20));

  /// When the last frame was drawn; null at the start and after a rest.
  Duration? _lastDraw;
  Palette? _palette;
  int _turn = -1;
  double _fade = 1;
  bool? _awake;
  double _statTime = 0;
  int _statFrames = 0;

  @override
  void initState() {
    super.initState();
    _pacer.start();
  }

  @override
  void dispose() {
    _pacer.dispose();
    _picture.dispose();
    _inputs.dispose();
    super.dispose();
  }

  double get _refreshRate => View.of(context).display.refreshRate;

  /// The picture stands still, or the gallery covers it and draws its own.
  static bool _still(VisualizerState state) => state.frozen || state.panel == Panel.gallery;

  /// Draws a frame if one is due; the answer is when to come back, in seconds.
  double _tick(Duration now) {
    if (!ref.read(windowProvider).canDraw) return 0.05;
    final state = ref.read(visualizerProvider);
    final engine = ref.read(audioEngineProvider), resting = engine.frame.silentFor > 20;
    // Nobody misses frames while nothing plays.
    final wanted = resting ? 1 / 30 : frameGap(_refreshRate);
    final last = _lastDraw ?? now, gap = (now - last).inMicroseconds / 1e6;
    // The first time only starts the clock: nothing is laid out yet, so there is
    // no size to draw at.
    _lastDraw ??= now;
    if (gap < wanted * 0.8 && !_still(state)) return 0;
    _keepAwake(!state.frozen && engine.frame.silentFor < 60);
    // The gallery feeds the sound along. build() ends the wait when this does.
    if (_still(state)) {
      _lastDraw = null;
      return 1;
    }
    _lastDraw = now;

    // After a pause, go on rather than jump ahead.
    final dt = math.min(gap, 0.1);
    engine.advance(dt);
    _inputs
      ..sensitivity = state.sensitivity
      ..advance(engine.frame, dt, reducedMotion: state.reducedMotion);
    ref.read(visualizerProvider.notifier).onFrame(engine.frame, dt);
    _draw(ref.read(visualizerProvider), dt);
    if (!resting) _measure(gap, wanted);
    return wanted;
  }

  void _draw(VisualizerState state, double dt) {
    if (_turn != state.turn && !_begin(state)) return;
    final current = _picture.current;
    if (current == null) return;
    _fade = math.min(1, _fade + dt / _fadeSeconds);
    if (_fade >= 1) _picture.dropOutgoing();
    final target = palettes[state.palette], from = _palette ?? target;
    _palette = Palette.lerp(from, target, 1 - math.exp(-dt / 0.25));

    final outgoing = _picture.outgoing;
    _inputs.upload({current.scene.history, if (outgoing != null) outgoing.scene.history});
    for (final renderer in [?outgoing, current]) {
      final looks = state.looks[renderer.scene.id] ?? renderer.scene.look;
      renderer.render(_inputs, _palette!, looks, _sizeFor(renderer.scene), dt);
    }
    _picture.show(_fade);
  }

  /// Starts the scene of [state]; false while its shader is still loading.
  bool _begin(VisualizerState state) {
    final library = ref.read(shaderLibraryProvider), scene = state.currentScene;
    final program = library.ready(scene);
    if (program == null) {
      unawaited(library.load(scene));
      return false;
    }
    _turn = state.turn;
    _governor(scene).begin();
    _fade = _picture.current == null ? 1 : 0;
    _picture.begin(SceneRenderer(scene, program, seed: _random.nextDouble()));
    return true;
  }

  FrameGovernor _governor(Scene scene) => _governors[scene.id] ??= FrameGovernor(start: scene.startScale);

  ui.Size _sizeFor(Scene scene) {
    final full = (context.size ?? const ui.Size(1, 1)) * View.of(context).devicePixelRatio;
    final limit = math.min(1.0, _longestSide / math.max(full.longestSide, 1));
    final scale = _governor(scene).scale * limit;
    return ui.Size(
      math.max(2, (full.width * scale).roundToDouble()),
      math.max(2, (full.height * scale).roundToDouble()),
    );
  }

  void _measure(double gap, double wanted) {
    final scene = _picture.current?.scene;
    if (scene == null) return;
    // During a fade two scenes are drawn, which says little about either.
    if (_fade >= 1) _governor(scene).frame(gap, wanted);
    _statTime += gap;
    _statFrames++;
    if (_statTime < 1) return;
    renderStats
      ..fps = _statFrames / _statTime
      ..scale = _governor(scene).scale
      ..size = '${_sizeFor(scene).width.round()}x${_sizeFor(scene).height.round()}';
    _statTime = 0;
    _statFrames = 0;
  }

  void _keepAwake(bool awake) {
    if (awake == _awake) return;
    _awake = awake;
    unawaited(ref.read(windowProvider).setKeepAwake(awake));
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(visualizerProvider.select(_still), (_, _) => _pacer.wake());
    // A layer of its own, or the panels over it would be painted again each frame.
    return RepaintBoundary(
      child: CustomPaint(painter: _PicturePainter(_picture), size: Size.infinite),
    );
  }
}

/// The live scenes: the current one, and during a fade the one before.
class _Picture extends ChangeNotifier {
  SceneRenderer? current, outgoing;
  double fade = 1;

  void begin(SceneRenderer next) {
    dropOutgoing();
    outgoing = current;
    current = next;
  }

  void dropOutgoing() {
    outgoing?.dispose();
    outgoing = null;
  }

  void show(double amount) {
    fade = amount;
    notifyListeners();
  }

  @override
  void dispose() {
    dropOutgoing();
    current?.dispose();
    current = null;
    super.dispose();
  }
}

class _PicturePainter extends CustomPainter {
  _PicturePainter(this.picture) : super(repaint: picture);

  final _Picture picture;

  @override
  void paint(Canvas canvas, Size size) {
    final t = picture.fade;
    // Once faded in, the scene covers everything: nothing to fill first.
    if (t < 1 || picture.current?.image == null) {
      canvas.drawColor(const Color(0xff000000), BlendMode.src);
      paintSceneImage(canvas, size, picture.outgoing?.image, 1);
    }
    paintSceneImage(canvas, size, picture.current?.image, t * t * (3 - 2 * t));
  }

  @override
  bool shouldRepaint(_PicturePainter old) => old.picture != picture;
}

/// Stretches a scene's [image] over [size].
void paintSceneImage(Canvas canvas, Size size, ui.Image? image, double opacity) {
  if (image == null || opacity <= 0) return;
  canvas.drawImageRect(
    image,
    Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
    Offset.zero & size,
    Paint()
      ..color = Color.fromRGBO(0, 0, 0, opacity)
      ..filterQuality = FilterQuality.low,
  );
}

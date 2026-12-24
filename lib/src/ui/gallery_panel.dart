import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/providers.dart';
import '../visuals/frame_governor.dart';
import '../visuals/frame_pacer.dart';
import '../visuals/palette.dart';
import '../visuals/scene.dart';
import '../visuals/scene_renderer.dart';
import '../visuals/visual_inputs.dart';
import '../visuals/visualizer_view.dart';
import 'panel.dart';

/// All scenes at a glance. Pictures are stills shipped with the app; only the
/// chosen one plays, since running two dozen at once would stutter.
class GalleryPanel extends ConsumerStatefulWidget {
  const GalleryPanel({super.key});

  @override
  ConsumerState<GalleryPanel> createState() => GalleryPanelState();
}

class GalleryPanelState extends PanelState<GalleryPanel> {
  final ScrollController _scroll = ScrollController();
  final GlobalKey _viewport = GlobalKey();
  late int _selected = ref.read(visualizerProvider).scene;
  int _columns = 4;
  late final List<GlobalKey> _tiles = [for (final _ in scenes) GlobalKey()];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(Duration.zero));
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// The scenes as laid out: rows of indexes, each group starting a new row.
  List<List<int>> get _rows => [
    for (final group in SceneGroup.values)
      for (final row in _chunks([
        for (final (i, s) in scenes.indexed)
          if (s.group == group) i,
      ]))
        row,
  ];

  Iterable<List<int>> _chunks(List<int> all) sync* {
    for (var i = 0; i < all.length; i += _columns) {
      yield all.sublist(i, (i + _columns).clamp(0, all.length));
    }
  }

  void _select(int index) {
    setState(() => _selected = index.clamp(0, scenes.length - 1));
    _reveal(const Duration(milliseconds: 150));
  }

  void _reveal(Duration duration) {
    final tile = _tiles[_selected].currentContext;
    if (tile != null) unawaited(Scrollable.ensureVisible(tile, alignment: 0.5, duration: duration));
  }

  void _moveRow(int by) {
    final rows = _rows, at = rows.indexWhere((r) => r.contains(_selected));
    final column = rows[at].indexOf(_selected), row = rows[(at + by).clamp(0, rows.length - 1)];
    _select(row[column.clamp(0, row.length - 1)]);
  }

  void _pick(int index) {
    ref.read(visualizerProvider.notifier)
      ..closePanel()
      ..showScene(index);
  }

  @override
  void onKey(String key) {
    switch (key) {
      case 'h' || 'Left':
        _select(_selected - 1);
      case 'l' || 'Right':
        _select(_selected + 1);
      case 'j' || 'Down':
        _moveRow(1);
      case 'k' || 'Up':
        _moveRow(-1);
      case 'gg':
        _select(0);
      case 'G':
        _select(scenes.length - 1);
      case 'Tab':
        _select(scenes.indexWhere((s) => s.group != scenes[_selected].group));
      case 'Enter':
        _pick(_selected);
      case 'Esc' || 'o' || 'q':
        ref.read(visualizerProvider.notifier).closePanel();
    }
  }

  /// While a finger scrolls, the tile nearest the middle plays.
  bool _onScroll(ScrollNotification scroll) {
    if (scroll is! ScrollUpdateNotification || scroll.dragDetails == null) return false;
    final viewport = _viewport.currentContext!.findRenderObject()! as RenderBox;
    final middle = viewport.localToGlobal(viewport.size.center(Offset.zero));
    var nearest = _selected, best = double.infinity;
    for (final (i, key) in _tiles.indexed) {
      final box = key.currentContext?.findRenderObject() as RenderBox?;
      if (box == null) continue;
      final distance = (box.localToGlobal(box.size.center(Offset.zero)) - middle).distance;
      if (distance < best) {
        best = distance;
        nearest = i;
      }
    }
    if (nearest != _selected) setState(() => _selected = nearest);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final accent = palettes[ref.watch(visualizerProvider.select((s) => s.palette))].high;
    return ColoredBox(
      color: const Color(0xff07070d),
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            _columns = (box.maxWidth / 260).floor().clamp(2, 6);
            return NotificationListener<ScrollNotification>(
              onNotification: _onScroll,
              child: ScrollConfiguration(
                behavior: const TouchScroll(),
                child: SingleChildScrollView(
                  key: _viewport,
                  controller: _scroll,
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [for (final group in SceneGroup.values) ..._group(group, box.maxWidth - 24, accent)],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  List<Widget> _group(SceneGroup group, double width, Color accent) => [
    Padding(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
      child: Text(group.title, style: PanelStyle.title),
    ),
    Wrap(
      children: [
        for (final (i, scene) in scenes.indexed)
          if (scene.group == group)
            SizedBox(
              key: _tiles[i],
              // Rounding down keeps the last tile from wrapping.
              width: (width / _columns).floorToDouble(),
              child: _Tile(scene: scene, selected: i == _selected, accent: accent, onTap: () => _pick(i)),
            ),
      ],
    ),
  ];
}

class _Tile extends StatelessWidget {
  const _Tile({required this.scene, required this.selected, required this.accent, required this.onTap});

  final Scene scene;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: scene.name,
    child: GestureDetector(
      supportedDevices: touchDevices,
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                border: Border.all(color: selected ? accent : const Color(0x00000000), width: 2),
                borderRadius: BorderRadius.circular(6),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.asset(scene.preview, fit: BoxFit.cover, excludeFromSemantics: true),
                      if (selected) LivePreview(scene, key: ValueKey(scene.id)),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 6),
              child: Text(
                scene.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: PanelStyle.small.copyWith(color: selected ? accent : PanelStyle.text),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// One scene playing small, to the real music.
class LivePreview extends ConsumerStatefulWidget {
  const LivePreview(this.scene, {super.key});

  final Scene scene;

  @override
  ConsumerState<LivePreview> createState() => _LivePreviewState();
}

class _LivePreviewState extends ConsumerState<LivePreview> {
  static const _size = Size(400, 225);
  final VisualInputs _inputs = VisualInputs();
  final ValueNotifier<int> _frame = ValueNotifier(0);
  late final FramePacer _pacer = FramePacer(_tick, refreshGap: () => 1 / math.max(_refreshRate, 20));
  SceneRenderer? _renderer;
  Duration? _last;

  @override
  void initState() {
    super.initState();
    // Skimming past a tile should not start its scene.
    unawaited(Future.delayed(const Duration(milliseconds: 180), _begin));
  }

  Future<void> _begin() async {
    if (!mounted) return;
    final program = await ref.read(shaderLibraryProvider).load(widget.scene);
    if (!mounted) return;
    _renderer = SceneRenderer(widget.scene, program, seed: 0.37);
    _pacer.start();
  }

  double get _refreshRate => View.of(context).display.refreshRate;

  double _tick(Duration now) {
    if (!ref.read(windowProvider).canDraw) return 0.05;
    final last = _last, wanted = frameGap(_refreshRate);
    final dt = last == null ? wanted : (now - last).inMicroseconds / 1e6;
    if (dt < wanted * 0.8) return 0;
    _last = now;
    final state = ref.read(visualizerProvider), engine = ref.read(audioEngineProvider);
    final step = dt.clamp(0.0, 0.1);
    engine.advance(step);
    _inputs
      ..sensitivity = state.sensitivity
      ..advance(engine.frame, step, reducedMotion: state.reducedMotion)
      ..upload({widget.scene.history});
    _renderer!.render(_inputs, palettes[state.palette], state.looks[widget.scene.id] ?? widget.scene.look, _size, step);
    _frame.value++;
    return wanted;
  }

  @override
  void dispose() {
    _pacer.dispose();
    _renderer?.dispose();
    _inputs.dispose();
    _frame.dispose();
    super.dispose();
  }

  // A layer of its own, or every tile would be painted again with each frame.
  @override
  Widget build(BuildContext context) => RepaintBoundary(child: CustomPaint(painter: _PreviewPainter(this)));
}

class _PreviewPainter extends CustomPainter {
  _PreviewPainter(this.preview) : super(repaint: preview._frame);

  final _LivePreviewState preview;

  @override
  void paint(Canvas canvas, Size size) => paintSceneImage(canvas, size, preview._renderer?.image, 1);

  @override
  bool shouldRepaint(_PreviewPainter old) => old.preview != preview;
}

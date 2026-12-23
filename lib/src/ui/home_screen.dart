import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../input/keymap.dart';
import '../state/providers.dart';
import '../state/visualizer_controller.dart';
import '../state/visualizer_state.dart';
import '../visuals/visualizer_view.dart';
import 'gallery_panel.dart';
import 'help_panel.dart';
import 'menu_panel.dart';
import 'panel.dart';
import 'status_labels.dart';
import 'welcome_panel.dart';

/// The only screen: the picture, with panels coming and going over it.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  static const _menuButtonTime = Duration(seconds: 3);

  final KeyReader _keys = KeyReader();
  final FocusNode _focus = FocusNode(debugLabel: 'home');
  final GlobalKey<PanelState> _panel = GlobalKey();
  late final AppLifecycleListener _lifecycle;
  Timer? _hideButton;
  bool _buttonVisible = false;

  VisualizerController get _controller => ref.read(visualizerProvider.notifier);

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onHide: _onHide, onShow: _onShow, onDetach: _onHide, onExitRequested: _onExit);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _hideButton?.cancel();
    _focus.dispose();
    super.dispose();
  }

  /// Not while the first question is open: a settings file means that it has been
  /// answered, and the next start would go straight to Android's own questions.
  Future<void> _save() async {
    if (ref.read(visualizerProvider).panel != Panel.welcome) await _controller.saveNow();
  }

  /// The window is being closed. Changes are saved a moment late, and this one
  /// may still be waiting.
  Future<AppExitResponse> _onExit() async {
    await _save();
    return AppExitResponse.exit;
  }

  /// Out of sight, nothing listens and (as Flutter stops its frames) nothing is
  /// drawn. Android's own questions hide the app too; those do not count.
  void _onHide() {
    final engine = ref.read(audioEngineProvider);
    unawaited(_save());
    if (!engine.starting && engine.running) unawaited(engine.stop());
  }

  void _onShow() {
    final engine = ref.read(audioEngineProvider), state = ref.read(visualizerProvider);
    if (!engine.starting && !engine.running && state.panel != Panel.welcome) unawaited(engine.start(state.source));
    // Android brings its bars back while the app is away.
    if (state.fullscreen) unawaited(ref.read(windowProvider).setFullscreen(true));
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final key = _keys.read(event);
    // Handled all the same, or Tab would start moving the focus around.
    if (key == null) return KeyEventResult.ignored;
    final panel = _panel.currentState;
    if (panel != null) {
      panel.onKey(key);
      return KeyEventResult.handled;
    }
    for (final command in keyCommands) {
      if (command.keys.contains(key)) {
        // Holding a key repeats only what makes sense to repeat.
        if (event is KeyRepeatEvent && !const {'h', 'j', 'k', 'l', 'Left', 'Right', 'Up', 'Down'}.contains(key)) break;
        command.run(_controller);
        break;
      }
    }
    return KeyEventResult.handled;
  }

  void _onTap() {
    _hideButton?.cancel();
    setState(() => _buttonVisible = !_buttonVisible);
    if (_buttonVisible) _hideButton = Timer(_menuButtonTime, () => setState(() => _buttonVisible = false));
  }

  void _onSwipe(double velocity, VoidCallback forward, VoidCallback back) {
    if (velocity.abs() < 120) return; // Resting a finger is no swipe.
    velocity < 0 ? forward() : back();
  }

  @override
  Widget build(BuildContext context) {
    final panel = ref.watch(visualizerProvider.select((s) => s.panel));
    return PopScope(
      // Android's back is a panel's Esc, so that the first question gets an
      // answer; without a panel it leaves the app.
      canPop: panel == Panel.none,
      onPopInvokedWithResult: (popped, _) => popped ? null : _panel.currentState?.onKey('Esc'),
      child: Focus(
        focusNode: _focus,
        autofocus: true,
        onKeyEvent: _onKey,
        child: MouseRegion(
          cursor: SystemMouseCursors.none,
          child: Stack(
            fit: StackFit.expand,
            children: [
              _touchPicture(),
              const SafeArea(
                child: Align(
                  alignment: Alignment(0, 0.9),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IgnorePointer(child: SoundHint()),
                      SizedBox(height: 8),
                      IgnorePointer(child: NoticeLabel()),
                    ],
                  ),
                ),
              ),
              if (panel == Panel.none) _menuButton(),
              if (panel == Panel.menu) _outside(),
              ...switch (panel) {
                Panel.none => const <Widget>[],
                Panel.menu => [MenuPanel(key: _panel)],
                Panel.gallery => [GalleryPanel(key: _panel)],
                Panel.help => [HelpPanel(key: _panel)],
                Panel.welcome => [WelcomePanel(key: _panel)],
              },
            ],
          ),
        ),
      ),
    );
  }

  Widget _touchPicture() => GestureDetector(
    supportedDevices: touchDevices,
    behavior: HitTestBehavior.opaque,
    onTap: _onTap,
    onDoubleTap: _controller.toggleFullscreen,
    onHorizontalDragEnd: (d) => _onSwipe(d.primaryVelocity ?? 0, _controller.nextScene, _controller.previousScene),
    onVerticalDragEnd: (d) => _onSwipe(
      d.primaryVelocity ?? 0,
      () => _controller.changeSensitivity(1),
      () => _controller.changeSensitivity(-1),
    ),
    child: const VisualizerView(),
  );

  /// A tap beside the menu closes it.
  Widget _outside() =>
      GestureDetector(supportedDevices: touchDevices, behavior: HitTestBehavior.opaque, onTap: _controller.closePanel);

  Widget _menuButton() => SafeArea(
    child: Align(
      alignment: Alignment.topLeft,
      child: IgnorePointer(
        ignoring: !_buttonVisible,
        child: AnimatedOpacity(
          opacity: _buttonVisible ? 1 : 0,
          duration: const Duration(milliseconds: 200),
          child: Semantics(
            button: true,
            label: 'Menu',
            child: GestureDetector(
              supportedDevices: touchDevices,
              behavior: HitTestBehavior.opaque,
              onTap: () {
                setState(() => _buttonVisible = false);
                _controller.open(Panel.menu);
              },
              child: Container(
                margin: const EdgeInsets.all(12),
                padding: const EdgeInsets.all(14),
                decoration: const BoxDecoration(color: PanelStyle.background, shape: BoxShape.circle),
                child: const SizedBox(width: 24, height: 24, child: CustomPaint(painter: _HamburgerPainter())),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _HamburgerPainter extends CustomPainter {
  const _HamburgerPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = PanelStyle.text
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    for (final y in const [0.22, 0.5, 0.78]) {
      canvas.drawLine(Offset(size.width * 0.12, size.height * y), Offset(size.width * 0.88, size.height * y), paint);
    }
  }

  @override
  bool shouldRepaint(_HamburgerPainter old) => false;
}

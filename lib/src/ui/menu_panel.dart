import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../audio/sound_source.dart';
import '../input/keymap.dart';
import '../state/providers.dart';
import '../state/visualizer_controller.dart';
import '../state/visualizer_state.dart';
import '../version.dart';
import '../visuals/palette.dart';
import '../visuals/scene.dart';
import 'panel.dart';

/// One line of the menu: something to do, or a value to step through.
class _Entry {
  const _Entry(this.label, {this.value, this.keyName, this.enter, this.step});

  final String label;
  final String? value, keyName;
  final void Function(VisualizerController c)? enter;

  /// Less (-1) or more (1).
  final void Function(VisualizerController c, int by)? step;
}

/// The hamburger menu: every option there is, for hands without a keyboard.
class MenuPanel extends ConsumerStatefulWidget {
  const MenuPanel({super.key});

  @override
  ConsumerState<MenuPanel> createState() => MenuPanelState();
}

class MenuPanelState extends PanelState<MenuPanel> {
  int _selected = 0;
  final Map<int, GlobalKey> _rows = {};

  static String _percent(double v) => '${(v * 100).round()}%';

  static _Entry _lookEntry(String label, double value, Look Function(double v) changed) =>
      _Entry(label, value: _percent(value), step: (c, by) => c.setLook(changed((value + by * 0.1).clamp(0.0, 1.0))));

  List<_Entry> _entries(VisualizerState s) => [
    _Entry('Scene gallery', keyName: keyFor('Scene gallery'), enter: (c) => c.open(Panel.gallery)),
    _Entry(
      'Scene',
      value: s.currentScene.name,
      keyName: 'h l',
      step: (c, by) => c.showScene(s.scene + by, announce: false),
    ),
    _Entry('Colours', value: palettes[s.palette].name, keyName: 'c', step: (c, by) => c.nextPalette(by)),
    _lookEntry('Detail', s.look.detail, (v) => s.look.copyWith(detail: v)),
    _lookEntry('Glow', s.look.glow, (v) => s.look.copyWith(glow: v)),
    _lookEntry('Variation', s.look.variant, (v) => s.look.copyWith(variant: v)),
    _Entry('Sensitivity', value: _percent(s.sensitivity), keyName: 'j k', step: (c, by) => c.changeSensitivity(by)),
    _Entry('Surprise me', keyName: 'r', enter: (c) => c.surprise()),
    _Entry('Undo the surprise', keyName: 'u', enter: (c) => c.undo()),
    _Entry(
      'Keep shuffling',
      value: s.auto == AutoMode.shuffle ? 'On' : 'Off',
      keyName: 'R',
      enter: (c) => c.toggleAuto(AutoMode.shuffle),
    ),
    _Entry(
      'Change scenes in order',
      value: s.auto == AutoMode.rotate ? 'On' : 'Off',
      keyName: 'a',
      enter: (c) => c.toggleAuto(AutoMode.rotate),
    ),
    _Entry('Time between changes', value: '${s.autoSeconds} s', step: (c, by) => c.changeAutoSeconds(by)),
    _Entry('Sound source', value: s.source.label, keyName: 's', step: (c, by) => c.cycleSource(by)),
    _Entry('Full screen', value: s.fullscreen ? 'On' : 'Off', keyName: 'f', enter: (c) => c.toggleFullscreen()),
    _Entry('Reduced motion', value: s.reducedMotion ? 'On' : 'Off', enter: (c) => c.toggleReducedMotion()),
    _Entry('Freeze', value: s.frozen ? 'On' : 'Off', keyName: 'Space', enter: (c) => c.toggleFrozen()),
    _Entry('Help', keyName: '?', enter: (c) => c.open(Panel.help)),
    _Entry('Quit', keyName: 'q', enter: (c) => c.quit()),
  ];

  VisualizerController get _controller => ref.read(visualizerProvider.notifier);

  void _activate(_Entry entry) => entry.enter == null ? entry.step?.call(_controller, 1) : entry.enter!(_controller);

  void _select(int index, int count) {
    setState(() => _selected = index.clamp(0, count - 1));
    final row = _rows[_selected]?.currentContext;
    if (row != null) {
      Scrollable.ensureVisible(row, alignment: 0.5, duration: const Duration(milliseconds: 120));
    }
  }

  @override
  void onKey(String key) {
    final entries = _entries(ref.read(visualizerProvider)), entry = entries[_selected];
    switch (key) {
      case 'j' || 'Down':
        _select(_selected + 1, entries.length);
      case 'k' || 'Up':
        _select(_selected - 1, entries.length);
      case 'gg':
        _select(0, entries.length);
      case 'G':
        _select(entries.length - 1, entries.length);
      case 'h' || 'Left':
        entry.step?.call(_controller, -1);
      case 'l' || 'Right':
        entry.step?.call(_controller, 1);
      case 'Enter':
        _activate(entry);
      case 'Esc' || 'm':
        _controller.closePanel();
      case 'q':
        _controller.quit();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(visualizerProvider), entries = _entries(state);
    final accent = palettes[state.palette].high;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        width: 372,
        height: double.infinity,
        color: PanelStyle.background,
        child: SafeArea(
          child: ScrollConfiguration(
            behavior: const TouchScroll(),
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(20, 4, 20, 12),
                    child: Text('Foorier', style: PanelStyle.title),
                  ),
                  for (final (i, entry) in entries.indexed)
                    _Row(
                      key: _rows[i] ??= GlobalKey(),
                      entry: entry,
                      selected: i == _selected,
                      accent: accent,
                      onTap: () {
                        setState(() => _selected = i);
                        _activate(entry);
                      },
                      onStep: (by) {
                        setState(() => _selected = i);
                        entry.step!(_controller, by);
                      },
                    ),
                  const _SourceLine(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.entry,
    required this.selected,
    required this.accent,
    required this.onTap,
    required this.onStep,
    super.key,
  });

  final _Entry entry;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;
  final void Function(int by) onStep;

  Widget _arrow(String glyph, String label, int by) => Semantics(
    button: true,
    label: label,
    child: GestureDetector(
      supportedDevices: touchDevices,
      behavior: HitTestBehavior.opaque,
      onTap: () => onStep(by),
      child: SizedBox(
        width: 40,
        height: 48,
        child: Center(
          child: Text(glyph, style: PanelStyle.title.copyWith(color: accent, height: 1)),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: GestureDetector(
      supportedDevices: touchDevices,
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 48,
        padding: const EdgeInsets.only(left: 17, right: 12),
        decoration: BoxDecoration(
          color: selected ? const Color(0x1fffffff) : null,
          border: Border(left: BorderSide(color: selected ? accent : const Color(0x00000000), width: 3)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(entry.label, style: PanelStyle.body, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            if (entry.step != null) _arrow('‹', 'Less', -1),
            if (entry.value != null)
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 104),
                child: Text(
                  entry.value!,
                  style: PanelStyle.small.copyWith(color: accent),
                  maxLines: 2,
                  textAlign: TextAlign.center,
                ),
              ),
            if (entry.step != null) _arrow('›', 'More', 1),
            if (entry.keyName != null && entry.step == null) ...[const SizedBox(width: 10), KeyCap(entry.keyName!)],
          ],
        ),
      ),
    ),
  );
}

/// What is really being heard, and the version.
class _SourceLine extends ConsumerWidget {
  const _SourceLine();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final source = ref.watch(visualizerProvider.select((s) => s.source));
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
      child: ValueListenableBuilder(
        valueListenable: ref.read(audioEngineProvider).device,
        builder: (context, device, _) {
          final heard = source == SoundSource.demo ? 'a made-up tune' : device ?? 'nothing yet';
          return Text('Listening to: $heard\nVersion $appVersion', style: PanelStyle.small);
        },
      ),
    );
  }
}

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../audio/sound_source.dart';
import '../state/providers.dart';
import '../visuals/palette.dart';
import 'panel.dart';

/// The first start on Android. Android is about to ask for the microphone and
/// for screen capture, which is alarming without knowing why.
class WelcomePanel extends ConsumerStatefulWidget {
  const WelcomePanel({super.key});

  @override
  ConsumerState<WelcomePanel> createState() => WelcomePanelState();
}

class WelcomePanelState extends PanelState<WelcomePanel> {
  static const _choices = [
    (
      SoundSource.system,
      'The music on this device',
      'Android asks for the microphone and to share your screen. Only the sound is used. Some music apps block this.',
    ),
    (SoundSource.microphone, 'The microphone', 'Works with every app, and with music in the room.'),
    (SoundSource.demo, 'Just look around', 'Asks for nothing. A made-up tune moves the picture.'),
  ];
  int _selected = 0;

  @override
  void onKey(String key) {
    switch (key) {
      case 'j' || 'Down':
        setState(() => _selected = (_selected + 1).clamp(0, 2));
      case 'k' || 'Up':
        setState(() => _selected = (_selected - 1).clamp(0, 2));
      case 'Enter':
        _choose(_choices[_selected].$1);
      case 'Esc':
        _choose(SoundSource.demo);
    }
  }

  /// A phone has no window, so full screen is the natural start. Not before all
  /// questions are answered: Android's hint on how to leave full screen would
  /// cover this one and those about the microphone and the screen.
  Future<void> _choose(SoundSource source) async {
    // Closing removes this widget and its ref, but not the controller.
    final controller = ref.read(visualizerProvider.notifier)..closePanel();
    await controller.setSource(source);
    controller.setFullscreen(true);
  }

  @override
  Widget build(BuildContext context) {
    final accent = palettes[ref.watch(visualizerProvider.select((s) => s.palette))].high;
    return Container(
      color: PanelStyle.background,
      alignment: Alignment.center,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('What should Foorier listen to?', style: PanelStyle.title),
                const SizedBox(height: 6),
                const Text('Nothing is recorded, and nothing leaves this device.', style: PanelStyle.small),
                const SizedBox(height: 20),
                for (final (i, choice) in _choices.indexed) _card(choice, selected: i == _selected, accent: accent),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _card((SoundSource, String, String) choice, {required bool selected, required Color accent}) {
    final (source, title, text) = choice;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Semantics(
        button: true,
        child: GestureDetector(
          supportedDevices: touchDevices,
          behavior: HitTestBehavior.opaque,
          onTap: () => _choose(source),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              border: Border.all(color: selected ? accent : PanelStyle.faint.withValues(alpha: 0.4)),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: PanelStyle.body.copyWith(color: accent)),
                const SizedBox(height: 4),
                Text(text, style: PanelStyle.small),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

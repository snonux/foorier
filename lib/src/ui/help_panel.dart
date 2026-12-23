import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../input/keymap.dart';
import '../state/providers.dart';
import 'panel.dart';

/// Every key and gesture.
class HelpPanel extends ConsumerStatefulWidget {
  const HelpPanel({super.key});

  @override
  ConsumerState<HelpPanel> createState() => HelpPanelState();
}

class HelpPanelState extends PanelState<HelpPanel> {
  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  void onKey(String key) {
    final by = switch (key) {
      'j' || 'Down' => 120.0,
      'k' || 'Up' => -120.0,
      _ => 0.0,
    };
    if (by != 0) {
      _scroll.jumpTo((_scroll.offset + by).clamp(0.0, _scroll.position.maxScrollExtent));
    } else if (key == 'Esc' || key == '?' || key == 'Enter' || key == 'q') {
      ref.read(visualizerProvider.notifier).closePanel();
    }
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    supportedDevices: touchDevices,
    behavior: HitTestBehavior.opaque,
    onTap: ref.read(visualizerProvider.notifier).closePanel,
    child: Container(
      color: PanelStyle.background,
      alignment: Alignment.center,
      child: SafeArea(
        child: ScrollConfiguration(
          behavior: const TouchScroll(),
          child: SingleChildScrollView(
            controller: _scroll,
            padding: const EdgeInsets.all(24),
            child: Center(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Keys and gestures', style: PanelStyle.title),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 40,
                    children: [for (final command in keyCommands) SizedBox(width: 340, child: _line(command))],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _line(KeyCommand command) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        SizedBox(width: 104, child: Wrap(spacing: 6, children: [for (final key in command.keys) KeyCap(key)])),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(command.label, style: PanelStyle.body),
              if (command.touch != null) Text(command.touch!, style: PanelStyle.small),
            ],
          ),
        ),
      ],
    ),
  );
}

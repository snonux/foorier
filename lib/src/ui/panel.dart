import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Fingers and pens only: the mouse does nothing here, by design.
const touchDevices = {
  PointerDeviceKind.touch,
  PointerDeviceKind.stylus,
  PointerDeviceKind.invertedStylus,
  // Taps made by accessibility services such as Voice Access.
  PointerDeviceKind.unknown,
};

/// A panel over the picture. The home screen passes on the keys by name, so one
/// place reads the keyboard and focus never gets lost between widgets.
abstract class PanelState<T extends ConsumerStatefulWidget> extends ConsumerState<T> {
  void onKey(String key);
}

/// Lets a list scroll by touch but not by dragging with the mouse.
class TouchScroll extends ScrollBehavior {
  const TouchScroll();

  @override
  Set<PointerDeviceKind> get dragDevices => touchDevices;
}

/// Shared look of the panels: quiet, dark and see-through, so the picture and
/// its colours stay the main thing.
abstract final class PanelStyle {
  static const Color background = Color(0xd9080810);
  static const Color text = Color(0xfff2f0f7);
  static const Color faint = Color(0xffa3a0b3);

  static const TextStyle body = TextStyle(color: text, fontSize: 16, height: 1.25);
  static const TextStyle small = TextStyle(color: faint, fontSize: 13, height: 1.3);
  static const TextStyle title = TextStyle(color: text, fontSize: 22, height: 1.2, fontWeight: FontWeight.w600);
}

/// A key as drawn on a keyboard.
class KeyCap extends StatelessWidget {
  const KeyCap(this.name, {super.key});

  final String name;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minWidth: 26),
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
    decoration: BoxDecoration(
      border: Border.all(color: PanelStyle.faint.withValues(alpha: 0.5)),
      borderRadius: BorderRadius.circular(5),
    ),
    child: Text(name, textAlign: TextAlign.center, style: PanelStyle.small.copyWith(height: 1.1)),
  );
}

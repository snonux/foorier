import 'package:flutter/services.dart';

import '../state/visualizer_controller.dart';
import '../state/visualizer_state.dart';

/// One thing a key does on the picture itself.
class KeyCommand {
  const KeyCommand(this.keys, this.label, this.run, {this.touch});

  /// As typed: `h`, `G`, `gg`, `Space`, `F11`. The first is the one shown.
  final List<String> keys;
  final String label;

  /// The gesture that does the same, for the help.
  final String? touch;
  final void Function(VisualizerController c) run;
}

/// Every key, in the order the help lists them.
final keyCommands = [
  KeyCommand(const ['l', 'Right'], 'Next scene', (c) => c.nextScene(), touch: 'Swipe left'),
  KeyCommand(const ['h', 'Left'], 'Previous scene', (c) => c.previousScene(), touch: 'Swipe right'),
  KeyCommand(const ['k', 'Up'], 'More sensitive', (c) => c.changeSensitivity(1), touch: 'Swipe up'),
  KeyCommand(const ['j', 'Down'], 'Less sensitive', (c) => c.changeSensitivity(-1), touch: 'Swipe down'),
  KeyCommand(const ['o'], 'Scene gallery', (c) => c.open(Panel.gallery)),
  KeyCommand(const ['gg'], 'First scene', (c) => c.firstScene()),
  KeyCommand(const ['G'], 'Last scene', (c) => c.lastScene()),
  KeyCommand(const ['Tab'], 'Classics or sceneries', (c) => c.otherGroup()),
  KeyCommand(const ['c'], 'Next colours', (c) => c.nextPalette()),
  KeyCommand(const ['r'], 'Surprise me', (c) => c.surprise()),
  KeyCommand(const ['u'], 'Undo the surprise', (c) => c.undo()),
  KeyCommand(const ['R'], 'Keep shuffling', (c) => c.toggleAuto(AutoMode.shuffle)),
  KeyCommand(const ['a'], 'Change scenes in order', (c) => c.toggleAuto(AutoMode.rotate)),
  KeyCommand(const ['s'], 'Next sound source', (c) => c.cycleSource()),
  KeyCommand(const ['Space'], 'Freeze', (c) => c.toggleFrozen()),
  KeyCommand(const ['f', 'F11'], 'Full screen', (c) => c.toggleFullscreen(), touch: 'Double tap'),
  KeyCommand(const ['m'], 'Menu', (c) => c.open(Panel.menu), touch: 'Tap, then ☰'),
  KeyCommand(const ['?'], 'This help', (c) => c.open(Panel.help)),
  KeyCommand(const ['Esc'], 'Back', (c) => c.back()),
  KeyCommand(const ['q'], 'Quit', (c) => c.quit()),
];

/// The first key of the command labelled [label], for the menu.
String keyFor(String label) => keyCommands.firstWhere((c) => c.label == label).keys.first;

/// Turns key presses into the names above, putting `gg` together.
class KeyReader {
  static final _named = {
    LogicalKeyboardKey.arrowLeft: 'Left',
    LogicalKeyboardKey.arrowRight: 'Right',
    LogicalKeyboardKey.arrowUp: 'Up',
    LogicalKeyboardKey.arrowDown: 'Down',
    LogicalKeyboardKey.enter: 'Enter',
    LogicalKeyboardKey.numpadEnter: 'Enter',
    LogicalKeyboardKey.select: 'Enter',
    LogicalKeyboardKey.escape: 'Esc',
    LogicalKeyboardKey.goBack: 'Esc',
    LogicalKeyboardKey.space: 'Space',
    LogicalKeyboardKey.tab: 'Tab',
    LogicalKeyboardKey.f11: 'F11',
  };

  /// How long a first `g` waits for the second.
  static const _patience = Duration(milliseconds: 800);
  Duration? _firstG;

  /// The key's name, or null while waiting or if it has none here.
  String? read(KeyEvent event) {
    if (event is KeyUpEvent) return null;
    final keyboard = HardwareKeyboard.instance;
    // Leave the desktop's own shortcuts alone.
    if (keyboard.isControlPressed || keyboard.isAltPressed || keyboard.isMetaPressed) return null;
    final name = _named[event.logicalKey] ?? event.character;
    if (name == null || name.isEmpty) return null;
    if (name != 'g') {
      _firstG = null;
      return name;
    }
    final first = _firstG;
    if (first != null && event.timeStamp - first < _patience) {
      _firstG = null;
      return 'gg';
    }
    _firstG = event.timeStamp;
    return null;
  }
}

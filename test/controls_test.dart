import 'dart:async';
import 'dart:ui' show AppExitResponse, PointerDeviceKind;

import 'package:audio_analysis/audio_analysis.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foorier/src/audio/sound_source.dart';
import 'package:foorier/src/input/keymap.dart';
import 'package:foorier/src/state/providers.dart';
import 'package:foorier/src/state/visualizer_controller.dart';
import 'package:foorier/src/state/visualizer_state.dart';
import 'package:foorier/src/ui/gallery_panel.dart';
import 'package:foorier/src/ui/menu_panel.dart';
import 'package:foorier/src/visuals/palette.dart';
import 'package:foorier/src/visuals/scene.dart';

import 'helpers.dart';

void main() {
  late TestApp app;

  VisualizerState state() => app.container.read(visualizerProvider);
  VisualizerController controller() => app.container.read(visualizerProvider.notifier);

  Future<void> open(WidgetTester tester) async {
    app = TestApp();
    await tester.pumpWidget(app.widget);
    await tester.pump();
  }

  /// Lets timers run out, so none is left when the test ends.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 4));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> key(WidgetTester tester, LogicalKeyboardKey key, [String? character]) async {
    await tester.sendKeyDownEvent(key, character: character);
    await tester.sendKeyUpEvent(key);
    await tester.pump();
  }

  Future<void> type(WidgetTester tester, String letters) async {
    for (final c in letters.split('')) {
      final code = LogicalKeyboardKey(c.toLowerCase().codeUnitAt(0));
      await key(tester, code, c);
    }
  }

  testWidgets('h and l walk through the scenes and wrap around', (tester) async {
    await open(tester);
    await type(tester, 'll');
    expect(state().scene, 2);
    await type(tester, 'hhh');
    expect(state().scene, scenes.length - 1);
    await type(tester, 'gg');
    expect(state().scene, 0);
    await type(tester, 'G');
    expect(state().scene, scenes.length - 1);
    await key(tester, LogicalKeyboardKey.tab);
    expect(state().currentScene.group, SceneGroup.classics);
    await settle(tester);
  });

  testWidgets('a single g does nothing', (tester) async {
    await open(tester);
    await type(tester, 'lglg');
    expect(state().scene, 2);
    await settle(tester);
  });

  testWidgets('j and k change the sensitivity, exactly back to 100%', (tester) async {
    await open(tester);
    await type(tester, 'kk');
    expect(state().sensitivity, closeTo(1.44, 0.01));
    await type(tester, 'jj');
    expect(state().sensitivity, 1);
    await settle(tester);
  });

  testWidgets('f and Esc switch full screen', (tester) async {
    await open(tester);
    await type(tester, 'f');
    expect(app.window.fullscreen, isTrue);
    await key(tester, LogicalKeyboardKey.escape);
    expect(app.window.fullscreen, isFalse);
    await settle(tester);
  });

  testWidgets('r surprises and u brings the old mix back', (tester) async {
    await open(tester);
    controller().setLook(const Look(detail: 0.9));
    await type(tester, 'krrr');
    final sensitivity = state().sensitivity;
    expect(state().scene, isNot(0));
    expect(state().history, hasLength(3));
    await type(tester, 'uuu');
    expect(state().scene, 0);
    expect(state().palette, 0);
    expect(state().look.detail, 0.9);
    expect(state().sensitivity, sensitivity);
    await settle(tester);
  });

  testWidgets('m opens the menu, whose keys change values and close it', (tester) async {
    await open(tester);
    await type(tester, 'm');
    expect(find.byType(MenuPanel), findsOneWidget);
    await type(tester, 'jjl'); // Down to the colours, then one further.
    expect(state().palette, 1);
    expect(state().scene, 0, reason: 'l must not reach the picture behind the menu');
    await key(tester, LogicalKeyboardKey.escape);
    expect(find.byType(MenuPanel), findsNothing);
    await settle(tester);
  });

  testWidgets('every option of the menu can be reached and used by touch', (tester) async {
    await open(tester);
    await tester.tapAt(const Offset(500, 300));
    await tester.pump(const Duration(milliseconds: 500)); // No second tap came.
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tapAt(const Offset(36, 36));
    await tester.pump();
    expect(find.byType(MenuPanel), findsOneWidget);
    await tester.dragUntilVisible(
      find.text('Reduced motion'),
      find.byType(SingleChildScrollView),
      const Offset(0, -80),
      maxIteration: 40,
    );
    await tester.pump();
    await tester.tap(find.text('Reduced motion'));
    await tester.pump();
    expect(state().reducedMotion, isTrue);
    await tester.tapAt(const Offset(760, 300)); // Beside the menu.
    await tester.pump();
    expect(find.byType(MenuPanel), findsNothing);
    await settle(tester);
  });

  testWidgets('swipes change scene and sensitivity, a double tap full screen', (tester) async {
    await open(tester);
    await tester.flingFrom(const Offset(600, 300), const Offset(-300, 0), 1200);
    await tester.pump();
    expect(state().scene, 1);
    await tester.flingFrom(const Offset(400, 400), const Offset(0, -250), 1200);
    await tester.pump();
    expect(state().sensitivity, greaterThan(1));
    await tester.tapAt(const Offset(400, 300));
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(const Offset(400, 300));
    await tester.pump();
    expect(app.window.fullscreen, isTrue);
    await settle(tester);
  });

  testWidgets('the mouse does nothing', (tester) async {
    await open(tester);
    await tester.tapAt(const Offset(500, 300), kind: PointerDeviceKind.mouse);
    await tester.pump(const Duration(seconds: 1));
    await tester.tapAt(const Offset(36, 36), kind: PointerDeviceKind.mouse);
    await tester.pump(const Duration(seconds: 1));
    expect(state().panel, Panel.none);
    await settle(tester);
  });

  testWidgets('the gallery is walked with hjkl and picks with Enter', (tester) async {
    await open(tester);
    await type(tester, 'o');
    expect(find.byType(GalleryPanel), findsOneWidget);
    await type(tester, 'lj'); // 800 pixels wide: three columns.
    await key(tester, LogicalKeyboardKey.enter);
    expect(find.byType(GalleryPanel), findsNothing);
    expect(state().scene, 4);
    await settle(tester);
  });

  testWidgets('the first start goes full screen only after the last question', (tester) async {
    await open(tester);
    controller().open(Panel.welcome);
    await tester.pump();
    final answered = Completer<void>();
    app.capture.questions = answered.future;
    await tester.tap(find.text('The microphone'));
    await tester.pump();
    expect(state().panel, Panel.none);
    expect(state().fullscreen, false, reason: "Android's hint would cover its own question");
    answered.complete();
    await tester.pump();
    expect(state().fullscreen, true);
    await settle(tester);
  });

  Future<void> lifecycle(WidgetTester tester, List<AppLifecycleState> states) async {
    states.forEach(tester.binding.handleAppLifecycleStateChanged);
    await tester.pump();
  }

  const leave = [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused];
  const comeBack = [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed];

  testWidgets("Android's back on the first question looks around instead of leaving silence", (tester) async {
    await open(tester);
    controller().open(Panel.welcome);
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(state().panel, Panel.none);
    expect(state().source, SoundSource.demo);
    expect(app.engine.running, true);
    await settle(tester);
  });

  testWidgets('back closes any other panel', (tester) async {
    await open(tester);
    for (final panel in [Panel.menu, Panel.gallery, Panel.help]) {
      controller().open(panel);
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(state().panel, Panel.none);
    }
    expect(state().source, SoundSource.system);
    await settle(tester);
  });

  testWidgets('leaving at the first question asks it again next time', (tester) async {
    await open(tester);
    controller().open(Panel.welcome);
    await tester.pump();
    await lifecycle(tester, leave);
    expect(app.store.saved, isEmpty, reason: 'saved settings mean that this is not the first start');
    await lifecycle(tester, comeBack);
    expect(state().panel, Panel.welcome);
    await tester.tap(find.text('Just look around'));
    await tester.pump();
    await lifecycle(tester, leave);
    expect(app.store.saved, isNotEmpty);
    await lifecycle(tester, comeBack);
    await settle(tester);
  });

  testWidgets('closing the window right after a change keeps it', (tester) async {
    await open(tester);
    await type(tester, 'c');
    expect(app.store.saved, isEmpty, reason: 'saved only a moment later');
    expect(await tester.binding.handleRequestAppExit(), AppExitResponse.exit);
    expect(app.store.saved.single['palette'], palettes[1].name);
    await settle(tester);
  });

  testWidgets('choosing another picture ends a freeze', (tester) async {
    await open(tester);
    for (final keys in ['l', 'r', 'u', 'c']) {
      await key(tester, LogicalKeyboardKey.space);
      expect(state().frozen, true);
      await type(tester, keys);
      expect(state().frozen, false, reason: '$keys would name what is not shown');
    }
    await key(tester, LogicalKeyboardKey.space);
    await type(tester, 'k');
    expect(state().frozen, true, reason: 'sensitivity is no other picture');
    await settle(tester);
  });

  testWidgets('a frozen picture asks for no frames, and moves again at once', (tester) async {
    await open(tester);
    await key(tester, LogicalKeyboardKey.space);
    await tester.pump(const Duration(seconds: 3)); // The notice has faded.
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.binding.hasScheduledFrame, false);
    await key(tester, LogicalKeyboardKey.space);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 17));
    expect(tester.binding.hasScheduledFrame, true);
    await settle(tester);
  });

  testWidgets('a refused permission is explained and does not stop the app', (tester) async {
    await open(tester);
    await type(tester, 's');
    expect(app.capture.started, isNotEmpty);
    await settle(tester);
  });

  test('no key is bound twice', () {
    final all = [for (final c in keyCommands) ...c.keys];
    expect(all.toSet(), hasLength(all.length));
  });

  group('automatic changes', () {
    AudioFrame beat(int n) => AudioFrame()..beatNumber = n;

    test('wait for a beat, or four seconds without one', () {
      app = TestApp();
      controller().toggleAuto(AutoMode.rotate);
      for (var i = 0; i < 31; i++) {
        controller().onFrame(beat(0), 1);
      }
      expect(state().scene, 0, reason: 'due, but no beat yet');
      controller().onFrame(beat(1), 0.1);
      expect(state().scene, 1);
      for (var i = 0; i < 35; i++) {
        controller().onFrame(beat(1), 1);
      }
      expect(state().scene, 2);
    });

    test('shuffling leaves what is not about looks alone', () {
      app = TestApp();
      controller().toggleAuto(AutoMode.shuffle);
      final before = state();
      for (var i = 0; i < 400; i++) {
        controller().onFrame(beat(i), 1);
      }
      expect(state().turn, greaterThan(before.turn + 10));
      expect(state().sensitivity, before.sensitivity);
      expect(state().source, before.source);
      expect(state().fullscreen, before.fullscreen);
      expect(state().reducedMotion, before.reducedMotion);
      expect(state().history.length, lessThanOrEqualTo(20));
    });
  });
}

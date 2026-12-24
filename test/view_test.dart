// The whole app drawing for real, which needs the shaders:
// flutter test --enable-impeller
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foorier/src/state/providers.dart';
import 'package:foorier/src/visuals/visualizer_view.dart';

import 'helpers.dart';

void main() {
  testWidgets('the picture is drawn from the start, frozen, and drawn again', (tester) async {
    final app = TestApp(), controller = app.container.read(visualizerProvider.notifier);
    // As in main(), the shader can be there before the first frame.
    await tester.runAsync(
      () => app.container.read(shaderLibraryProvider).load(app.container.read(visualizerProvider).currentScene),
    );
    Future<void> seconds(double time) async {
      for (var i = 0; i < time * 60; i++) {
        await tester.pump(const Duration(microseconds: 16667));
      }
    }

    renderStats.fps = 0;
    // And then the first frame comes before anything has been laid out.
    await tester.pumpWidget(app.widget, phase: EnginePhase.build);
    await seconds(1.2);
    expect(renderStats.size, isNotEmpty);
    expect(renderStats.fps, closeTo(60, 2));

    controller.toggleFrozen();
    renderStats.fps = 0;
    await seconds(1.2);
    expect(renderStats.fps, 0);

    controller.toggleFrozen();
    await seconds(1.2);
    expect(renderStats.fps, closeTo(60, 2));

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  });
}

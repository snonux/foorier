import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foorier/src/visuals/frame_pacer.dart';

void main() {
  const refresh = Duration(microseconds: 8333); // 120 Hz.

  /// Lets [count] refreshes pass; frames come only where one was asked for.
  Future<void> refreshes(WidgetTester tester, int count) async {
    for (var i = 0; i < count; i++) {
      await tester.binding.delayed(refresh);
      if (tester.binding.hasScheduledFrame) await tester.pump();
    }
  }

  Future<(FramePacer, List<Duration>)> start(WidgetTester tester, double Function() wanted) async {
    await tester.pumpWidget(const SizedBox());
    final frames = <Duration>[];
    final pacer = FramePacer((now) {
      frames.add(now);
      return wanted();
    }, refreshGap: () => 1 / 120);
    addTearDown(pacer.dispose);
    pacer.start();
    return (pacer, frames);
  }

  testWidgets('every refresh, where that is wanted', (tester) async {
    final (pacer, frames) = await start(tester, () => 1 / 120);
    await refreshes(tester, 20);
    expect(frames, hasLength(20));
    pacer.dispose();
  });

  testWidgets('every other refresh asks for no frames in between', (tester) async {
    final (pacer, frames) = await start(tester, () => 1 / 60);
    await refreshes(tester, 20);
    expect(frames.length, closeTo(10, 1));
    pacer.dispose();
  });

  testWidgets('waking ends a long wait', (tester) async {
    final (pacer, frames) = await start(tester, () => 1);
    await refreshes(tester, 20);
    expect(frames, hasLength(1));
    pacer.wake();
    await refreshes(tester, 2);
    expect(frames, hasLength(2));
    pacer.dispose();
  });

  testWidgets('a frame that fails is not the last', (tester) async {
    var fail = true;
    final (pacer, frames) = await start(tester, () => fail ? throw StateError('no frame') : 1 / 120);
    await refreshes(tester, 1);
    expect(tester.takeException(), isStateError);
    fail = false;
    await refreshes(tester, 70);
    expect(frames.length, greaterThan(5));
    pacer.dispose();
  });

  testWidgets('nothing comes after dispose', (tester) async {
    final (pacer, frames) = await start(tester, () => 1 / 60);
    await refreshes(tester, 4);
    final before = frames.length;
    pacer.dispose();
    pacer.wake();
    await refreshes(tester, 20);
    expect(frames, hasLength(before));
  });
}

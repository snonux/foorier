import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:foorier/src/visuals/frame_governor.dart';

const wanted = 1 / 60;

/// Runs [seconds] on a device that needs [full] per frame at full resolution,
/// plus [fixed] whatever the resolution.
void run(FrameGovernor g, double seconds, {double full = 0, double fixed = 0}) {
  for (var t = 0.0; t < seconds;) {
    final frame = math.max(wanted, full * g.scale * g.scale + fixed);
    g.frame(frame, wanted);
    t += frame;
  }
}

void main() {
  test('a fast device goes up to full resolution and stays there', () {
    final g = FrameGovernor(start: 0.6);
    run(g, 30);
    expect(g.scale, 1);
  });

  test('a GPU three times too slow settles where frames are in time', () {
    final g = FrameGovernor();
    run(g, 10, full: 3 * wanted);
    expect(3 * g.scale * g.scale, lessThan(1.2));
    expect(g.scale, greaterThan(FrameGovernor.lowest));
  });

  test('a busy processor does not blur the picture', () {
    final g = FrameGovernor();
    run(g, 20, full: 0.1 * wanted, fixed: 2.5 * wanted);
    expect(g.scale, greaterThan(0.7));
  });

  test('it recovers when the device does', () {
    final g = FrameGovernor();
    run(g, 8, full: 4 * wanted);
    expect(g.scale, lessThan(0.7));
    run(g, 60);
    expect(g.scale, 1);
  });

  test('each screen is served at its own rate, up to about 60 a second', () {
    for (final (rate, gap) in [
      (60, 60),
      (59.94, 59.94),
      (90, 90),
      (120, 60),
      (144, 72),
      (50, 50),
      (48, 48),
      (40, 40),
    ]) {
      expect(frameGap(rate.toDouble()), closeTo(1 / gap, 1e-6), reason: '$rate Hz');
    }
    expect(frameGap(0), 1 / 60, reason: 'unknown');
  });

  test('a 48 Hz screen keeps its sharpness', () {
    final g = FrameGovernor();
    for (var i = 0; i < 48 * 60; i++) {
      g.frame(1 / 48, frameGap(48));
      expect(g.scale, 1);
    }
  });

  test('compiling at the start of a scene does not count', () {
    final g = FrameGovernor()..begin();
    for (var i = 0; i < 6; i++) {
      g.frame(0.1, wanted);
    }
    expect(g.scale, 1);
  });
}

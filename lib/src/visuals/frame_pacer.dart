import 'dart:async';

import 'package:flutter/scheduler.dart';

/// Asks for frames only when one is wanted. A Ticker asks for every refresh of
/// the screen, and Flutter then puts the whole window together again even if
/// nothing changed: on a 120 Hz phone half of that work was for nothing, and in
/// a frozen picture all of it.
class FramePacer {
  /// [onFrame] gets the frame's time and answers how many seconds later it wants
  /// the next one. [refreshGap] is the time between two refreshes.
  FramePacer(this.onFrame, {required this.refreshGap});

  final double Function(Duration now) onFrame;
  final double Function() refreshGap;

  final Stopwatch _sinceFrame = Stopwatch();
  Timer? _timer;
  int? _callback;
  bool _disposed = false;

  void start() => _request();

  /// Ends a wait early, because something changed.
  void wake() {
    if (_timer?.isActive ?? false) _request();
  }

  void _request() {
    _timer?.cancel();
    if (_disposed) return;
    _callback ??= SchedulerBinding.instance.scheduleFrameCallback(_run);
  }

  void _run(Duration now) {
    _callback = null;
    _sinceFrame
      ..reset()
      ..start();
    // Should a frame fail, try again soon rather than stand still for good.
    var wanted = 0.5;
    try {
      wanted = onFrame(now);
    } finally {
      _schedule(wanted);
    }
  }

  void _schedule(double wanted) {
    if (_disposed) return;
    final gap = refreshGap();
    // A request is answered at the next refresh. Asking shortly after the one
    // before the wanted one leaves most of a refresh for the timer to be late.
    final wait = wanted - 0.75 * gap;
    if (wanted < 1.2 * gap) return _request();
    final micros = (wait * 1e6).round() - _sinceFrame.elapsedMicroseconds;
    if (micros <= 0) return _request();
    _timer = Timer(Duration(microseconds: micros), _request);
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    if (_callback case final id?) SchedulerBinding.instance.cancelFrameCallbackWithId(id);
    _callback = null;
  }
}

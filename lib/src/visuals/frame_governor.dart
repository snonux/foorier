/// The seconds between frames to aim for on a screen of [refreshRate] Hz.
/// Screens of 120 Hz and more are drawn at half or less: twice the power would
/// hardly show. Laptops saving power go down to 48 or 40 Hz; anything far below
/// is no real rate but a display that does not tell.
double frameGap(double refreshRate) {
  if (refreshRate < 20) return 1 / 60;
  return refreshRate < 110 ? 1 / refreshRate : (refreshRate / 60).floor() / refreshRate;
}

/// Keeps the picture smooth by drawing fewer pixels when the device is too slow
/// and more again when it has room. Works from the time between frames, the one
/// thing that shows a slow GPU on every platform.
class FrameGovernor {
  FrameGovernor({double start = 1}) : _scale = start;

  static const double lowest = 0.35;

  /// A scene's first moments include compiling its shader, which has nothing to
  /// do with how fast it draws.
  static const double _settleTime = 0.6;

  double _scale;

  /// The share of the full resolution to draw at, on each side.
  double get scale => _scale;

  double _settling = _settleTime, _sum = 0, _smoothFor = 0, _sinceRaise = 1e9, _raiseAfter = 3, _hold = 0;
  int _count = 0;

  /// The scale and frame time before the last step down, until its effect is known.
  (double, double)? _before;

  /// Call when the scene comes on, also when it comes back.
  void begin() {
    _settling = _settleTime;
    _smoothFor = 0;
    _hold = 0;
    _before = null;
    _restartWindow();
  }

  void _restartWindow() {
    _sum = 0;
    _count = 0;
  }

  /// Takes the time since the last frame and the time a frame should take.
  void frame(double seconds, double wanted) {
    if (_settling > 0) {
      _settling -= seconds;
      return;
    }
    // A hiccup such as a window resize says nothing about the GPU.
    if (seconds > 0.25) return;
    _sum += seconds;
    _count++;
    _sinceRaise += seconds;
    _hold -= seconds;
    if (_sum < 0.5) return;
    final average = _sum / _count, measured = _sum;
    _restartWindow();
    if (average > wanted * 1.2) {
      _slow(average, average / wanted);
    } else {
      _before = null;
      _smoothFor += measured;
      if (_smoothFor >= _raiseAfter && _scale < 1) _raise();
    }
  }

  void _slow(double average, double times) {
    _smoothFor = 0;
    if (_hold > 0) return;
    if (_before case (final scale, final earlier) when average > earlier * 0.94) {
      // Fewer pixels did not help, so pixels are not the problem: a busy
      // processor, most likely. Go back to the sharper picture and wait.
      _scale = scale;
      _before = null;
      _hold = 6;
      return;
    }
    // Too soon after raising: that was too much, so wait longer the next time.
    if (_sinceRaise < 4) _raiseAfter = (_raiseAfter * 3).clamp(3, 240);
    if (_scale <= lowest) return;
    _before = (_scale, average);
    // Cost goes with the number of pixels, the square of the scale. Step down
    // boldly when far off, so a heavy scene settles within a second or two.
    _scale = (_scale * (times > 1.8 ? 0.72 : 0.87)).clamp(lowest, 1.0);
    _settling = 0.1; // Frames already under way are still the old size.
  }

  void _raise() {
    _smoothFor = 0;
    _sinceRaise = 0;
    _scale = (_scale * 1.12).clamp(lowest, 1.0);
    if (_scale > 0.97) _scale = 1;
  }
}

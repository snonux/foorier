import 'dart:io';

import 'package:flutter/services.dart';

/// The window's own matters: full screen and keeping the display awake. Linux
/// goes through linux/runner/my_application.cc, Android through Flutter and
/// MainActivity.kt.
class AppWindow {
  static const _channel = MethodChannel('org.snonux.foorier/window');

  /// Whether scenes may be drawn now. On Android there are moments without a
  /// surface, in which drawing one would crash: see MainActivity.kt.
  bool get canDraw => _canDraw;
  bool _canDraw = !Platform.isAndroid;

  /// Starts hearing from the platform. [onFullscreenChanged] is called when the
  /// window manager changes full screen by itself (Linux).
  void listen({required void Function(bool full) onFullscreenChanged}) {
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'fullscreenChanged':
          onFullscreenChanged(call.arguments as bool);
        case 'canDraw':
          _canDraw = call.arguments as bool;
      }
    });
  }

  Future<void> setFullscreen(bool full) async {
    if (Platform.isAndroid) {
      await SystemChrome.setEnabledSystemUIMode(full ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge);
    } else {
      await _channel.invokeMethod<void>('setFullscreen', full);
    }
  }

  Future<void> setKeepAwake(bool awake) => _channel.invokeMethod<void>('setKeepAwake', awake);

  Future<void> quit() => SystemNavigator.pop();
}

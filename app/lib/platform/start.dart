import 'dart:io';

import 'package:flutter/services.dart';

/// What the system knows about how the app was opened, and its own splash.
abstract final class Start {
  static const _channel = MethodChannel('all4one/start');

  /// How high the window is in pixels, with the system bars, when the app was opened from the home screen. 0 when it was
  /// a file, a notification or a media button, or when it was only in the background.
  static Future<int> plain() async {
    if (!Platform.isAndroid) return 0;
    try {
      return await _channel.invokeMethod<int>('plain') ?? 0;
    } on MissingPluginException {
      return 0;
    }
  }

  /// Ends when the system's splash is gone.
  static Future<void> seen() async {
    if (Platform.isAndroid) await _channel.invokeMethod<void>('seen').timeout(const Duration(milliseconds: 300), onTimeout: () {});
  }

  /// The system's splash of the next start takes the colours of this theme.
  static Future<void> theme(String name) async {
    if (Platform.isAndroid) await _channel.invokeMethod<void>('theme', name);
  }

  static const _window = MethodChannel('all4one/window');

  /// Gives the hidden window of a computer its size before the first frame is drawn for it.
  static Future<void> window(double w, double h, {bool max = false}) async {
    try {
      await _window.invokeMethod<void>('first', {'w': w.round(), 'h': h.round(), 'max': max});
    } on MissingPluginException {
      return;
    }
  }
}

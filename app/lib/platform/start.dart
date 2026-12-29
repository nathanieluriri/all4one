import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';

/// What the system knows about how the app was opened, and its own splash.
abstract final class Start {
  static const _channel = MethodChannel('all4one/start');

  /// How high the window is in pixels, with the system bars, when the app was opened from the home screen, or else 0.
  /// [called] when a file, a notification or something like it opened it, not when it comes back from the background.
  static Future<({int window, bool called})> opened() async {
    if (!Platform.isAndroid) return (window: 0, called: false);
    try {
      final high = await _channel.invokeMethod<int>('plain') ?? 0;
      return (window: max(0, high), called: high < 0);
    } on MissingPluginException {
      return (window: 0, called: false);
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

  /// True where the system can only show its dark splash, whatever the theme is.
  static Future<bool> dusk() async => Platform.isAndroid && (await _channel.invokeMethod<bool>('dusk').catchError((_) => false) ?? false);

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

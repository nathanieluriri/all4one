import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Light touches on the beat of what is seen. Only Android does anything with them, and only a phone that can.
abstract final class Haptic {
  static bool on = true;
  static final _last = Stopwatch();

  static void _do(Future<void> Function() touch) {
    if (!on || defaultTargetPlatform != TargetPlatform.android || _last.isRunning && _last.elapsedMilliseconds < 30) return;
    _last
      ..reset()
      ..start();
    touch();
  }

  /// A small thing moved on by one: a step, a key, a row.
  static void tick() => _do(HapticFeedback.selectionClick);

  /// Something landed.
  static void beat() => _do(HapticFeedback.lightImpact);
}

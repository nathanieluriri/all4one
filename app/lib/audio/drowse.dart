import 'dart:async';

import 'package:flutter/foundation.dart';

/// The last moments before the sleep timer stops the reading. The voice gets quieter, and what is on the screen goes
/// dark with it.
class Drowse extends ChangeNotifier {
  Drowse(this.left, this.loud);
  static const length = Duration(seconds: 20);

  /// Until the reading stops, or null when nothing ends it soon.
  final Duration? Function() left;

  /// Sets how loud the voice is, from 0 to 1.
  final void Function(double volume) loud;

  /// From 0, awake, to 1.
  double depth = 0;

  /// The timer has stopped the reading, and nobody has touched anything since.
  bool asleep = false;
  Timer? _beat;

  /// Called when the timer was set, or the reading began or stopped.
  void look({required bool playing, required bool timed}) {
    if (playing) asleep = false;
    if (!playing || !timed) {
      _beat?.cancel();
      _beat = null;
      if (!asleep) to(0);
      return;
    }
    _beat ??= Timer.periodic(const Duration(milliseconds: 200), (_) => _tick());
    _tick();
  }

  void _tick() {
    final ms = left()?.inMilliseconds;
    to(ms == null ? 0 : (1 - ms / length.inMilliseconds).clamp(0, 1));
  }

  void to(double d) {
    if (d == depth) return;
    depth = d;
    loud(1 - d);
    notifyListeners();
  }

  /// The reading has stopped by itself. The screen stays dark until [wake].
  void sleep() {
    asleep = true;
    _beat?.cancel();
    _beat = null;
    depth = 1;
    notifyListeners();
  }

  void wake() {
    if (!asleep && depth == 0) return;
    asleep = false;
    to(0);
  }

  @override
  void dispose() {
    _beat?.cancel();
    super.dispose();
  }
}

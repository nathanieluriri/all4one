import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// Keeps the screen on while reading. Some Linux desktops can't, which is fine.
void stayAwake(bool on) => unawaited(runZonedGuarded(() => WakelockPlus.toggle(enable: on), (e, _) => debugPrint('screen lock: $e')) ?? Future<void>.value());

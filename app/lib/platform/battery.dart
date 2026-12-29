import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

typedef Charge = ({int percent, bool charging});

abstract final class Battery {
  static const _channel = MethodChannel('all4one/work');

  /// Null where nothing needs to be saved: on a computer, or when it isn't known.
  static Future<Charge?> now() async {
    if (!Platform.isAndroid) return null;
    try {
      final m = await _channel.invokeMapMethod<String, Object?>('battery');
      if (m case {'percent': final int n, 'charging': final bool on}) return (percent: n, charging: on);
    } on PlatformException catch (e) {
      debugPrint('battery: $e');
    } on MissingPluginException {
      return null;
    }
    return null;
  }

  /// Whether work that nobody waits for should rest.
  static bool low(Charge? c) => c != null && c.percent < 15 && !c.charging;
}

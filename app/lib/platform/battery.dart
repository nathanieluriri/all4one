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

  /// Whether the device is so warm that it slows itself down.
  static Future<bool> hot() async {
    if (!Platform.isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('hot') ?? false;
    } on PlatformException catch (e) {
      debugPrint('battery: $e');
    } on MissingPluginException {
      return false;
    }
    return false;
  }

  /// Whether Android hands on what other devices call into the network.
  static Future<void> network(bool on) async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('network', {'on': on});
    } on Object catch (e) {
      debugPrint('network: $e');
    }
  }

  /// The page of the system where the reader lets an app work in the background.
  static Future<void> open() async {
    try {
      await _channel.invokeMethod<void>('batterySettings');
    } on Object catch (e) {
      debugPrint('battery: $e');
    }
  }

  /// Whether work that nobody waits for should rest.
  static bool low(Charge? c) => c != null && c.percent < 15 && !c.charging;
}

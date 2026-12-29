import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../audio/deck.dart';
import '../audio/voices.dart';
import 'app.dart';

/// Plays a few seconds of a voice, also before it was downloaded.
abstract final class Samples {
  static Deck? _deck;

  /// The voice that is heard now.
  static final now = ValueNotifier<String?>(null);

  static Future<void> toggle(Voice v) async {
    if (now.value == v.id) return stop();
    now.value = v.id;
    await app.sound.value?.pause();
    try {
      final f = File(p.join(app.dir, 'samples', '${v.id}.opus'));
      if (!f.existsSync()) {
        final data = await rootBundle.load('assets/voices/${v.id}.opus');
        await f.parent.create(recursive: true);
        await f.writeAsBytes(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes), flush: true);
      }
      final deck = _deck ??= MpvDeck()..done.listen((_) => now.value = null);
      if (now.value == v.id) await deck.open(f.path, speed: 1, play: true);
    } on Object catch (e) {
      debugPrint('sample ${v.id}: $e');
      now.value = null;
    }
  }

  static Future<void> stop() async {
    now.value = null;
    await _deck?.stop();
  }
}

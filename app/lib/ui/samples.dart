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

  static Future<void> toggle(Voice v) => play(v.id, () async {
        final f = File(p.join(app.dir, 'samples', '${v.id}.opus'));
        if (!f.existsSync()) {
          final data = await rootBundle.load('assets/voices/${v.id}.opus');
          await f.parent.create(recursive: true);
          await f.writeAsBytes(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes), flush: true);
        }
        return f.path;
      });

  /// Plays the file that [make] gives, or stops when [id] is heard already. False when there was nothing to hear.
  static Future<bool> play(String id, Future<String> Function() make) async {
    if (now.value == id) {
      await stop();
      return true;
    }
    now.value = id;
    await app.sound.value?.pause();
    try {
      final path = await make(), deck = _deck ??= MpvDeck()..done.listen((_) => now.value = null);
      if (now.value == id) await deck.open(path, speed: 1, play: true);
      return true;
    } on Object catch (e) {
      debugPrint('sample $id: $e');
      now.value = null;
      return false;
    }
  }

  static Future<void> stop() async {
    now.value = null;
    await _deck?.stop();
  }
}

import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:all4one/main.dart' as a4;
import 'package:all4one/ui/app.dart';
import 'package:all4one/ui/open.dart';
import 'package:all4one/ui/shell.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;

/// Plays a long audiobook for a while, so that the notifications can be looked
/// at from outside. It prints NOTES when they should be there.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('shows what is playing', timeout: const Timeout(Duration(minutes: 7)), (t) async {
    final dir = Directory.systemTemp.createTempSync('a4notes'), book = Directory(p.join(dir.path, 'Moby-Dick'))..createSync();
    for (final (n, name) in const ['Loomings', 'The Carpet-Bag', 'The Spouter-Inn', 'The Counterpane', 'Breakfast', 'The Street'].indexed) {
      File(p.join(book.path, '0${n + 1} $name.wav')).writeAsBytesSync(_hum(240 + n * 45));
    }
    Future<void> wait(int seconds) async {
      for (var i = 0; i < seconds * 20; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
    }

    await a4.main(['--data=${p.join(dir.path, 'data')}', '--no-welcome']);
    await wait(2);
    await importPaths([book.path]);
    final i = app.lib.everything.single;
    app.settings
      ..set('proPreview', true)
      ..set('buddy', 'inko')
      ..set('nudgeAt', 20 * 60);
    openBook(app.rootContext, i).ignore();
    await wait(4);
    await app.player.nextChapter();
    await app.player.seekInChapter(95000);
    await wait(3);
    debugPrint('artwork ${await app.live.artwork(i)}');
    if (Platform.isAndroid) {
      final soon = DateTime.now().add(const Duration(minutes: 1));
      await const MethodChannel('all4one/live').invokeMethod<void>('nudge', {
        'minute': soon.hour * 60 + soon.minute, 'done': false, 'title': 'Inko saved your place', 'text': '${i.title} · 34% read. A few pages keep the habit going.', 'picture': await app.live.banner(i), //
      });
    }
    debugPrint('NOTES');
    // No frames come while the app is in the background.
    await Future<void>.delayed(const Duration(seconds: 80));
    expect(app.player.playing, isTrue);
    await app.player.close();
  });
}

/// A quiet tone, eight thousand samples a second.
Uint8List _hum(int seconds) {
  final n = seconds * 8000, b = ByteData(44 + n);
  void word(int at, String s) => [for (var i = 0; i < 4; i++) b.setUint8(at + i, s.codeUnitAt(i))];
  word(0, 'RIFF');
  b.setUint32(4, 36 + n, Endian.little);
  word(8, 'WAVE');
  word(12, 'fmt ');
  b
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, 1, Endian.little)
    ..setUint16(22, 1, Endian.little)
    ..setUint32(24, 8000, Endian.little)
    ..setUint32(28, 8000, Endian.little)
    ..setUint16(32, 1, Endian.little)
    ..setUint16(34, 8, Endian.little);
  word(36, 'data');
  b.setUint32(40, n, Endian.little);
  for (var i = 0; i < n; i++) {
    b.setUint8(44 + i, 128 + (sin(i * .17) * 6).round());
  }
  return b.buffer.asUint8List();
}

import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:all4one/audio/deck.dart';
import 'package:all4one/audio/voices.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart' show MediaKit;
import 'package:path/path.dart' as p;

void main() {
  late Directory dir;
  setUp(() {
    MediaKit.ensureInitialized();
    dir = Directory.systemTemp.createTempSync('a4deck');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  String tone(String name, int ms, {double pitch = 220}) {
    final out = p.join(dir.path, '$name.flac');
    keepClip(out, Float32List.fromList([for (var i = 0; i < ms * 24; i++) .2 * sin(i * pitch * 2 * pi / 24000)]), 24000);
    return out;
  }

  test('the player goes on into the next file by itself, and tells when', () async {
    final d = MpvDeck(), files = [tone('a', 700), tone('b', 600, pitch: 330), tone('c', 500, pitch: 440)], watch = Stopwatch()..start(), at = <int>[];
    var n = 0;
    d.done.listen((_) async {
      at.add(watch.elapsedMilliseconds);
      if (++n == files.length) return;
      await d.open(files[n], speed: 1, play: true);
      await d.queue(n + 1 < files.length ? files[n + 1] : null);
    });
    await d.open(files[0], speed: 1, play: true);
    await d.queue(files[2]);
    await d.queue(files[1]);
    while (n < files.length) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
      if (watch.elapsed.inSeconds > 20) fail('stopped after $at');
    }
    expect(d.ended, isTrue);
    expect(at[1] - at[0], inInclusiveRange(250, 900));
    expect(at[2] - at[1], inInclusiveRange(200, 800));
    await d.dispose();
  });

  test('an old WAV and a new FLAC both play', () async {
    final d = MpvDeck(), wav = p.join(dir.path, 'old.wav');
    writeWav(wav, Float32List(12000), 24000);
    for (final f in [wav, tone('new', 500)]) {
      await d.open(f, speed: 2, play: true);
      await d.done.first.timeout(const Duration(seconds: 10));
      expect((await readClip(f)).ms, 500);
    }
    await d.dispose();
  });

  for (final speed in [1.0, 3.0]) {
    test('a file is over when all of it was heard, and a breath comes before the next, at $speed', () async {
      final d = MpvDeck(), a = tone('a', 2400), b = tone('b', 1800, pitch: 330), watch = Stopwatch()..start();
      // Where the ear is, from what the player last said.
      var zero = 0.0, seen = <int>[];
      d.position.listen((ms) {
        seen.add(ms);
        if (ms > 0) zero = watch.elapsedMilliseconds - ms / speed;
      });
      Future<double> over() async {
        await d.done.first.timeout(const Duration(seconds: 10));
        return watch.elapsedMilliseconds - zero;
      }

      await d.open(a, speed: speed, play: true);
      // The last word counts, and the ones before are void, also when nobody waits for them.
      unawaited(d.queue(a));
      unawaited(d.queue(null));
      unawaited(d.queue(b, breath: const Duration(milliseconds: 600)));
      expect(await over(), inInclusiveRange(3000 / speed - 25, 3000 / speed + 500), reason: 'the breath belongs to the wait');
      expect(d.ended, isFalse);
      seen.clear();
      await d.open(b, speed: speed, play: true);
      await d.queue(null);
      expect(await over(), inInclusiveRange(1800 / speed - 25, 1800 / speed + 500));
      expect((d.ended, seen.first < 400), (true, true));
      await d.dispose();
    });
  }

  test('Pause in the breath stays there', () async {
    final d = MpvDeck(), files = [tone('a', 600), tone('b', 600)];
    var n = 0;
    d.done.listen((_) => n++);
    await d.open(files[0], speed: 1, play: true);
    await d.queue(files[1], breath: const Duration(milliseconds: 1500));
    await Future<void>.delayed(const Duration(milliseconds: 1300));
    await d.pause();
    await Future<void>.delayed(const Duration(milliseconds: 1800));
    expect(n, 0);
    await d.play();
    await d.done.first.timeout(const Duration(seconds: 5));
    expect(n, 1);
    await d.dispose();
  });
}

import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:all4one/audio/flac.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

final _has = Process.runSync(Platform.isWindows ? 'where' : 'which', ['ffmpeg']).exitCode == 0;

void main() {
  final dice = Random(4);
  Int16List of(int n, num Function(int i) f) => Int16List.fromList([for (var i = 0; i < n; i++) f(i).round().clamp(-32768, 32767)]);
  var hum = 0.0;
  final signals = <String, Int16List>{
    'silence': Int16List(10000),
    'one value': of(5000, (_) => -1234),
    'one sample': of(1, (_) => 77),
    'two samples': of(2, (i) => i * 300),
    'five samples': of(5, (i) => i * i * 900 - 32768),
    'exactly a block': of(4096, (i) => 9000 * sin(i / 9)),
    'a block and one': of(4097, (i) => 9000 * sin(i / 9)),
    'a ramp': of(12000, (i) => i * 3 - 18000),
    'a curve': of(12000, (i) => i * i / 5000),
    'a sine': of(48000, (i) => 32767 * sin(i / 20)),
    'the loudest square': of(9999, (i) => i ~/ 7 % 2 == 0 ? 32767 : -32768),
    'the loudest noise': of(20000, (_) => dice.nextInt(65536) - 32768),
    'quiet noise': of(20000, (_) => dice.nextInt(5) - 2),
    'clicks in silence': of(30000, (i) => i % 5000 == 77 ? -32768 : 0),
    'something like a voice': of(100000, (i) => (hum = hum * .97 + (dice.nextDouble() - .5) * 900) * (1 + sin(i / 4000)) + 4000 * sin(i / 30) * max(0, sin(i / 9000))),
  };
  for (var i = 0; i < 24; i++) {
    signals['dice $i'] = of(1 + dice.nextInt(20000), (_) => (dice.nextInt(2 << dice.nextInt(16)) - (1 << dice.nextInt(15))));
  }

  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('a4flac'));
  tearDown(() => dir.deleteSync(recursive: true));

  Int16List back(Uint8List flac, int rate) {
    final f = File(p.join(dir.path, 'a.flac'))..writeAsBytesSync(flac), out = p.join(dir.path, 'a.raw');
    final r = Process.runSync('ffmpeg', ['-v', 'error', '-err_detect', 'crccheck+explode', '-xerror', '-y', '-i', f.path, '-f', 's16le', out]);
    expect((r.exitCode, '${r.stderr}'), (0, ''));
    final rates = Process.runSync('ffprobe', ['-v', 'error', '-show_entries', 'stream=sample_rate,channels', '-of', 'csv=p=0', f.path]);
    if (rates.exitCode == 0) expect('${rates.stdout}'.trim(), '$rate,1');
    return Int16List.sublistView(File(out).readAsBytesSync());
  }

  for (final e in signals.entries) {
    test('${e.key} comes back bit for bit', () {
      for (final rate in const [24000, 44100]) {
        expect(listEquals(back(flacOf(e.value, rate), rate), e.value), isTrue, reason: '$rate');
      }
    }, skip: _has ? null : 'ffmpeg is not here');
  }

  test('long recordings count their blocks past two bytes', () {
    final long = of(4096 * 2100 + 5, (i) => 500 * sin(i / 11));
    expect(listEquals(back(flacOf(long, 24000), 24000), long), isTrue);
  }, skip: _has ? null : 'ffmpeg is not here');

  test('the file holds the sum of its samples', () {
    final x = signals['a sine']!, f = flacOf(x, 24000);
    expect(f.sublist(26, 42), md5.convert(Uint8List.sublistView(x)).bytes);
  });

  test('it saves space', () {
    expect(flacOf(signals['silence']!, 24000).length, lessThan(100));
    expect(flacOf(signals['something like a voice']!, 24000).length, lessThan(200000 * .75));
    expect(flacOf(signals['the loudest noise']!, 24000).length, lessThan(40000 * 1.01));
  });
}

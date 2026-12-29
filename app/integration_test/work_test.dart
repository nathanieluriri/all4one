import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:all4one/audio/packs.dart';
import 'package:all4one/audio/speech.dart' show Why;
import 'package:all4one/main.dart' as a4;
import 'package:all4one/platform/battery.dart';
import 'package:all4one/platform/work.dart';
import 'package:all4one/ui/app.dart';
import 'package:all4one/ui/ebook_reader.dart';
import 'package:all4one/ui/shell.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;

import 'fixtures.g.dart';

/// A small pack with names that start with "./", like the punctuation pack.
final _small = base64Decode('QlpoOTFBWSZTWROlB9YAAGt/hMqAAUBAA/+AAAIBAGYCnsAAAIAIIACVBKjUaGQAyYgAJJBNNT1NGRoGNJtLVVMsHkEgK3ISRieJTC8pFxcHYYSBwmUh0IcOMfke8XY0UYCwCU7QL4xKtnalFZNKUQJFF+cYQiUL5zZHwzCu/l4cA8NxgkVP4feCJZjoaWM7LHqJByLuSKcKEgJ0oPrA');

/// Starts long jobs, and a book that has to wait for its voice, and waits for somebody outside to press Home, look at the
/// notification, press Stop, and open the book that is ready. Each line that
/// starts with WORK says what to do next.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized()..framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('goes on when the reader leaves', timeout: const Timeout(Duration(minutes: 35)), (t) async {
    final dir = Directory.systemTemp.createTempSync('a4work');
    Future<void> wait(int seconds) async {
      for (var i = 0; i < seconds * 20; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
    }

    // No frames come while the app is in the background.
    Future<void> until(String what, bool Function() done, {int seconds = 180}) async {
      final end = DateTime.now().add(Duration(seconds: seconds));
      while (!done()) {
        if (DateTime.now().isAfter(end)) fail('Waited $seconds s for: $what');
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
      debugPrint('ok: $what');
    }

    bool away() => const {AppLifecycleState.paused, AppLifecycleState.hidden}.contains(WidgetsBinding.instance.lifecycleState);

    final big = Uint8List(4 << 20), http = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    http.listen((r) async {
      final data = r.uri.path == '/big' ? big : _small, step = data.length ~/ 300;
      r.response.contentLength = data.length;
      r.response.bufferOutput = false;
      try {
        for (var i = 0; i < data.length; i += max(1, step)) {
          r.response.add(data.sublist(i, min(data.length, i + max(1, step))));
          await Future<void>.delayed(Duration(milliseconds: r.uri.path == '/big' ? 2000 : 100));
        }
        await r.response.close();
      } on Object {
        // Stop closes the connection.
      }
    });
    Pack pack(String id, List<int> data) => Pack(id, id, 'http://127.0.0.1:${http.port}/$id', data.length, '${sha256.convert(data)}', const ['words.txt']);
    final slow = pack('big', big), small = pack('small', _small);

    await a4.main(['--data=${p.join(dir.path, 'data')}', '--no-welcome']);
    await wait(2);
    final book = File(p.join(dir.path, 'tiny.epub'))..writeAsBytesSync(base64Decode(fixtures['tiny.epub']!));
    final sound = File(p.join(dir.path, 'hum.wav'))..writeAsBytesSync(_hum(20 * 60));
    await importPaths([book.path, sound.path]);
    final epub = app.lib.everything.firstWhere((i) => i.fmt == 'epub'), audio = app.lib.everything.firstWhere((i) => i.isAudio);
    debugPrint('battery: ${await Battery.now()}');

    app.packs.download(Pack.ears).ignore();
    await until('the speech model is downloaded', () => app.packs.ready(Pack.ears), seconds: 600);

    app.packs.download(Pack.quick).ignore();
    await until('the voice is downloaded', () => app.packs.ready(Pack.quick), seconds: 600);
    final n = app.narrator, s = n.speech;
    await until('the voice was tried out', () => s.fitting == null, seconds: 300);
    app.settings
      ..set('voice', 'q_tobi')
      ..set('speechAhead', '2');
    final long = File(p.join(dir.path, 'long.md'))..writeAsStringSync('# Long\n\n${[for (var i = 0; i < 90; i++) 'Walker number $i went down to the river, looked at the water for a while, and came home again.'].join('\n\n')}\n');
    await importPaths([long.path]);
    app.use(n);
    unawaited(n.start(app.lib.everything.firstWhere((i) => i.fmt == 'md')));
    await until('the book waits for its voice', () => s.waiting);

    final heard = <double>[], got = <double>[];
    var smallCame = false;
    app.matcher.addListener(() {
      final v = RegExp(r'(\d+)%').firstMatch(app.matcher.busy(audio, 0) ?? '')?[1];
      if (v != null && away()) heard.add(int.parse(v) / 100);
    });
    app.packs.addListener(() {
      if (app.packs.progress(slow) case final s? when away()) got.add(s.part);
      if (app.packs.ready(small) && away()) smallCame = true;
    });
    app.matcher.ask(audio, null, 0).ignore();
    final small1 = app.packs.download(small), big1 = app.packs.download(slow);
    await wait(1);
    expect(app.packs.progress(small), isNotNull);

    debugPrint('WORK HOME');
    // A computer has nobody outside, so there the test plays that part.
    if (!Platform.isAndroid) [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused].forEach(binding.handleAppLifecycleStateChanged);
    await until('the app is in the background', away);
    await until('a pack was fetched, checked and unpacked there', () => smallCame, seconds: 120);
    expect(await small1, isTrue);
    await until('the reading began by itself', () => n.playing && !n.waiting && n.sentenceMs > 0, seconds: 300);
    final said = n.sentence;
    await until('it goes on to the next sentence', () => n.sentence != said, seconds: 60);
    expect(away(), isTrue);
    expect(s.why, Why.start);
    await n.close();
    final at = got.last;
    await Future<void>.delayed(const Duration(seconds: 40));
    debugPrint('download went from $at to ${got.last}, matching from ${heard.firstOrNull} to ${heard.lastOrNull}');
    expect(got.last - at, greaterThan(.03), reason: 'the download goes on in the background');
    expect(heard.toSet().length, greaterThan(1), reason: 'so does the matching');

    debugPrint('WORK STOP');
    if (!Platform.isAndroid) Work.stopAll();
    await until('Stop was pressed', () => app.packs.progress(slow) == null, seconds: 400);
    expect(await big1, isFalse);
    expect(app.packs.error(slow), isNull);
    await until('nothing works any more', () => Work.jobs.isEmpty, seconds: 60);

    if (Platform.isAndroid) {
      await app.live.ready(epub);
      debugPrint('WORK OPEN');
      await until('the app is back', () => !away(), seconds: 120);
      for (var i = 0; i < 30 && find.byType(EbookReader).evaluate().isEmpty; i++) {
        await wait(1);
      }
      expect(find.byType(EbookReader), findsOneWidget);
      debugPrint('ok: the notification opened the book');
      // Somebody outside takes a picture of it.
      await wait(10);
    }
    if (!Platform.isAndroid) [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed].forEach(binding.handleAppLifecycleStateChanged);
    await http.close(force: true);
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

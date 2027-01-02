import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:all4one/audio/flac.dart';
import 'package:all4one/audio/join.dart';
import 'package:all4one/audio/tally.dart';
import 'package:all4one/audio/voices.dart';
import 'package:all4one/data/importer.dart';
import 'package:all4one/formats/audio_meta.dart';
import 'package:all4one/platform/files.dart';
import 'package:all4one/ui/app.dart';
import 'package:all4one/ui/keep.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

/// One file made of many sentences: an outside program must read every sample of it.
void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('a4join'));
  tearDown(() => dir.deleteSync(recursive: true));
  final ffmpeg = Process.runSync('which', ['ffmpeg']).exitCode == 0;

  Int16List sound(int n, int seed) {
    final r = Random(seed);
    return Int16List.fromList([for (var i = 0; i < n; i++) (sin(i / (9 + seed % 7)) * 9000 + r.nextInt(400)).round()]);
  }

  test('sentences become one audiobook with its chapters, and no sample is lost', () async {
    const rate = 24000, gap = rate * 7 ~/ 10;
    final lengths = [5000, 4096, 1, 8192 + 7, 24000, 300, 70000, 12345], files = <String>[], want = <int>[];
    for (final (i, n) in lengths.indexed) {
      final x = sound(n, i);
      if (i == 4) want.addAll(List.filled(gap, 0));
      if (i == 1) {
        final h = ByteData(44)..setUint32(24, rate, Endian.little);
        files.add(p.join(dir.path, '$i.wav'));
        File(files.last).writeAsBytesSync([...h.buffer.asUint8List(), ...Uint8List.sublistView(x)]);
      } else {
        files.add(p.join(dir.path, '$i.flac'));
        File(files.last).writeAsBytesSync(flacOf(x, rate));
      }
      final rest = n % 4096;
      want.addAll(x.take(rest < 16 ? n - rest : n));
    }
    final out = p.join(dir.path, 'all.flac'), seen = <double>[];
    final cover = File(p.join(dir.path, 'c.png'))..writeAsBytesSync(base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAIAAAD91JpzAAAAEElEQVR4nGP4z8AARAwQCgAf7gP9i18U1AAAAABJRU5ErkJggg=='));
    final ms = await joinFlac((files: files, chapters: [(0, 'Loomings'), (4, 'Ọjọ́ tuntun')], tags: {'TITLE': 'Moby Dick', 'ARTIST': 'Herman Melville'}, cover: cover.path, out: out), onPart: seen.add);
    expect(ms, want.length * 1000 ~/ rate);
    expect(File('$out.part').existsSync(), isFalse);

    final info = await readAudio(out);
    expect((info.title, info.artist, info.durationMs), ('Moby Dick', 'Herman Melville', ms));
    expect([for (final c in info.chapters) c.title], ['Loomings', 'Ọjọ́ tuntun']);
    final second = (5000 + 4096 + 8192 + gap) * 1000 ~/ rate;
    expect(info.chapters.last.startMs, second);
    expect(info.cover, cover.readAsBytesSync());

    if (!ffmpeg) return;
    final raw = await Process.run('ffmpeg', ['-v', 'error', '-i', out, '-map', '0:a', '-f', 's16le', '-'], stdoutEncoding: null);
    expect(raw.stderr, isEmpty);
    expect(Int16List.sublistView(Uint8List.fromList(raw.stdout as List<int>)), want);
    final late = await Process.run('ffmpeg', ['-v', 'error', '-ss', '3', '-i', out, '-map', '0:a', '-f', 's16le', '-'], stdoutEncoding: null);
    expect(Int16List.sublistView(Uint8List.fromList(late.stdout as List<int>)), want.skip(3 * rate).toList());
  });

  test('a long book is numbered and found right all the way', () async {
    const rate = 24000;
    final files = <String>[];
    for (var i = 0; i < 6; i++) {
      files.add(p.join(dir.path, '$i.flac'));
      File(files.last).writeAsBytesSync(flacOf(sound(rate * 3 + i * 111, i), rate));
    }
    final many = [for (var n = 0; n < 600; n++) files[n % 6]], out = p.join(dir.path, 'long.flac');
    final watch = Stopwatch()..start();
    final ms = await joinFlac((files: many, chapters: [for (var n = 0; n < 600; n += 50) (n, 'Chapter ${n ~/ 50 + 1}')], tags: const {}, cover: null, out: out));
    printOnFailure('${watch.elapsedMilliseconds} ms for ${ms ~/ 60000} minutes');
    expect((await readAudio(out)).chapters, hasLength(12));
    if (!ffmpeg) return;
    final r = await Process.run('ffmpeg', ['-v', 'error', '-xerror', '-i', out, '-f', 'null', '-']);
    expect((r.exitCode, r.stderr), (0, ''));
    final x = await Process.run('ffmpeg', ['-v', 'error', '-ss', '${ms / 1000 - 1}', '-i', out, '-f', 's16le', '-'], stdoutEncoding: null);
    expect((x.stdout as List<int>).length / 2 / rate, closeTo(1, .01));
  });

  test('a broken sentence leaves nothing half done', () async {
    final a = p.join(dir.path, 'a.flac'), out = p.join(dir.path, 'all.flac'), b = flacOf(sound(9000, 1), 24000);
    File(a).writeAsBytesSync(b.sublist(0, b.length - 500));
    await expectLater(joinFlac((files: [a], chapters: [(0, 'One')], tags: const {}, cover: null, out: out)), throwsFormatException);
    expect(File(out).existsSync() || File('$out.part').existsSync(), isFalse);
  });

  test('a copy lands in the one4all folder, and never on top of another', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    PathProviderPlatform.instance = _Here(dir.path);
    final from = File(p.join(dir.path, 'x.epub'))..writeAsStringSync('one'), name = Files.nameOf('What? A "title": 1/2...', 'epub');
    expect(name, 'What A title 1 2.epub');
    final folder = await Files.keep(from.path, name);
    expect(folder, p.join(dir.path, 'one4all'));
    from.writeAsStringSync('two');
    await Files.keep(from.path, name);
    expect({for (final f in Directory(folder!).listSync().cast<File>()) p.basename(f.path): f.readAsStringSync()}, {'What A title 1 2.epub': 'one', 'What A title 1 2 (2).epub': 'two'});
    expect(Files.nameOf('...', 'flac'), 'one4all.flac');
  });

  test('a book that a voice has read becomes an audiobook in that folder', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    PathProviderPlatform.instance = _Here(dir.path);
    app = App.open(p.join(dir.path, 'app'));
    final b = StringBuffer('<?xml version="1.0" encoding="utf-8"?><FictionBook xmlns="http://www.gribuser.ru/xml/fictionbook/2.0"><description><title-info><book-title>The long way home</book-title><lang>en</lang></title-info></description><body>');
    for (var c = 1; c <= 3; c++) {
      b.write('<section><title><p>Chapter $c</p></title><p>It rains.</p><p>Sentence one of chapter $c.</p></section>');
    }
    final f = File(p.join(dir.path, 'b.fb2'))..writeAsStringSync('$b</body></FictionBook>');
    final book = (await Importer(app.lib).add([f.path])).added.single, voice = quickVoices.first;
    final lines = (await app.tally.lines(book, voice, 'en'))!, to = Directory(p.join(app.dir, 'speech', book.id))..createSync(recursive: true);
    for (final Line(:name) in lines.all) {
      File(p.join(to.path, '$name.flac')).writeAsBytesSync(flacOf(sound(24000, 3), 24000));
      File(p.join(to.path, '$name.flac.json')).writeAsStringSync('{"ms":1000}');
    }
    await app.tally.count(book);
    await keepSpoken(book, app.tally.of(book).firstWhere((c) => c.voice == voice.id));
    final made = Directory(p.join(dir.path, 'one4all')).listSync().single as File, info = await readAudio(made.path);
    expect(p.basename(made.path), startsWith('The long way home ('));
    expect([for (final c in info.chapters) c.title], ['Chapter 1', 'Chapter 2', 'Chapter 3']);
    expect(info.durationMs, lines.all.length * 1000 + 1400);
    expect(Directory(p.join(app.dir, 'joining')).existsSync(), isFalse);
    app.store.close();
  });
}

class _Here extends PathProviderPlatform {
  _Here(this.path);
  final String path;
  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}

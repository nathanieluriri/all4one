import 'dart:io';

import 'package:all4one/formats/audio_meta.dart';
import 'package:all4one/formats/comic.dart';
import 'package:all4one/formats/unpack.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('a4'));
  tearDown(() => tmp.deleteSync(recursive: true));

  void check(ComicBook c) {
    expect(c.pages, ['p1.jpg', 'p2.jpg', 'p10.jpg']);
    expect(c.meta.title, 'Little Tests');
    expect(c.meta.author, 'W. McCay');
    expect(c.rightToLeft, isTrue);
  }

  test('CBZ opens in natural page order with its details', () async {
    final c = await ComicBook.open('test/fixtures/tiny.cbz');
    check(c);
    expect((await c.page(2)).sublist(0, 2), [0xff, 0xd8]);
    await c.close();
  });

  for (final ext in ['cb7', 'cbt']) {
    test('$ext is repacked without losing a byte', () async {
      final out = '${tmp.path}/x.cbz';
      await repackComic('test/fixtures/tiny.$ext', out);
      final a = await ComicBook.open(out), b = await ComicBook.open('test/fixtures/tiny.cbz');
      check(a);
      for (var i = 0; i < 3; i++) {
        expect(await a.page(i), await b.page(i));
      }
      expect(Directory('$out.parts').existsSync(), isFalse);
    });
  }

  test('RAR 4 files unpack, stored and best', () async {
    var names = await unpackArchive('test/fixtures/v4.rar', '${tmp.path}/a', ends: '.txt');
    expect(names, contains('testdir/test.txt'));
    expect(File('${tmp.path}/a/0').readAsStringSync(), 'test text document\r\n');
    names = await unpackArchive('test/fixtures/v4-best.rar', '${tmp.path}/b', ends: '.html');
    final html = File('${tmp.path}/b/0').readAsStringSync();
    expect(html.length, 20111);
    expect(html.trimRight(), endsWith('</HTML>'));
  });

  test('RAR 5 solid files unpack', () async {
    final names = await unpackArchive('test/fixtures/v5-solid.rar', '${tmp.path}/c', ends: '.bin');
    expect(names, ['test1.bin', 'test2.bin', 'test3.bin', 'test4.bin']);
    expect(File('${tmp.path}/c/3').lengthSync(), 4096);
  });

  test('a damaged archive says so', () async {
    final bad = File('${tmp.path}/bad.cbr')..writeAsBytesSync([...'Rar!\x1a\x07\x00'.codeUnits, ...List.filled(200, 7)]);
    expect(repackComic(bad.path, '${tmp.path}/bad.cbz'), throwsFormatException);
  });

  test('files are recognised by content', () async {
    expect(await sniff('test/fixtures/tiny.cbz'), 'zip');
    expect(await sniff('test/fixtures/v4.rar'), 'rar');
    expect(await sniff('test/fixtures/tiny.cb7'), '7z');
    expect(await sniff('test/fixtures/tiny.cbt'), 'tar');
    expect(await sniff('test/fixtures/tiny.azw3'), 'mobi');
  });

  test('MP3 details', () async {
    final a = await readAudio('test/fixtures/tiny.mp3');
    expect((a.title, a.artist, a.album, a.track), ('Chapter 1', 'Herman Melville', 'Moby-Dick', 1));
    expect(a.cover!.sublist(1, 4), 'PNG'.codeUnits);
    expect(a.durationMs, closeTo(4200, 900));
  });

  test('M4B details and chapters', () async {
    final a = await readAudio('test/fixtures/tiny.m4b');
    expect((a.title, a.artist, a.year), ('Tiny Audio', 'Jane Austen', 1813));
    expect(a.chapters.map((c) => (c.title, c.startMs)), [('Opening', 0), ('Caf\u00e9 scene', 1500)]);
    expect(a.cover, isNotNull);
    expect(a.durationMs, closeTo(4200, 900));
  });
}

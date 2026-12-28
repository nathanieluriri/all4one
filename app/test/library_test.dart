import 'dart:io';

import 'package:all4one/data/db.dart';
import 'package:all4one/data/importer.dart';
import 'package:all4one/data/library.dart';
import 'package:all4one/data/models.dart';
import 'package:all4one/data/settings.dart';
import 'package:all4one/data/stats.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  Library open() {
    final store = Store(p.join(dir.path, 'a.db'));
    return Library(store, p.join(dir.path, 'books'), Settings(store));
  }

  String fx(String n) => p.absolute('test/fixtures/$n');
  setUp(() => dir = Directory.systemTemp.createTempSync('a4lib'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('imports every kind, refuses copies and bad files, and keeps it all after a restart', () async {
    var lib = open();
    File(p.join(dir.path, 'bad.epub')).writeAsStringSync('not a book');
    File(p.join(dir.path, 'x.acsm')).writeAsStringSync('ticket');
    final r = await Importer(lib).add([
      for (final f in Directory('test/fixtures').listSync().whereType<File>().where((f) => p.basename(f.path).startsWith('tiny'))) p.absolute(f.path),
      p.join(dir.path, 'bad.epub'),
      p.join(dir.path, 'x.acsm'),
    ]);
    for (final f in r.failed) {
      printOnFailure('$f');
    }
    expect(r.failed.map((f) => f.$1), unorderedEquals(['bad.epub', 'x.acsm']));
    expect(r.added.map((i) => i.kind).toSet(), containsAll([Kind.ebook, Kind.comic, Kind.audio]));
    for (final i in r.added) {
      expect(i.units, greaterThan(0), reason: i.fmt);
      expect(File(lib.path(i)).existsSync(), isTrue, reason: i.fmt);
    }
    final again = await Importer(lib).add([for (final f in Directory('test/fixtures').listSync()) if (p.basename(f.path).startsWith('tiny')) p.absolute(f.path)]);
    expect(again.already, hasLength(r.added.length));
    expect(again.added, isEmpty);

    final book = r.added.firstWhere((i) => i.fmt == 'epub');
    lib.moveTo(book, place: {'s': 1, 'o': 7}, progress: 0.4, unit: 1);
    lib.putSaved(Saved(id: 'h', item: book.id, kind: MarkKind.highlight, place: {'s': 1, 'o': 2, 'e': 9}, at: .3, text: 'words', createdAt: DateTime(2026)));
    final tab = lib.addTab('Kids');
    lib.placeInTabs([book.id], {tab.id});
    lib.addSession(Session(id: 's', item: book.id, fmt: 'epub', act: Act.read, start: clock(), seconds: 600, from: 0, to: .4));
    lib.store.close();

    lib = open();
    expect(lib.everything, hasLength(r.added.length));
    final back = lib[book.id]!;
    expect(back.place, {'s': 1, 'o': 7});
    expect(back.progress, 0.4);
    expect(back.status, Status.reading);
    expect(lib.savedIn(back).single.text, 'words');
    expect(lib.inTab(lib.tabs.firstWhere((t) => t.name == 'Kids')).single.id, book.id);
    expect(lib.inTab(lib.tabs.firstWhere((t) => t.id == 'unsorted')).any((i) => i.id == book.id), isFalse);
    expect(Stats(lib).read, 600);
    expect(Stats(lib).streak, 1);
    expect(BookStats(lib, back).leftReading, closeTo(900, 1));

    await lib.remove([book.id]);
    expect(Directory(p.join(dir.path, 'books', book.id)).existsSync(), isFalse);
    lib.store.close();
  });

  test('a folder of tracks becomes one audiobook and pairs with its ebook', () async {
    final lib = open();
    final folder = Directory(p.join(dir.path, 'A Tiny Book'))..createSync();
    final mp3 = File(fx('tiny.mp3'));
    for (var i = 1; i < 4; i++) {
      mp3.copySync(p.join(folder.path, 'part $i.mp3'));
    }
    final r = await Importer(lib).add([folder.path]);
    expect(r.failed, isEmpty);
    expect(r.added.single.units, greaterThanOrEqualTo(3));
    expect(lib.store.tracks(r.added.single.id), hasLength(3));
    lib.store.close();
  });

  test('shares add up to 100', () {
    final lib = open();
    for (final (i, (f, s)) in [('epub', 388), ('m4b', 378), ('pdf', 213), ('cbz', 59)].indexed) {
      lib.addSession(Session(id: '$i', item: '$i', fmt: f, act: f == 'm4b' ? Act.listen : Act.read, start: clock(), seconds: s * 60, from: 0, to: 0));
    }
    expect(Stats(lib).shares, {'epub': 37, 'm4b': 36, 'pdf': 21, 'cbz': 6});
    lib.store.close();
  });
}

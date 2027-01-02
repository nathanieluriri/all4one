import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:all4one/data/db.dart';
import 'package:all4one/data/importer.dart';
import 'package:all4one/data/lend.dart';
import 'package:all4one/data/library.dart';
import 'package:all4one/data/mates.dart';
import 'package:all4one/data/models.dart';
import 'package:all4one/data/nearby.dart';
import 'package:all4one/data/settings.dart';
import 'package:all4one/platform/work.dart';
import 'package:flutter_test/flutter_test.dart' hide Finder;
import 'package:path/path.dart' as p;

class _Device {
  _Device(this.name, this.dir, int port) {
    store = Store(p.join(dir.path, 'a.db'));
    settings = Settings(store);
    if (settings.deviceId.isEmpty) settings.set('deviceId', 'id-$name');
    lib = Library(store, p.join(dir.path, 'books'), settings);
    mates = Mates(lib, settings, finder: Finder(port: port, alone: true), pace: const Duration(milliseconds: 60))..sayName = () => name;
    lend = Lend(mates, lib, p.join(dir.path, 'speech'))
      ..onAsk = (m) async {
        asked++;
        return yes;
      }
      ..onTrouble = trouble.add;
  }
  final String name;
  final Directory dir;
  int asked = 0;
  bool yes = true;
  final trouble = <String>[];
  late final Store store;
  late final Settings settings;
  late final Library lib;
  late final Mates mates;
  late final Lend lend;

  Future<void> end() async {
    await lend.close();
    await mates.close();
    store.close();
  }

  Future<Item> book() async {
    final f = File(p.join(dir.path, 'Alpha.fb2'))
      ..writeAsStringSync('<?xml version="1.0" encoding="utf-8"?><FictionBook xmlns="http://www.gribuser.ru/xml/fictionbook/2.0"><description><title-info><book-title>Alpha</book-title><lang>en</lang></title-info></description><body>${[for (var c = 1; c < 4; c++) '<section><title><p>Chapter $c</p></title>${[for (var i = 0; i < 9; i++) '<p>A sentence of some length, number $i.</p>'].join()}</section>'].join()}</body></FictionBook>');
    return (await Importer(lib).add([f.path])).added.single;
  }

  Item audio(int size) {
    final r = Random(1), id = newId(), d = Directory(p.join(lib.root, id))..createSync(recursive: true);
    final chunk = Uint8List.fromList([for (var i = 0; i < 65536; i++) r.nextInt(256)]), out = BytesBuilder();
    for (var n = 0; n < size; n += chunk.length) {
      chunk[0] = n >> 16 & 255;
      out.add(chunk);
    }
    File(p.join(d.path, 'audio.mp3')).writeAsBytesSync(Uint8List.sublistView(out.takeBytes(), 0, size));
    final i = Item(id: id, kind: Kind.audio, fmt: 'mp3', title: 'Loud', addedAt: DateTime.now())
      ..file = 'audio.mp3'
      ..size = size
      ..hash = 'loud'
      ..durationMs = 600000;
    lib.add(i, chapters: const [Chapter('One', 0, 300000), Chapter('Two', 300000, 600000)], tracks: const [Track('audio.mp3', 0, 600000)]);
    return i;
  }
}

void main() {
  var port = 52000 + Random().nextInt(9000);
  late Directory dir;
  late _Device phone, laptop;
  setUp(() {
    port++;
    dir = Directory.systemTemp.createTempSync('a4lend');
    phone = _Device('Phone', Directory(p.join(dir.path, 'a'))..createSync(), port);
    laptop = _Device('Laptop', Directory(p.join(dir.path, 'b'))..createSync(), port);
  });
  tearDown(() async {
    await phone.end();
    await laptop.end();
    Work.reset();
    dir.deleteSync(recursive: true);
  });

  Future<void> until(bool Function() done, String what, [int seconds = 20]) async {
    final end = DateTime.now().add(Duration(seconds: seconds));
    while (!done()) {
      if (DateTime.now().isAfter(end)) fail('waited for: $what. ${phone.trouble} ${laptop.trouble}');
      await Future<void>.delayed(const Duration(milliseconds: 3));
    }
  }

  Future<void> pair() async {
    await phone.mates.show();
    await laptop.mates.search();
    await until(() => laptop.mates.found != null, 'the code');
    await laptop.mates.type(phone.mates.code!);
    await until(() => phone.mates.all.singleOrNull?.here == true && laptop.mates.all.singleOrNull?.here == true && laptop.mates.all.single.speaks == 2, 'both');
  }

  Future<Shelf> look() async {
    await laptop.lend.look('id-Phone');
    return laptop.lend.shelf('id-Phone')!;
  }

  test('a device shows its books once somebody says yes, and never before', () async {
    await phone.book();
    await pair();
    phone.yes = false;
    expect((await look()).reach, Reach.refused);
    expect(laptop.lend.shelf('id-Phone')!.books, isEmpty);
    await look();
    expect(phone.asked, 1, reason: 'a no is not asked again at once');

    phone.mates.share(phone.mates.all.single, (s) => s.lend = true);
    final s = await look();
    expect(s.reach, Reach.open);
    expect(s.titles.single.title, 'Alpha');
    expect(s.titles.single.startedAt, isNull, reason: 'one that was never opened is there too');

    phone.mates.share(phone.mates.all.single, (s) => s.lend = false);
    expect(await laptop.lend.get('id-Phone', s.titles.single, keep: true), isNull);
    expect(laptop.lib.everything, isEmpty);
    expect(Directory(laptop.lib.root).existsSync() && Directory(laptop.lib.root).listSync().isNotEmpty, isFalse);
  });

  test('a copy is the same book, with what a voice has made of it', () async {
    final a = await phone.book();
    phone.lib.moveTo(a, place: {'s': 1, 'o': 20}, progress: .4, unit: 1);
    final sound = File(p.join(phone.lend.sounds, a.id, 'v1-en-abc.flac'))..createSync(recursive: true);
    sound.writeAsBytesSync([...'fLaC'.codeUnits, ...List.filled(90, 7)]);
    File('${sound.path}.json').writeAsStringSync('{"ms":900,"quiet":[0,40],"at":[0,0]}');
    await pair();
    final s = await look();
    final heard = <Item>[];
    laptop.lend.onSounds = heard.add;
    await laptop.lend.get('id-Phone', s.titles.single, keep: true);
    await until(() => heard.isNotEmpty, 'the copy');
    final b = laptop.lib.titles.single;
    expect((b.title, b.hash, b.progress), ('Alpha', a.hash, .4));
    expect(b.place, {'s': 1, 'o': 20});
    expect(File(laptop.lib.path(b)).readAsBytesSync(), File(phone.lib.path(a)).readAsBytesSync());
    expect(laptop.lib.store.chapters(b.id).map((c) => c.title), phone.lib.store.chapters(a.id).map((c) => c.title));
    expect(File(p.join(laptop.lend.sounds, b.id, 'v1-en-abc.flac')).readAsBytesSync(), sound.readAsBytesSync());
    expect(laptop.lend.mine(s.titles.single)?.id, b.id);
    expect(File(p.join(laptop.lib.root, b.id, '.have')).existsSync(), isFalse);
  });

  test('a book that is only read stays out of the library, and its place goes home', () async {
    final a = await phone.book();
    await pair();
    final s = await look(), l = (await laptop.lend.get('id-Phone', s.titles.single, keep: false))!;
    expect(await laptop.lend.ready(l), isTrue);
    expect(laptop.lib.everything, isEmpty);
    expect(laptop.lib[l.item.id], isNotNull);
    laptop.lib.moveTo(l.item, place: {'s': 2, 'o': 5}, progress: .7, unit: 2);
    await until(() => a.progress == .7, 'the place');
    expect(a.place, {'s': 2, 'o': 5});

    await laptop.lend.get('id-Phone', s.titles.single, keep: true);
    await until(() => laptop.lib.titles.length == 1, 'keeping it after all');
    expect(laptop.lib.titles.single.id, l.item.id);
  });

  test('sound can be heard from any place before it is all here', () async {
    final a = phone.audio(90 << 20);
    await pair();
    final s = await look(), l = (await laptop.lend.get('id-Phone', s.titles.single, keep: false))!;
    final uri = (await laptop.lend.source(l.item, 'audio.mp3'))!, all = File(phone.lib.path(a)).readAsBytesSync();
    final http = HttpClient();
    Future<(int, Uint8List)> read(int from, int to) async {
      final q = await http.getUrl(uri);
      q.headers.set('range', 'bytes=$from-$to');
      final r = await q.close(), out = BytesBuilder();
      await r.forEach(out.add);
      return (r.statusCode, out.takeBytes());
    }

    const at = (85 << 20) + 123;
    final (code, bytes) = await read(at, at + 400000);
    expect(code, 206);
    expect(bytes, Uint8List.sublistView(all, at, at + 400001));
    expect(l.whole, isFalse);
    final wrong = await http.getUrl(uri.replace(pathSegments: ['guess', ...uri.pathSegments.skip(1)]));
    expect((await wrong.close()).statusCode, 404);
    http.close(force: true);
  });

  test('a copy that was cut off goes on where it stopped', () async {
    final a = phone.audio(30 << 20);
    await pair();
    final s = await look(), l = (await laptop.lend.get('id-Phone', s.titles.single, keep: true))!;
    await until(() => l.part > .1, 'a part');
    phone.settings.set('incognito', true);
    await until(() => !laptop.mates.all.single.here, 'the line to break');
    await until(() => Work.jobs.isEmpty, 'the job to rest');
    expect(l.whole, isFalse);
    expect(laptop.lib.everything, isEmpty);

    // The app is started again meanwhile.
    final got = l.got;
    await laptop.end();
    laptop = _Device('Laptop', laptop.dir, port);
    final again = laptop.lend.loanOf('id-Phone', a.id)!;
    expect(again.got, got);
    phone.settings.set('incognito', false);
    await laptop.mates.refresh();
    await until(() => laptop.lib.titles.length == 1, 'the rest');
    final b = laptop.lib.titles.single;
    expect(File(laptop.lib.path(b)).readAsBytesSync(), File(phone.lib.path(a)).readAsBytesSync());
    expect(laptop.lib.store.tracks(b.id).single.durationMs, 600000);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('names that lead out of the folder are refused', () async {
    final a = await phone.book();
    await pair();
    await look();
    a.file = '../../a.db';
    expect((await look()).books, isEmpty);
    final heard = <Map<String, Object?>>[];
    laptop.mates.onShelf = (_, what, _) => heard.add(what);
    await laptop.mates.all.single.wire!.send({'t': 'shelf.get', 'n': 9, 'id': a.id, 'name': '../../a.db', 'at': 0, 'size': 100});
    await until(() => heard.isNotEmpty, 'an answer');
    expect(heard.single['no'], isTrue);
  });
}

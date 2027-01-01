import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:all4one/audio/conversions.dart';
import 'package:all4one/audio/packs.dart';
import 'package:all4one/audio/speech.dart';
import 'package:all4one/audio/tally.dart';
import 'package:all4one/audio/together.dart';
import 'package:all4one/audio/voices.dart';
import 'package:all4one/data/db.dart';
import 'package:all4one/data/importer.dart';
import 'package:all4one/data/library.dart';
import 'package:all4one/data/mates.dart';
import 'package:all4one/data/models.dart';
import 'package:all4one/data/nearby.dart';
import 'package:all4one/data/settings.dart';
import 'package:all4one/platform/battery.dart';
import 'package:all4one/platform/work.dart';
import 'package:flutter_test/flutter_test.dart' hide Finder;
import 'package:path/path.dart' as p;

class _Voice implements NaturalSpeaker {
  final said = <String>[];
  Duration takes = const Duration(milliseconds: 3);
  @override
  Future<void> make(String text, int sid, String out, {String lang = 'en', (int, int)? at}) async {
    await Future<void>.delayed(takes);
    keepClip(out, Float32List.fromList([for (var i = 0; i < 8000; i++) sin(i / 9 + text.hashCode % 7) / 3]), 8000, at: at);
    said.add(text);
  }

  @override
  Future<void> stop() async {}
  @override
  Object? noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Device {
  _Device(this.name, this.dir, int port) {
    store = Store(p.join(dir.path, 'a.db'));
    settings = Settings(store);
    if (settings.deviceId.isEmpty) settings.set('deviceId', 'id-$name');
    lib = Library(store, p.join(dir.path, 'books'), settings);
    final packs = PackStore(p.join(dir.path, 'models'));
    for (final k in [Pack.quick, Pack.voices]) {
      Directory(packs.dir(k)).createSync(recursive: true);
      for (final f in [...k.files, 'done']) {
        File(p.join(packs.dir(k), f)).writeAsStringSync('x');
      }
    }
    final cache = p.join(dir.path, 'speech');
    speech = Speech(lib, settings, packs, cache, speak: (_) async => voice, battery: () async => charge);
    tally = Tally(lib, cache);
    list = Conversions(lib, settings, speech, tally, voice: (id) async => hasVoice ? madeVoices.firstWhere((v) => v.id == id) : null, battery: () async => charge, hot: () async => false);
    mates = Mates(lib, settings, finder: Finder(port: port, alone: true), pace: const Duration(milliseconds: 60))..sayName = () => name;
    together = Together(mates, list, cache, build: (_) => build)
      ..onOffer = (o) async {
        offers.add(o);
        return yes;
      }
      ..onRefused = (_, why, _) => refused.add(why);
  }
  final String name;
  final Directory dir;
  final voice = _Voice();
  Charge? charge;
  bool hasVoice = true, yes = true;
  String build = 'one';
  final offers = <Offer>[], refused = <String>[];
  late final Store store;
  late final Settings settings;
  late final Library lib;
  late final Speech speech;
  late final Tally tally;
  late final Conversions list;
  late final Mates mates;
  late final Together together;

  Future<void> end() async {
    await mates.close();
    await list.close();
    await speech.shutDown();
    store.close();
  }

  Future<Item> book(String title, {int chapters = 4, int each = 15, String extra = ''}) async {
    final b = StringBuffer('<?xml version="1.0" encoding="utf-8"?><FictionBook xmlns="http://www.gribuser.ru/xml/fictionbook/2.0"><description><title-info><book-title>$title</book-title><lang>en</lang></title-info></description><body>');
    for (var c = 1; c <= chapters; c++) {
      b.write('<section><title><p>Chapter $c</p></title>${[for (var i = 1; i <= each; i++) '<p>In $title this is sentence number $i of chapter $c$extra, and it goes on.</p>'].join()}</section>');
    }
    b.write('</body></FictionBook>');
    final f = File(p.join(dir.path, '$title.fb2'))..writeAsStringSync('$b');
    return (await Importer(lib).add([f.path])).added.single;
  }

  Map<String, String> files(Item i) => {
        for (final f in Directory(p.join(dir.path, 'speech', i.id)).listSync().whereType<File>())
          if (f.path.endsWith('.flac')) p.basename(f.path): '${f.lengthSync()}',
      };
}

void main() {
  var port = 42000 + Random().nextInt(9000);
  late Directory dir;
  late _Device ada, ben;
  setUp(() {
    port++;
    dir = Directory.systemTemp.createTempSync('a4mates');
    ada = _Device('Ada', Directory(p.join(dir.path, 'a'))..createSync(), port);
    ben = _Device('Ben', Directory(p.join(dir.path, 'b'))..createSync(), port);
  });
  tearDown(() async {
    await ada.end();
    await ben.end();
    Work.reset();
    dir.deleteSync(recursive: true);
  });

  Future<void> until(bool Function() done, String what, [int seconds = 20]) async {
    final end = DateTime.now().add(Duration(seconds: seconds));
    while (!done()) {
      if (DateTime.now().isAfter(end)) fail('waited for: $what. ${ada.mates.meeting} ${ben.mates.meeting} ${ada.list.rest} ${ben.list.rest}');
      await Future<void>.delayed(const Duration(milliseconds: 3));
    }
  }

  Future<void> pair() async {
    await ada.mates.show();
    await ben.mates.search();
    await until(() => ben.mates.found != null, 'the one that shows a code');
    expect(ben.mates.found!.name, 'Ada');
    await ben.mates.type(ada.mates.code!);
    await until(() => ada.mates.all.length == 1 && ben.mates.all.length == 1 && ada.mates.all.single.here && ben.mates.all.single.here, 'both');
    ada.mates.endMeeting();
    ben.mates.endMeeting();
  }

  test('a code introduces two devices, and a wrong one is never good again', () async {
    await ada.mates.show();
    await ben.mates.search();
    await until(() => ben.mates.found != null, 'the one that shows a code');
    final first = ada.mates.code!, wrong = '${(int.parse(first) + 1) % 1000000}'.padLeft(6, '0');
    await ben.mates.type(wrong);
    expect(ben.mates.meeting, Meeting.wrong);
    await until(() => ada.mates.code != first, 'a new code');
    await ben.mates.type(first);
    expect(ben.mates.all, isEmpty);
    await until(() => ada.mates.code != null && ada.mates.code != first, 'the next code');
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await ben.mates.type(ada.mates.code!);
    await until(() => ada.mates.meeting == Meeting.done && ben.mates.meeting == Meeting.done, 'both');
    expect((ada.mates.all.single.name, ben.mates.all.single.name), ('Ben', 'Ada'));
    expect(ada.mates.all.single.secret, ben.mates.all.single.secret);
  });

  test('after five wrong codes it shows none any more', () async {
    await ada.mates.show();
    await ben.mates.search();
    await until(() => ben.mates.found != null, 'the one that shows a code');
    for (var i = 0; i < 5; i++) {
      final now = ada.mates.code!;
      await ben.mates.type('${(int.parse(now) + 1) % 1000000}'.padLeft(6, '0'));
      await until(() => ada.mates.code != now, 'another one');
    }
    expect((ada.mates.code, ada.mates.meeting), (null, Meeting.failed));
  });

  test('a stranger gets no answer and learns no name or book', () async {
    final heard = <String>[];
    final ear = await RawDatagramSocket.bind(InternetAddress.anyIPv4, port, reusePort: true);
    ear.listen((_) {
      if (ear.receive() case final d?) heard.add(utf8.decode(d.data));
    });
    await pair();
    final secret = await ada.book('Very secret title');
    ada.lib.moveTo(secret, place: {'s': 1, 'o': 0}, progress: .4, unit: 1);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final s = await Socket.connect(InternetAddress.loopbackIPv4, (jsonDecode(heard.last) as Map)['p'] as int);
    await expectLater(callKnown(s, (id: 'x', secret: List.filled(32, 7))).timeout(const Duration(seconds: 5)), throwsA(anything));
    s.destroy();
    ear.close();
    expect(heard.where((h) => h.contains('Ben') || h.contains('secret') || h.contains('id-')), isEmpty);
  });

  test('a message that was changed on its way ends the line', () async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0), behind = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0), key = List.filled(32, 3);
    var spoil = false;
    server.listen((a) async {
      final b = await Socket.connect(InternetAddress.loopbackIPv4, behind.port);
      a.listen((d) => b.add(spoil ? (Uint8List.fromList(d)..last ^= 1) : d), onError: (_) {});
      b.listen(a.add, onError: (_) {});
    });
    final there = behind.first.then((s) => answer(s, [(id: 'me', secret: key)]));
    final mine = await callKnown(await Socket.connect(InternetAddress.loopbackIPv4, server.port), (id: 'you', secret: key));
    final (theirs, who, _) = await there;
    expect(who!.id, 'me');
    await mine.send({'t': 'one'}, [1, 2, 3]);
    final (what, bytes) = await theirs.next();
    expect(what['t'], 'one');
    expect(bytes, [1, 2, 3]);
    spoil = true;
    await mine.send({'t': 'two'});
    await expectLater(theirs.next(), throwsA(anything));
    mine.close();
    theirs.close();
    await server.close();
    await behind.close();
  });

  test('only what was chosen is seen, and nobody is moved by it', () async {
    await pair();
    final a = await ada.book('One'), other = await ada.book('Two'), b = await ben.book('One');
    for (final i in [a, other]) {
      ada.lib.moveTo(i..startedAt = DateTime.now(), place: {'s': 2, 'o': 0}, progress: .5, unit: 2);
    }
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(ben.mates.theirs, isEmpty, reason: 'nothing is shared before somebody says so');
    ada.mates.share(ada.mates.all.single, (s) => s.books.add(a.id));
    await until(() => ben.mates.theirs.isNotEmpty, 'the book');
    final x = ben.mates.inBook(b).single;
    expect((ben.mates.theirs.length, x.progress, x.chapter, x.mate.name), (1, .5, 'Chapter 3', 'Ada'));
    expect((b.progress, b.place), (0, null));
    ada.lib.moveTo(a, place: {'s': 3, 'o': 0}, progress: .8, unit: 3);
    await until(() => ben.mates.inBook(b).single.progress == .8, 'the next place');
    ada.lib.putSaved(Saved(id: 'n', item: a.id, kind: MarkKind.note, place: const {'s': 0, 'o': 1}, at: .1, text: 'words', note: 'mine', createdAt: DateTime.now()));
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(ben.mates.inBook(b).single.marks, isEmpty);
    ada.mates.share(ada.mates.all.single, (s) => s.marks = true);
    await until(() => ben.mates.inBook(b).single.marks.isNotEmpty, 'the note');
    ada.mates.share(ada.mates.all.single, (s) => s.books.clear());
    await until(() => ben.mates.theirs.isEmpty, 'nothing again');
  });

  test('incognito is gone for the others, and what was read in it stays unsaid', () async {
    await pair();
    final a = await ada.book('One');
    await ben.book('One');
    ada.mates.share(ada.mates.all.single, (s) => s.all = true);
    ada.lib.moveTo(a..startedAt = DateTime.now(), place: {'s': 1, 'o': 0}, progress: .25, unit: 1);
    await until(() => ben.mates.theirs.isNotEmpty, 'the book');
    ada.settings.set('incognito', true);
    await until(() => !ben.mates.all.single.here, 'gone');
    ada.lib.moveTo(a, place: {'s': 2, 'o': 0}, progress: .5, unit: 2);
    ada.settings.set('incognito', false);
    await until(() => ben.mates.all.single.here, 'back');
    await Future<void>.delayed(const Duration(milliseconds: 250));
    expect(ben.mates.theirs.where((t) => t.progress == .5), isEmpty);
    ada.lib.moveTo(a, place: {'s': 3, 'o': 0}, progress: .75, unit: 3);
    await until(() => ben.mates.theirs.any((t) => t.progress == .75), 'what came after');
  });

  test('either one can end it', () async {
    await pair();
    await ben.mates.part(ben.mates.all.single);
    await until(() => ada.mates.all.isEmpty && ben.mates.all.isEmpty, 'nobody');
    expect([...ada.store.mates(), ...ben.store.mates()], isEmpty);
  });

  test('a book made together is the same on both, and each did a part', () async {
    await pair();
    final a = await ada.book('One'), b = await ben.book('One');
    await ada.together.ask(ada.mates.all.single, a, quickVoices.first, 'en');
    await until(() => ada.list.list.isNotEmpty && ben.list.list.isNotEmpty && ada.list.list.single.done && ben.list.list.single.done, 'both books');
    expect(ben.offers.single.item.id, b.id);
    expect(ada.files(a), hasLength(64));
    expect(ada.files(a), ben.files(b));
    expect([ada.voice.said.length, ben.voice.said.length], everyElement(greaterThan(10)));
    expect(ada.voice.said.length + ben.voice.said.length, lessThanOrEqualTo(68), reason: 'hardly anything is made twice');
    final c = ben.tally.of(b).single;
    expect((c.ready, c.ms), (64, 64000));
  });

  test('one that is low on battery only receives', () async {
    await pair();
    final a = await ada.book('One'), b = await ben.book('One');
    ben.charge = (percent: 8, charging: false);
    await ada.together.ask(ada.mates.all.single, a, quickVoices.first, 'en');
    await until(() => ben.list.list.isNotEmpty && ben.list.list.single.done, 'all of it');
    expect(ben.voice.said, isEmpty);
    expect(ben.files(b), ada.files(a));
  });

  test('when one leaves in the middle the other goes on, and gives the rest when they meet again', () async {
    await pair();
    final a = await ada.book('One', each: 40), b = await ben.book('One', each: 40);
    await ada.together.ask(ada.mates.all.single, a, quickVoices.first, 'en');
    await until(() => ben.voice.said.length > 8 && ada.voice.said.length > 8, 'a beginning');
    ben.charge = (percent: 8, charging: false);
    ben.mates.sleep(false);
    ben.settings.set('incognito', true);
    await until(() => ada.list.list.single.done, 'all of it alone');
    expect(ada.files(a), hasLength(164));
    expect(ben.files(b).length, lessThan(164));
    ben.settings.set('incognito', false);
    await until(() => ben.list.list.single.done, 'the rest');
    expect(ben.files(b), ada.files(a));
  });

  test('a no, a missing book, a missing voice and another edition are told apart', () async {
    await pair();
    final a = await ada.book('One'), m = ada.mates.all.single;
    Future<void> ask(String why) async {
      await ada.together.ask(m, a, quickVoices.first, 'en');
      await until(() => ada.refused.isNotEmpty, why);
      expect(ada.refused.single, why);
      ada.refused.clear();
      expect([...ada.list.list, ...ben.list.list], isEmpty);
    }

    await ask('noBook');
    final b = await ben.book('One', extra: ' or so');
    await ask('differs');
    await ben.lib.remove({b.id});
    await ben.book('One');
    ben.build = 'two';
    await ask('differs');
    ben
      ..build = 'one'
      ..hasVoice = false;
    await ask('noVoice');
    ben
      ..hasVoice = true
      ..yes = false;
    await ask('refused');
  });
}

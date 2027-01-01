import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:all4one/audio/conversions.dart';
import 'package:all4one/audio/narrator.dart';
import 'package:all4one/audio/packs.dart';
import 'package:all4one/audio/speech.dart';
import 'package:all4one/audio/tally.dart';
import 'package:all4one/audio/voices.dart';
import 'package:all4one/data/db.dart';
import 'package:all4one/data/importer.dart';
import 'package:all4one/data/library.dart';
import 'package:all4one/data/models.dart';
import 'package:all4one/data/settings.dart';
import 'package:all4one/platform/battery.dart';
import 'package:all4one/platform/work.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'silent_deck.dart';

class _Voice implements NaturalSpeaker {
  final said = <String>[];
  Duration takes = Duration.zero;
  @override
  Future<void> make(String text, int sid, String out, {String lang = 'en', (int, int)? at}) async {
    await Future<void>.delayed(takes);
    keepClip(out, Float32List(8000), 8000, at: at);
    said.add(text);
  }

  @override
  Future<void> stop() async {}
  @override
  Object? noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// The app as far as it makes speech. It can be ended and started again over the same folder.
class _Run {
  _Run(this.dir) {
    store = Store(p.join(dir.path, 'a.db'));
    settings = Settings(store);
    lib = Library(store, p.join(dir.path, 'books'), settings);
    final packs = PackStore(p.join(dir.path, 'models')), cache = p.join(dir.path, 'speech');
    for (final k in [Pack.quick, Pack.voices]) {
      Directory(packs.dir(k)).createSync(recursive: true);
      for (final f in [...k.files, 'done']) {
        File(p.join(packs.dir(k), f)).writeAsStringSync('x');
      }
    }
    speech = Speech(lib, settings, packs, cache, speak: (_) async => voice, battery: () async => charge);
    n = Narrator(lib, settings, packs, cache, speech: speech, deck: () => SilentDeck(() => 0, 1));
    tally = Tally(lib, cache);
    list = Conversions(lib, settings, speech, tally, voice: (id) async => madeVoices.firstWhere((v) => v.id == id), battery: () async => charge, hot: () async => hot);
  }
  final Directory dir;
  final voice = _Voice();
  Charge? charge;
  bool hot = false;
  late final Store store;
  late final Settings settings;
  late final Library lib;
  late final Speech speech;
  late final Narrator n;
  late final Tally tally;
  late final Conversions list;

  Future<void> end() async {
    await list.close();
    await n.shutDown();
    Work.reset();
    store.close();
  }

  Future<Item> book(String name, {int chapters = 3, int each = 6}) async {
    final b = StringBuffer('<?xml version="1.0" encoding="utf-8"?><FictionBook xmlns="http://www.gribuser.ru/xml/fictionbook/2.0"><description><title-info><book-title>$name</book-title><lang>en</lang></title-info></description><body>');
    for (var c = 1; c <= chapters; c++) {
      b.write('<section><title><p>Chapter $c</p></title>');
      for (var i = 1; i <= each; i++) {
        b.write('<p>In $name this is sentence number $i of chapter $c, and it goes on for a while.</p>');
      }
      b.write('</section>');
    }
    b.write('</body></FictionBook>');
    final f = File(p.join(dir.path, '$name.fb2'))..writeAsStringSync('$b');
    return (await Importer(lib).add([f.path])).added.single;
  }

  int files(Item i) {
    final d = Directory(p.join(dir.path, 'speech', i.id));
    return !d.existsSync() ? 0 : d.listSync().where((f) => f.path.endsWith('.flac')).length;
  }
}

void main() {
  late Directory dir;
  late _Run a;
  final tobi = quickVoices.first, other = quickVoices[1];
  var open = true;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('a4convert');
    a = _Run(dir);
    open = true;
  });
  tearDown(() async {
    if (open) await a.end();
    dir.deleteSync(recursive: true);
  });

  Future<void> until(bool Function() done, String what) async {
    final end = DateTime.now().add(const Duration(seconds: 15));
    while (!done()) {
      if (DateTime.now().isAfter(end)) fail('waited for: $what. ${a.list.rest} ${a.list.list.map((c) => '${c.item.title} ${c.paused} ${c.done} ${c.trouble?.call()}')}');
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
  }

  test('three books are made one after the other, and the counts are those of the files', () async {
    final books = [await a.book('One'), await a.book('Two'), await a.book('Three')];
    for (final b in books) {
      a.list.add(b, tobi, 'en');
    }
    await until(() => a.list.list.every((c) => c.done), 'all three');
    for (final b in books) {
      final c = a.tally.of(b).single;
      expect((c.all, c.ready, c.ms), (21, 21, 21000));
      expect(a.files(b), 21);
      expect(c.parts, [(7, 7), (7, 7), (7, 7)]);
      expect(c.bytes, greaterThan(0));
    }
    expect(Work.jobs, isEmpty);
  });

  test('two voices of one book are counted apart, and one goes without the other', () async {
    final b = await a.book('One');
    a.list.add(b, tobi, 'en');
    await until(() => a.list.list.single.done, 'the first voice');
    a.voice.takes = const Duration(milliseconds: 5);
    final c = a.list.add(b, other, 'en');
    await until(() => (a.list.countOf(c)?.ready ?? 0) > 4, 'some of the second');
    a.list.pause(c, true);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    final some = a.list.countOf(c)!.ready;
    expect(some, inExclusiveRange(4, 21));
    expect(a.files(b), 21 + some);
    await a.list.erase(b, a.tally.of(b).firstWhere((x) => x.voice == tobi.id));
    expect(a.files(b), some);
    expect(a.tally.of(b).single.voice, other.id);
    a.list.pause(c, false);
    await until(() => c.done, 'the rest');
    expect(a.files(b), 21);
  });

  test('after the app was killed it goes on by itself where it was', () async {
    final b = await a.book('One', chapters: 4, each: 10);
    a.voice.takes = const Duration(milliseconds: 4);
    a.list.add(b, tobi, 'en');
    await until(() => a.files(b) > 10, 'a part of it');
    final before = a.files(b);
    await a.end();
    open = false;
    final first = a;
    a = _Run(dir);
    open = true;
    await a.list.open();
    await until(() => a.list.list.single.done, 'the rest');
    expect(a.files(a.lib[b.id]!), 44);
    expect(a.voice.said, hasLength(lessThanOrEqualTo(44 - before)));
    expect(first.voice.said.length + a.voice.said.length, lessThanOrEqualTo(45), reason: 'at most one sentence is made twice');
  });

  test('what the reader is at comes first, then the beginning', () async {
    final b = await a.book('One');
    a.lib.moveTo(b, place: {'s': 1, 'o': 0}, progress: .4, unit: 1);
    a.list.add(b, tobi, 'en');
    await until(() => a.list.list.single.done, 'all');
    expect(a.voice.said.first, startsWith('Chapter 2'));
    expect(a.voice.said.last, contains('number 6 of chapter 1'));
  });

  test('it keeps to the rules, and says which one it waits for', () async {
    final b = await a.book('One');
    a.settings.set('convertCharging', true);
    a.charge = (percent: 80, charging: false);
    final c = a.list.add(b, tobi, 'en');
    await until(() => a.list.rest == Rest.charger, 'the charger');
    expect(a.files(b), 0);
    a
      ..hot = true
      ..charge = (percent: 80, charging: true);
    a.list.wake();
    await until(() => a.list.rest == Rest.heat, 'the heat');
    a.hot = false;
    clock = () => DateTime(2026, 5, 5, 12);
    a.settings.set('convertNight', true);
    await until(() => a.list.rest == Rest.night, 'the night');
    clock = () => DateTime(2026, 5, 5, 23);
    a.list.wake();
    await until(() => c.done, 'all of it');
    clock = DateTime.now;
  });

  test('a paused book lets the next one go first, and the order can be changed', () async {
    final one = await a.book('One'), two = await a.book('Two');
    a.charge = (percent: 5, charging: false);
    a.list
      ..add(one, tobi, 'en')
      ..add(two, tobi, 'en')
      ..move(1, 0);
    expect(a.list.now!.item.id, two.id);
    a.list.pause(a.list.now!, true);
    expect(a.list.now!.item.id, one.id);
    a.charge = null;
    a.list.wake();
    await until(() => a.list.of(one)!.done, 'the other one');
    expect(a.files(two), 0);
  });

  test('converted books have room of their own, others make place, and are counted right after', () async {
    final one = await a.book('One', each: 30), two = await a.book('Two', each: 30);
    a.list.add(one, tobi, 'en');
    await until(() => a.list.list.single.done, 'the first');
    final c = a.list.add(two, tobi, 'en');
    await until(() => c.done, 'the second');
    a.list.remove(c);
    a.settings.set('speechRoom', 0);
    await a.speech.tidy();
    await until(() => !a.tally.counting(two), 'the count');
    expect(a.files(one), 93);
    expect(a.files(two), 0);
    expect(a.tally.of(one).single.ready, 93);
    expect(a.tally.of(two).every((c) => c.ready == 0), isTrue);
  });

  test('the Pause of the notification holds all of it, and Android\'s end only until the reader is back', () async {
    final b = await a.book('One', each: 40);
    a.voice.takes = const Duration(milliseconds: 5);
    final c = a.list.add(b, tobi, 'en');
    await until(() => a.files(b) > 3, 'a beginning');
    Work.stopAll(late: true);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect((c.paused, a.list.rest), (false, Rest.late));
    final some = a.files(b);
    a.list.wake(back: true);
    await until(() => a.files(b) > some + 3, 'more');
    Work.stopAll();
    expect(c.paused, isTrue);
  });

  test('who listens meanwhile never waits for the list, and the list goes on after', () async {
    final long = await a.book('Long', chapters: 6, each: 60), now = await a.book('Now', chapters: 2, each: 30);
    a.settings.set('voice', tobi.id);
    a.voice.takes = const Duration(milliseconds: 4);
    a.list.add(long, tobi, 'en');
    await until(() => a.files(long) > 10, 'a beginning');
    unawaited(a.n.start(now));
    await until(() => a.voice.said.any((s) => s.contains('In Now')), 'the book that is read');
    final from = a.voice.said.indexWhere((s) => s.contains('Chapter 1') && a.voice.said.indexOf(s) > 5);
    await until(() => a.files(now) == 62, 'all of what is read');
    final mixed = a.voice.said.skip(max(from, a.voice.said.indexWhere((s) => s.contains('In Now')))).takeWhile((s) => !s.contains('In Now this is sentence number 30 of chapter 2'));
    expect(mixed.where((s) => s.contains('In Long')).length, lessThan(3));
    expect(a.n.problem, isNull);
    await a.n.close();
    final some = a.files(long);
    await until(() => a.files(long) > some + 20, 'the list again');
  });

  test('another way to say a word makes only the sentences that have it again', () async {
    final b = await a.book('One');
    a.list.add(b, tobi, 'en');
    await until(() => a.list.list.single.done, 'all');
    b.extra['sayLike'] = {'number': 'numba'};
    await a.tally.count(b, voice: tobi);
    final c = a.tally.of(b).single;
    expect((c.all, c.ready), (21, 3));
  });

  test('a long book is counted without holding the app up', () async {
    final b = await a.book('Long', chapters: 60, each: 130);
    var longest = 0;
    final watch = Stopwatch()..start();
    var last = 0, on = true;
    () async {
      while (on) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
        longest = max(longest, watch.elapsedMilliseconds - last);
        last = watch.elapsedMilliseconds;
      }
    }();
    await a.tally.count(b, voice: tobi);
    on = false;
    expect(a.tally.of(b).single.all, 60 * 131);
    printOnFailure('longest $longest ms, in all ${watch.elapsedMilliseconds}');
    expect(longest, lessThan(200));
  });
}

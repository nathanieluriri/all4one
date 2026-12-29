import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:all4one/audio/narrator.dart';
import 'package:all4one/audio/packs.dart';
import 'package:all4one/audio/player.dart' show Sleep;
import 'package:all4one/audio/speech.dart';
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

/// So many milliseconds pass in the book for one of ours.
const _scale = 120;
final _clock = Stopwatch()..start();
int _now() => _clock.elapsedMicroseconds * _scale ~/ 1000;
Future<void> _pass(num ms) => Future<void>.delayed(Duration(microseconds: ms * 1000 ~/ _scale));

/// Takes its time, like a voice that makes [rate] seconds of speech in a second.
class _Voice implements NaturalSpeaker {
  _Voice(this.rate);
  double rate;
  final said = <String>[], langs = <String>{};

  /// What each file says.
  static final of = <String, String>{};
  String? broken;
  bool stopped = false;

  /// The time it took for all of it, however busy this machine is.
  double spent = 0;

  static int length(String text) => 400 + text.length * 60;

  @override
  Future<void> make(String text, int sid, String out, {String lang = 'en', (int, int)? at}) async {
    if (broken != null && text.contains(broken!)) throw StateError('no');
    final from = _now(), ms = length(text);
    keepClip(out, Float32List(ms * 8), 8000, at: at);
    said.add(text);
    of[out] = text;
    langs.add(lang);
    await _pass(max(0, ms / rate - (_now() - from)));
    spent += ms / rate;
  }

  @override
  Future<void> stop() async => stopped = true;
  @override
  Object? noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  late Directory dir;
  late Store store;
  late Library lib;
  late PackStore packs;
  late _Voice voice;
  late SilentDeck deck;
  late Narrator n;
  Charge? charge;

  // The first sentences take long, and that counts many times here.
  setUpAll(() async {
    final d = Directory.systemTemp.createTempSync('a4warm');
    for (var i = 0; i < 60; i++) {
      await _Voice(1e6).make('In book this is sentence number $i of chapter 1, and it goes on.', 0, p.join(d.path, '$i.flac'));
      await readClip(p.join(d.path, '$i.flac'));
    }
    d.deleteSync(recursive: true);
  });

  setUp(() {
    dir = Directory.systemTemp.createTempSync('a4speech');
    store = Store(p.join(dir.path, 'a.db'));
    lib = Library(store, p.join(dir.path, 'books'), Settings(store));
    packs = PackStore(p.join(dir.path, 'models'));
    for (final k in [Pack.quick, Pack.voices]) {
      Directory(packs.dir(k)).createSync(recursive: true);
      for (final f in [...k.files, 'done']) {
        File(p.join(packs.dir(k), f)).writeAsStringSync('x');
      }
    }
    charge = null;
  });

  Narrator narrator(double rate, {String ahead = '10', String id = 'q_tobi', int Function()? now, Duration beat = const Duration(microseconds: 550000 ~/ _scale)}) {
    voice = _Voice(rate);
    deck = SilentDeck(_now, _scale);
    lib.settings
      ..set('voice', id)
      ..set('speechAhead', ahead);
    final speech = Speech(lib, lib.settings, packs, p.join(dir.path, 'speech'), speak: (_) async => voice, battery: () async => charge, now: now ?? _now);
    return n = Narrator(lib, lib.settings, packs, p.join(dir.path, 'speech'), speech: speech, deck: () => deck, breath: const Duration(microseconds: 350000 ~/ _scale), beat: beat);
  }

  tearDown(() async {
    await n.shutDown();
    Work.reset();
    store.close();
    dir.deleteSync(recursive: true);
  });

  /// A book of [chapters], each about [minutes] long when it is read out.
  Future<Item> book(int chapters, double minutes, {String name = 'book'}) async {
    final b = StringBuffer('<?xml version="1.0" encoding="utf-8"?><FictionBook xmlns="http://www.gribuser.ru/xml/fictionbook/2.0"><description><title-info><book-title>$name</book-title><lang>en</lang></title-info></description><body>');
    for (var c = 1; c <= chapters; c++) {
      b.write('<section><title><p>Chapter $c</p></title>');
      var ms = 0;
      for (var i = 1; ms < minutes * 60000; i++) {
        final s = 'In $name this is sentence number $i of chapter $c, and it goes on for a while.';
        ms += _Voice.length(s);
        b.write('<p>$s</p>');
      }
      b.write('</section>');
    }
    b.write('</body></FictionBook>');
    final f = File(p.join(dir.path, '$name.fb2'))..writeAsStringSync('$b');
    return (await Importer(lib).add([f.path])).added.single;
  }

  Future<void> until(bool Function() done, String what, {int seconds = 20}) async {
    final end = DateTime.now().add(Duration(seconds: seconds));
    while (!done()) {
      if (DateTime.now().isAfter(end)) fail('waited for: $what. ${n.speech.stage.name}, ${n.speech.readyMs} of ${n.speech.goalMs}, rate ${n.speech.rate}, ${n.problem}');
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
  }

  /// Counts how often the reading had to wait after it had begun.
  int waits = 0;
  void count() {
    waits = 0;
    var was = n.speech.waiting;
    n.speech.addListener(() {
      if (!was && n.speech.waiting) waits++;
      was = n.speech.waiting;
    });
  }

  const minute = 60000;

  /// What was ready at the moment the wait ended.
  int Function() atEnd() {
    var was = false, ready = -1;
    n.speech.addListener(() {
      if (was && !n.speech.waiting && ready < 0) ready = n.speech.readyMs;
      was |= n.speech.waiting;
    });
    return () => ready;
  }

  test('waits for ten minutes, says honestly how far it is, and starts by itself', () async {
    narrator(8, now: () => voice.spent.round());
    final b = await book(3, 12), ready = atEnd();
    final seen = <(int, int)>[], lefts = <int>[];
    n.speech.addListener(() {
      if (!n.speech.waiting) return;
      seen.add((n.speech.readyMs, n.speech.goalMs));
      if (n.speech.left case final l?) lefts.add(l.inMilliseconds);
    });
    unawaited(n.start(b));
    await until(() => n.speech.waiting, 'it waits');
    final from = voice.spent;
    expect((n.playing, n.waiting, deck.log.length), (true, true, 0));
    await until(() => !n.waiting, 'it starts');
    expect(n.playing, isTrue);
    expect(seen.map((x) => x.$2).toSet(), {10 * minute});
    expect(seen.map((x) => x.$1), orderedEquals(seen.map((x) => x.$1).toList()..sort()));
    expect(ready(), inInclusiveRange(10 * minute, 10.2 * minute));
    // Ten minutes at eight times the speed of speech.
    expect(voice.spent - from, inInclusiveRange(1.1 * minute, 5 * minute));
    expect(lefts.first, inInclusiveRange(.5 * minute, 5 * minute));
    expect(lefts.last, lessThan(5000));
    expect(n.speech.chapter, 'Chapter 1');
    expect(n.speech.nextChapter, 'Chapter 2');
    expect(n.speech.coming, hasLength(6));
    expect(n.speech.made.first.words, containsAll(['sentence', 'chapter']));
    n.speech.halt();
    await until(() => n.speech.count == voice.said.length, 'every sentence was told');
  });

  test('Start now is there from twenty seconds, not before', () async {
    narrator(3);
    final b = await book(1, 30);
    unawaited(n.start(b));
    await until(() => n.speech.waiting && n.speech.readyMs > 0, 'the first sentence');
    expect(n.speech.canStartNow, isFalse);
    n.startNow();
    await _pass(100);
    expect(n.waiting, isTrue);
    await until(() => n.speech.canStartNow, 'Start now');
    expect(n.speech.readyMs, inInclusiveRange(soonest, soonest + 9000));
    n.startNow();
    await until(() => !n.waiting, 'it starts');
    count();
    await until(() => deck.log.length > 20, 'twenty sentences');
    expect(waits, 0);
  });

  for (final (ahead, minutes) in const [('2', 2), ('5', 5), ('10', 10), ('20', 20), ('30', 30)]) {
    test('waits for $ahead minutes when that is chosen', () async {
      narrator(40, ahead: ahead);
      final b = await book(2, 40), ready = atEnd();
      unawaited(n.start(b));
      await until(() => n.speech.waiting, 'it waits');
      expect(n.speech.goalMs, minutes * minute);
      await until(() => !n.waiting, 'it starts');
      expect(ready(), inInclusiveRange(minutes * minute, (minutes + .3) * minute));
    });
  }

  group('as soon as it is safe', () {
    test('means twenty seconds for a voice that is faster than the reading', () async {
      narrator(2, ahead: 'safe');
      final b = await book(3, 5);
      unawaited(n.start(b));
      await until(() => n.playing && !n.waiting, 'it starts');
      expect(n.speech.readyMs, inInclusiveRange(soonest, soonest + 12000));
      count();
      await until(() => n.chapter == 2, 'two chapters', seconds: 40);
      expect(waits, 0);
    });

    test('means the whole chapter without a stop for a slow one', () async {
      narrator(.6, ahead: 'safe');
      final b = await book(2, 8);
      unawaited(n.start(b));
      await until(() => n.playing && !n.waiting, 'it starts');
      expect(n.speech.readyMs, greaterThan(8 * minute * .4));
      count();
      final d = deck.log.length;
      await until(() => n.chapter == 1 || waits > 0, 'the next chapter', seconds: 60);
      expect((n.chapter, waits), (1, 0));
      expect(deck.log.length, greaterThan(d));
    }, timeout: const Timeout(Duration(minutes: 2)));
  });

  test('a book shorter than the goal starts when all of it is ready', () async {
    narrator(6);
    final b = await book(2, 1);
    unawaited(n.start(b));
    await until(() => n.speech.waiting, 'it waits');
    expect(n.speech.goalMs, lessThan(4 * minute));
    await until(() => !n.waiting, 'it starts');
    await until(() => n.speech.toTheEnd, 'all of it');
    count();
    await until(() => b.progress == 1, 'the end');
    expect((n.playing, waits, n.problem), (false, 0, null));
  });

  test('a single short sentence is enough of a book', () async {
    narrator(1);
    final b = await book(1, .01);
    unawaited(n.start(b));
    await until(() => b.progress == 1, 'the end');
    expect(deck.log, hasLength(2));
  });

  test('half an hour at 1.3 times the speed of speech has no gap, over chapters', () async {
    narrator(1.3, ahead: '2');
    final b = await book(9, 4);
    unawaited(n.start(b));
    await until(() => n.playing && !n.waiting, 'it starts');
    count();
    await until(() => deck.log.isNotEmpty && deck.log.last.$2 - deck.log.first.$1 > 30 * minute, 'half an hour', seconds: 60);
    expect(waits, 0);
    expect(n.chapter, greaterThan(5));
    final gaps = [for (var i = 1; i < deck.log.length; i++) deck.log[i].$1 - deck.log[i - 1].$2]..sort();
    // A few of our milliseconds are a second there.
    expect(gaps[gaps.length ~/ 2], lessThan(1500), reason: '$gaps');
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('a voice slower than speech waits, plays for long, and says so before', () async {
    narrator(.55);
    final b = await book(1, 40);
    lib.settings.note('voiceSpeed.kitten', .55);
    unawaited(n.start(b));
    await until(() => n.speech.waiting && n.speech.minutes >= 1, 'a minute', seconds: 40);
    expect((n.speech.slow, n.speech.fast), (true, false));
    expect(n.speech.lasts(10 * minute)!.inMinutes, inInclusiveRange(20, 24));
    await until(() => !n.waiting, 'it starts', seconds: 60);
    count();
    final from = _now();
    await until(() => waits == 1, 'it runs dry', seconds: 60);
    expect(_now() - from, greaterThan(17 * minute));
    expect((n.playing, n.speech.why, n.speech.goalMs), (true, Why.dry, 2 * minute));
    final sentences = deck.log.length;
    await _pass(minute);
    expect(deck.log.length, sentences, reason: 'it does not stutter on with single sentences');
    await until(() => !n.waiting, 'it goes on', seconds: 60);
    expect(n.speech.readyMs, greaterThanOrEqualTo(2 * minute - 6000));
  }, timeout: const Timeout(Duration(minutes: 4)));

  test('a jump waits for half a minute and throws nothing away', () async {
    narrator(5, ahead: '2');
    final b = await book(4, 40);
    unawaited(n.start(b));
    await until(() => n.playing && !n.waiting, 'it starts');
    final said = voice.said.length;
    unawaited(n.nextChapter());
    await until(() => n.speech.waiting, 'it waits');
    expect((n.speech.why, n.speech.goalMs), (Why.jump, 30000));
    await until(() => !n.waiting, 'it goes on');
    expect(n.speech.chapter, 'Chapter 2');
    final before = voice.said.toList();
    expect(before.length, greaterThan(said));
    await n.previousChapter();
    await until(() => n.chapter == 0, 'back');
    expect((n.waiting, n.playing), (false, true));
    expect(n.speech.readyMs, greaterThan(2 * minute * .9), reason: 'the first chapter is still there');
    expect(voice.said.toSet(), hasLength(voice.said.length), reason: 'nothing is made twice');
  });

  test('a tap on the page or another voice neither ends the wait nor makes it shorter', () async {
    narrator(5);
    final b = await book(2, 40);
    unawaited(n.start(b));
    await until(() => n.speech.waiting && n.speech.readyMs > 40000, 'more than a jump would wait for');
    expect(Work.jobs.single.text, matches(r'^\d+:\d\d of 10 min ready$'), reason: 'the strip says it like the panel');
    var played = false;
    n.addListener(() => played |= n.playing && !n.waiting);
    unawaited(n.jump(n.section, n.speech.doc!.lens.first ~/ 400));
    await _pass(3000);
    expect((played, n.speech.waiting, n.speech.why, n.speech.goalMs), (false, true, Why.start, 10 * minute), reason: 'a line that is ready');
    unawaited(n.nextChapter());
    await until(() => n.speech.waiting && n.chapter == 1, 'it waits there');
    expect((n.speech.why, n.speech.goalMs), (Why.start, 10 * minute), reason: 'a line that is not');
    unawaited(n.setVoice(quickVoices[1]));
    await until(() => n.speech.waiting && n.speech.voice == quickVoices[1], 'the new voice');
    expect((played, n.holds, n.speech.why, n.speech.goalMs), (false, true, Why.start, 10 * minute));
    await until(() => n.speech.canStartNow, 'it may start');
    n.startNow();
    await until(() => played, 'it starts');
    expect(n.holds, isFalse);
    // After the wait a jump is short again.
    await n.previousChapter();
    unawaited(n.jump(n.section, n.speech.doc!.lens.first ~/ 2));
    await until(() => n.speech.waiting, 'the jump');
    expect((n.speech.why, n.speech.goalMs), (Why.jump, 30000));
    await n.pause();
    expect((n.holds, n.waiting), (false, false));
  });

  test('who asked to be told and begins before is not told any more', () async {
    narrator(8, ahead: '2');
    final b = await book(1, 40), told = <String>[];
    n.speech.onReady = (i) => told.add(i.title);
    unawaited(n.start(b));
    await until(() => n.speech.canStartNow, 'twenty seconds');
    n.tellMe();
    await n.play();
    await until(() => n.playing && !n.waiting, 'it reads');
    expect(n.speech.telling, isFalse);
    await until(() => n.speech.readyMs > 3 * minute, 'more than was asked for');
    expect(told, isEmpty);
    await n.pause();
  });

  test('what is ready starts at once, also after a restart', () async {
    narrator(30);
    final b = await book(1, 45);
    unawaited(n.start(b));
    await until(() => n.speech.stage == Stage.ahead, 'half an hour ahead');
    expect(n.speech.readyMs, greaterThanOrEqualTo(29 * minute));
    await n.shutDown();
    final made = voice.said.length;

    narrator(1);
    var waited = false;
    n.addListener(() => waited |= n.speech.waiting);
    await n.start(b);
    expect((n.playing, n.waiting, waited), (true, false, false));
    expect(voice.said.length, lessThan(3));
    expect(made, greaterThan(300));
  });

  test('it goes on getting ready while paused, and rests half an hour ahead', () async {
    narrator(40);
    final b = await book(2, 40);
    unawaited(n.start(b));
    await until(() => n.speech.waiting && n.speech.minutes >= 1, 'a minute');
    await n.pause();
    expect((n.playing, n.waiting, n.speech.waiting), (false, false, false));
    await until(() => n.speech.stage == Stage.ahead, 'it rests');
    expect(n.speech.readyMs, inInclusiveRange(30 * minute, 30.3 * minute));
    expect((deck.log.length, n.playing), (0, false));
    await n.play();
    await until(() => deck.log.isNotEmpty, 'it plays');
  });

  test('another speed only changes the time', () async {
    narrator(1.4);
    final b = await book(1, 40);
    lib.settings.note('voiceSpeed.kitten', 1.4);
    unawaited(n.start(b));
    await until(() => n.speech.waiting && n.speech.minutes >= 1, 'a minute');
    final ready = n.speech.readyMs, goal = n.speech.goalMs;
    expect((n.speech.fast, n.speech.slow, n.speech.lasts(goal)), (true, false, null));
    await n.setSpeed(2);
    expect(n.speech.readyMs, inInclusiveRange(ready, ready + 12000));
    expect(n.speech.goalMs, goal);
    expect((n.speech.fast, n.speech.slow), (false, true));
    expect(n.speech.lasts(goal)!.inMinutes, inInclusiveRange(13, 22));
    expect(n.speech.waiting, isTrue);
  });

  test('a new voice begins again and keeps what the old one made', () async {
    narrator(20);
    final b = await book(1, 40);
    unawaited(n.start(b));
    await until(() => !n.waiting && n.playing, 'it starts');
    final cache = Directory(p.join(dir.path, 'speech', b.id));
    final files = cache.listSync().map((f) => f.path).where((f) => f.endsWith('.flac')).toSet(), at = n.sentence;
    await n.pause();
    await n.setVoice(naturalVoices.first);
    unawaited(n.play());
    await until(() => n.speech.waiting, 'it waits');
    expect((n.sentence?.from, n.voice?.name, n.speech.voice?.name), (at?.from, 'Heart', 'Heart'));
    await until(() => !n.waiting, 'it goes on');
    final now = cache.listSync().map((f) => f.path).toSet();
    expect(now.containsAll(files), isTrue);
    await n.setVoice(quickVoices.first);
    await _pass(500);
    await until(() => !n.waiting, 'the old one again');
    await n.close();
    await _pass(8000);
    expect(voice.said.length, cache.listSync().where((f) => f.path.endsWith('.flac')).length, reason: 'nothing was made again');
  });

  test('the sleep timer stops at the border of a chapter, and it goes on from there', () async {
    narrator(10, ahead: '2');
    final b = await book(3, 2);
    unawaited(n.start(b));
    await until(() => n.playing && !n.waiting, 'it starts');
    n.setSleep(const Sleep.chapterEnd());
    count();
    await until(() => !n.playing, 'it stops');
    expect((n.chapter, n.sleep, waits, n.problem), (1, null, 0, null), reason: 'the next evening begins with the next chapter');
    final heard = deck.log.length;
    await n.play();
    await until(() => n.chapter == 1 && deck.log.length > heard + 2, 'the next chapter');
    expect(waits, 0);
  });

  test('Tell me when it is ready goes on without the reader and tells once', () async {
    narrator(20);
    final b = await book(1, 40), other = await book(1, 1, name: 'other');
    final told = <String>[];
    n.speech.onReady = (i) => told.add(i.id);
    unawaited(n.start(b));
    await until(() => n.speech.waiting && n.speech.minutes > 1, 'a minute');
    expect(Work.jobs.single.label, 'Getting your book ready');
    n.tellMe();
    expect((n.playing, n.waiting, n.speech.telling), (false, false, true));
    await n.close();
    expect(n.item, isNull);
    await n.headStart(other);
    expect(Work.jobs, hasLength(1));
    await until(() => told.isNotEmpty, 'it tells');
    await _pass(2000);
    expect(told, [b.id]);
    expect((n.speech.item, deck.log.length), (null, 0));
    expect(Work.jobs, isEmpty);
    await n.start(b);
    expect((n.playing, n.waiting), (true, false));
  });

  test('Stop in the notification stops the wait and the making', () async {
    narrator(3);
    final b = await book(1, 40);
    unawaited(n.start(b));
    await until(() => n.speech.waiting && n.speech.minutes >= 1, 'a minute');
    Work.stopAll();
    await until(() => !n.playing, 'it stops');
    expect((n.waiting, n.problem), (false, null));
    await _pass(8000);
    final made = voice.said.length;
    await _pass(20000);
    expect(voice.said, hasLength(made));
    unawaited(n.play());
    await until(() => n.speech.waiting || n.playing && !n.waiting, 'play goes on');
    await until(() => voice.said.length > made, 'more is made');
  });

  test('a weak battery only stops what nobody waits for', () async {
    narrator(30, ahead: '2');
    charge = (percent: 9, charging: false);
    final b = await book(1, 40);
    unawaited(n.start(b));
    await until(() => n.playing && !n.waiting, 'it starts');
    await until(() => n.speech.stage == Stage.saving, 'it rests');
    expect(n.speech.readyMs, lessThan(3 * minute));
    count();
    await until(() => deck.log.isNotEmpty && deck.log.last.$2 - deck.log.first.$1 > 6 * minute, 'six minutes');
    expect(waits, 0, reason: 'two minutes always stay ahead');
    charge = (percent: 9, charging: true);
    await until(() => n.speech.readyMs > 10 * minute, 'it goes on while charging');
  });

  test('a book that was read out before gets ready when it is opened, a new one does not', () async {
    narrator(30);
    final b = await book(1, 40);
    await n.headStart(b);
    await _pass(5000);
    expect((voice.said.length, n.speech.item), (0, null));
    lib.addSession(Session(id: 's', item: b.id, fmt: b.fmt, act: Act.listen, start: DateTime.now(), seconds: 60, from: 0, to: 0));
    await n.headStart(b);
    await until(() => n.speech.readyMs > 5 * minute, 'it gets ready');
    expect((n.item, n.playing), (null, false));
    n.leave(b);
    await _pass(3000);
    final made = voice.said.length;
    await _pass(10000);
    expect(voice.said, hasLength(made), reason: 'it stops when the book is closed');
  });

  test('books that are opened and closed in a hurry leave the last one', () async {
    narrator(30, ahead: '2');
    final a = await book(1, 4, name: 'a'), b = await book(1, 4, name: 'b');
    for (final i in [a, b]) {
      lib.addSession(Session(id: i.id, item: i.id, fmt: i.fmt, act: Act.listen, start: DateTime.now(), seconds: 60, from: 0, to: 0));
    }
    unawaited(n.headStart(a));
    n.leave(a);
    unawaited(n.headStart(b));
    unawaited(n.start(a));
    unawaited(n.start(b));
    await until(() => n.playing && !n.waiting, 'it reads');
    expect((n.item!.id, n.speech.item!.id, n.problem), (b.id, b.id, null));
    expect(voice.said.where((s) => s.contains('In a ')).length, lessThan(3));
    unawaited(n.start(a));
    await n.close();
    await _pass(3000);
    expect((n.item, n.speech.item, n.playing, n.waiting), (null, null, false, false));
  });

  test('a page that opens or closes while a book starts does not get between', () async {
    narrator(20);
    final a = await book(2, 3, name: 'one'), b = await book(2, 3, name: 'two');
    lib.addSession(Session(id: 's', item: a.id, fmt: 'fb2', act: Act.listen, start: DateTime(2026), seconds: 60, from: 0, to: 0));
    for (var ticks = 0; ticks < 24; ticks++) {
      final started = n.start(b);
      for (var i = 0; i < ticks; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      final head = n.headStart(a);
      if (ticks.isEven) n.leave(b);
      await Future.any([started, Future<void>.delayed(const Duration(milliseconds: 60))]);
      await head;
      expect((n.item?.id, n.speech.item?.id, n.doc?.item.id), (b.id, b.id, b.id), reason: 'after $ticks ticks');
      await n.close();
      await started;
    }
  });

  test('of two books started at once the second one reads', () async {
    narrator(20);
    final a = await book(2, 3, name: 'one'), b = await book(2, 3, name: 'two');
    for (var ticks = 0; ticks < 24; ticks++) {
      final first = n.start(a);
      for (var i = 0; i < ticks; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      final second = n.start(b);
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect((n.item?.id, n.speech.item?.id), (b.id, b.id), reason: 'after $ticks ticks');
      expect(n.sentence?.text, isNot(contains('one')));
      await n.close();
      await Future.wait([first, second]);
    }
  });

  test('a sentence nobody can say is left out, a broken voice is told', () async {
    narrator(20, ahead: '2');
    final b = await book(1, 5);
    voice.broken = 'number 3 of';
    unawaited(n.start(b));
    await until(() => deck.log.length > 6, 'it reads on');
    expect(n.problem, isNull);
    await n.close();
    voice.broken = '';
    await n.setVoice(naturalVoices.first);
    unawaited(n.start(b));
    await until(() => n.problem != null, 'it says so');
    expect((n.playing, n.waiting, n.problem), (false, false, 'This voice couldn\'t speak. Try another one.'));
    await n.jump(0, 1 << 20);
    expect(n.problem, isNotNull, reason: 'it is still broken');
    voice.broken = null;
    unawaited(n.play());
    await until(() => n.playing && !n.waiting, 'another try works', seconds: 30);
    expect(n.problem, isNull);
  });

  test('more can be made ready: this chapter, then the whole book', () async {
    narrator(60, ahead: '2');
    final b = await book(3, 45);
    lib.settings
      ..note('voiceSpeed.kitten', 60.0)
      ..set('speechRoom', 250);
    unawaited(n.start(b));
    await until(() => n.playing && !n.waiting, 'it starts');
    await n.pause();
    await until(() => n.speech.stage == Stage.ahead, 'it rests');
    final costs = n.speech.costs();
    expect(costs.map((c) => c.what), [More.chapter, More.book]);
    expect(costs.first.ms / minute, closeTo(45, 6));
    expect(costs.last.ms / minute, closeTo(135, 15));
    // How fast that is depends on what else the machine does.
    expect(costs.first.time!.inMilliseconds, closeTo((costs.first.ms - n.speech.readyMs) / n.speech.rate!, 1000));
    expect(n.speech.roomFor((what: More.book, ms: 0, bytes: 300 << 20, time: null)), 500);
    expect(n.speech.roomFor((what: More.book, ms: 0, bytes: 3000 << 20, time: null)), isNull);
    final job = n.speech.getMore(More.chapter);
    await until(() => n.speech.more != null, 'it begins');
    expect(Work.jobs.single.label, 'Getting more ready to listen');
    await n.close();
    await job;
    expect(n.speech.more, isNull);
    final first = voice.said.where((s) => s.contains('chapter 1')).length;
    expect(voice.said.where((s) => s.contains('chapter 2')), isEmpty);
    expect(first, greaterThan(400));
    await n.start(b);
    expect(n.speech.readyMs, greaterThan(28 * minute));
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('a new voice is timed before it is used', () async {
    narrator(4);
    final sims = <double>[];
    await n.speech.fit(Engine.quick);
    final speed = lib.settings.raw('voiceSpeed.kitten') as double;
    sims.add(speed);
    expect(speed, inInclusiveRange(2.5, 4.2));
    expect(lib.settings.raw('voiceSpeed.kitten.threads'), isA<int>());
    expect(n.speech.rateOf(Engine.quick), closeTo(speed, .01));
    expect(voice.stopped, isTrue);
    expect(Directory(p.join(dir.path, 'speech')).listSync(), isEmpty);
  });

  test('the threads that are kept, and the cores that count as fast', () {
    expect(pickThreads({2: 3.0, 4: 3.1}).$1, 2);
    expect(pickThreads({2: 3.0, 4: 4.0, 6: 4.2}).$1, 4);
    expect(pickThreads({2: 3.0, 4: 2.0}), (2, 3.0));
    expect(fastCores([1800, 1800, 1800, 1800, 2400, 2400, 2400, 3000]), 4);
    expect(fastCores([2000, 2000, 2000, 2000]), 4);
    expect(fastCores([1700, 1700, 1700, 1700, 1700, 1700, 2200, 2200]), 2);
    expect(fastCores([]), 0);
    expect(threadsToTry(), isNotEmpty);
  });

  test('the space is kept: old WAVs go first, then other books, then what was heard', () {
    narrator(1);
    final root = p.join(dir.path, 'speech');
    void clip(String book, String name, int s, int o, int age, {String end = 'flac'}) {
      final f = File(p.join(root, book, '$name.$end'))
        ..createSync(recursive: true)
        ..writeAsBytesSync(List.filled(1000, 1));
      f.setLastModifiedSync(DateTime(2026).subtract(Duration(days: age)));
      if (end == 'flac') File('${f.path}.json').writeAsStringSync('{"ms":1000,"quiet":[],"at":[$s,$o]}');
    }

    void fill() {
      clip('now', 'heard-old', 0, 0, 9);
      clip('now', 'heard', 1, 10, 1);
      clip('now', 'here', 2, 500, 20);
      clip('now', 'ahead', 2, 900, 30);
      clip('now', 'far', 7, 0, 40);
      clip('other', 'one', 0, 0, 3);
      clip('other', 'two', 5, 0, 2);
      clip('now', 'wav', 0, 0, 0, end: 'wav');
      clip('now', 'needed', 0, 0, 90, end: 'wav');
    }

    List<String> left(int room) {
      if (Directory(root).existsSync()) Directory(root).deleteSync(recursive: true);
      fill();
      tidySpeech(root, room, places: {'now': [2, 500]}, now: {'now'}, keep: {p.join(root, 'now', 'needed.wav')});
      return [for (final f in Directory(root).listSync(recursive: true)) if (f is File && !f.path.endsWith('.json')) p.basenameWithoutExtension(f.path)]..sort();
    }

    expect(left(100000), hasLength(9));
    expect(left(9000), isNot(contains('wav')));
    expect(left(7500), ['ahead', 'far', 'heard', 'heard-old', 'here', 'needed', 'two']);
    expect(left(5500), ['ahead', 'far', 'heard', 'here', 'needed']);
    expect(left(0), ['ahead', 'far', 'here', 'needed'], reason: 'what lies ahead always stays');
  });

  test('going on to the next sentence during the first wait reads as soon as a jump would, and nothing waits any more', () async {
    narrator(8);
    final b = await book(3, 12);
    await n.start(b, s: 0, o: 0).timeout(const Duration(milliseconds: 1), onTimeout: () {});
    await until(() => n.speech.waiting && n.speech.readyMs > minute, 'a minute');
    unawaited(n.forward());
    await until(() => n.playing && !n.waiting, 'reading');
    expect(n.speech.waiting, isFalse, reason: 'the panel would stay over a book that is read');
  });

  List<String> heard() => [for (final (_, _, path) in deck.log) _Voice.of[path]!];

  test('Last sentence on the first one begins it again, and the book is not finished', () async {
    narrator(20, ahead: '2');
    final b = await book(2, 3);
    unawaited(n.start(b));
    await until(() => n.playing && !n.waiting, 'it starts');
    final first = n.sentence;
    await n.back();
    await until(() => n.playing && !n.waiting, 'it goes on');
    expect((n.sentence, n.section, b.progress < .5), (first, 0, true));
    await until(() => deck.log.length > 2, 'it reads on');
  });

  test('Last sentence before anything was read goes to the start too', () async {
    narrator(3, ahead: '2');
    final b = await book(2, 3);
    unawaited(n.start(b));
    await until(() => n.speech.waiting, 'it waits');
    expect(b.place, isNull);
    await n.back().timeout(const Duration(milliseconds: 5), onTimeout: () {});
    expect((b.progress, n.playing), (0, true));
    await until(() => deck.log.isNotEmpty, 'it reads', seconds: 30);
    expect(heard().first, 'Chapter 1');
  });

  test('a book without a word says so', () async {
    narrator(20);
    final f = File(p.join(dir.path, 'stars.md'))..writeAsStringSync('* * *\n\n* * *\n');
    final b = (await Importer(lib).add([f.path])).added.single;
    for (final go in [() => n.start(b), n.play, n.back, n.forward]) {
      await go();
      expect((n.playing, n.waiting, n.problem), (false, false, 'There are no words in this book that could be read out.'));
      expect(b.progress, 0);
    }
  });

  test('Pause holds in the breath around a heading, and Listen goes on from there', () async {
    narrator(40, ahead: '2');
    final b = await book(6, .1);
    unawaited(n.start(b));
    // Without anything in the queue the narrator takes the breath itself, with it the player does.
    for (var k = 1; k < 5; k++) {
      await until(() => deck.log.where((x) => _Voice.of[x.$3]!.startsWith('Chapter')).length == k, 'title $k');
      await n.pause();
      final said = deck.log.length;
      await _pass(4000);
      expect((n.playing, deck.log.length), (false, said));
      await n.play();
    }
    await until(() => b.progress == 1, 'the end');
    expect(heard().toSet(), hasLength(heard().length), reason: 'nothing is said twice');
    expect(heard(), hasLength(voice.said.length), reason: 'and nothing is left out');
  });

  test('Pause right after Next chapter holds, and Listen begins that chapter', () async {
    narrator(30, ahead: '2');
    final b = await book(3, 20);
    unawaited(n.start(b));
    await until(() => n.playing && !n.waiting, 'it starts');
    for (final ticks in [0, 1, 3, 9]) {
      final before = deck.log.length, moved = n.nextChapter();
      for (var i = 0; i < ticks; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      await n.pause();
      await moved.timeout(const Duration(milliseconds: 100), onTimeout: () {});
      await _pass(12000);
      expect((n.playing, n.waiting, deck.log.length, n.chapter), (false, false, before, 1), reason: 'after $ticks ticks');
      unawaited(n.play());
      await until(() => deck.log.length > before, 'it reads');
      expect(heard()[before], 'Chapter 2');
      await n.jump(0, 0);
      await until(() => n.playing && !n.waiting, 'back');
    }
  });

  test('Pause while a book opens keeps it quiet', () async {
    narrator(30, ahead: '2');
    final b = await book(1, 5), started = n.start(b);
    await n.pause();
    await started;
    await _pass(20000);
    expect((n.playing, deck.log.length, n.item?.id), (false, 0, b.id));
    unawaited(n.play());
    await until(() => deck.log.isNotEmpty, 'it reads');
  });

  test('with End of chapter as the setting every evening has its own chapter', () async {
    lib.settings.set('sleep', 'chapter');
    for (var evening = 1; evening <= 3; evening++) {
      narrator(30, ahead: '2');
      final b = lib.everything.firstOrNull ?? await book(3, .5);
      unawaited(n.start(b));
      await until(() => deck.log.isNotEmpty && !n.playing, 'it sleeps');
      expect(heard().first, 'Chapter $evening');
      expect(heard().every((s) => s.contains('hapter $evening')), isTrue);
      expect(heard().length, greaterThan(4));
      if (evening < 3) await n.shutDown();
    }
    expect(lib.everything.single.progress, 1);
  });

  test('a timer in minutes begins with the first words', () async {
    addTearDown(() => clock = DateTime.now);
    narrator(4, ahead: '2');
    final b = await book(1, 10);
    unawaited(n.start(b));
    await until(() => n.speech.waiting, 'it waits');
    n.setSleep(const Sleep.minutes(1));
    expect(n.sleepLabel, '1 min');
    clock = () => DateTime.now().add(const Duration(minutes: 2));
    await until(() => n.playing && !n.waiting, 'it starts');
    await until(() => deck.log.length > 5, 'it reads on');
    clock = () => DateTime.now().add(const Duration(minutes: 4));
    await until(() => !n.playing, 'it sleeps');
    expect(n.sleep, isNull);
  });

  test('a book keeps its language when the voice is changed and changed back', () async {
    narrator(30, ahead: '2', id: 'w_lina');
    Directory(packs.dir(Pack.world)).createSync(recursive: true);
    for (final f in [...Pack.world.files, 'done']) {
      File(p.join(packs.dir(Pack.world), f)).writeAsStringSync('x');
    }
    final b = await book(1, 3);
    b.language = 'fr';
    unawaited(n.start(b));
    await until(() => n.playing && !n.waiting, 'it starts');
    expect(voice.langs, {'fr'});
    await n.setVoice(quickVoices[1]);
    await until(() => n.playing && !n.waiting, 'Ada');
    expect(voice.langs, {'fr', 'en'});
    voice.langs.clear();
    voice.said.clear();
    Directory(p.join(dir.path, 'speech')).listSync(recursive: true).whereType<File>().forEach((f) => f.deleteSync());
    n.speech.lost();
    await n.setVoice(worldVoices.first);
    await until(() => voice.said.length > 3, 'Lina again');
    expect((n.speech.lang, voice.langs.last), ('fr', 'fr'));
    n.speech.use(worldVoices.first, lang: 'yo');
    expect(n.speech.lang, 'en', reason: 'Worldwide is silent in a language it does not know');
  });

  test('clearing the made speech never ends the reading', () async {
    narrator(8, ahead: '2');
    final b = await book(1, 40);
    unawaited(n.start(b));
    await until(() => n.speech.waiting && n.speech.minutes >= 1, 'a minute');
    await n.clearCache();
    expect((n.playing, n.waiting, n.speech.waiting), (true, true, true));
    expect(n.speech.readyMs, lessThan(minute));
    await until(() => deck.log.length > 3, 'it starts by itself');
    // Now while it waits for a single sentence, then while it plays.
    for (final to in [9000, 21000, 33000]) {
      unawaited(n.jump(0, to));
      await until(() => n.waiting, 'it needs a moment');
      await n.clearCache();
      final had = deck.log.length;
      await until(() => deck.log.length > had + 2, 'it goes on');
      await n.clearCache();
      final then = deck.log.length;
      await until(() => deck.log.length > then + 3, 'still');
      expect((n.playing, n.problem), (true, null));
    }
  });

  test('moving in the chapter while paused stays quiet', () async {
    narrator(30, ahead: '2');
    final b = await book(2, 10);
    unawaited(n.start(b));
    await until(() => n.playing && !n.waiting, 'it starts');
    await n.pause();
    final had = deck.log.length;
    await n.seekInChapter(n.chapterLengthMs ~/ 2);
    await _pass(8000);
    expect((n.playing, deck.log.length, n.chapter), (false, had, 0));
    expect(n.part, closeTo(.5, .05));
    await n.play();
    await until(() => deck.log.length > had, 'it reads from there');
  });

  test('Listen at a new place that was chosen while paused waits for enough, like a jump', () async {
    narrator(8, ahead: '2');
    final b = await book(3, 40);
    unawaited(n.start(b));
    await until(() => n.playing && !n.waiting, 'it starts');
    await n.pause();
    voice.rate = 2;
    await n.nextChapter();
    expect((n.chapter, n.waiting, n.speech.readyMs < soonest), (1, false, true), reason: 'one sentence is there');
    unawaited(n.play());
    await until(() => n.speech.waiting, 'it waits');
    expect((n.speech.why, n.playing), (Why.jump, true));
    await until(() => !n.waiting, 'it reads');
    expect(n.speech.readyMs, greaterThan(soonest));
  });

  test('the first words wait for the big word of the loader, and for nothing after Start now', () async {
    for (final hurry in [false, true]) {
      narrator(1.5, ahead: '2', beat: const Duration(milliseconds: 250));
      final b = await book(1, 20, name: '$hurry');
      var ended = 0, was = false;
      n.speech.addListener(() {
        if (was && !n.speech.waiting && ended == 0) ended = _now();
        was |= n.speech.waiting;
      });
      unawaited(n.start(b));
      if (hurry) {
        await until(() => n.speech.canStartNow, 'Start now');
        await _pass(50000);
        ended = _now();
        n.startNow();
      }
      await until(() => deck.log.isNotEmpty, 'it reads');
      final beat = (deck.log.first.$1 - ended) / _scale;
      hurry ? expect(beat, lessThan(200)) : expect(beat, inInclusiveRange(245, 700));
      if (!hurry) await n.shutDown();
    }
  });

  group('a damaged voice', () {
    late int loads;
    late Completer<NaturalSpeaker>? hangs;
    Narrator real() {
      narrator(30, ahead: '2');
      final speech = Speech(lib, lib.settings, packs, p.join(dir.path, 'speech'), speak: (_) {
        loads++;
        return hangs?.future ?? Future.value(voice);
      }, battery: () async => null, now: _now);
      return n = Narrator(lib, lib.settings, packs, p.join(dir.path, 'speech'), speech: speech, deck: () => deck, breath: Duration.zero, beat: Duration.zero);
    }

    setUp(() {
      loads = 0;
      hangs = null;
      lib.settings.note('voiceSpeed.kitten.threads', 2);
    });

    File model() => File(p.join(packs.dir(Pack.quick), 'model.onnx'));
    const damaged = 'The files of the Quick voices are damaged. Get them again, and the reading goes on.', fell = 'all4one closed while it loaded the Quick voices. Getting them again puts that right.';

    test('is never loaded, whether it is cut short, changed or gone', () async {
      real();
      final b = await book(1, 5);
      for (final harm in <void Function(File)>[(f) => f.writeAsStringSync('a voice, but sho'), (f) => f.writeAsStringSync('a voice, but shor\u0001'), (f) => f.deleteSync()]) {
        model().writeAsStringSync('a voice, but short');
        await packs.vouch(Pack.quick);
        expect((await packs.sound(Pack.quick), packs.ready(Pack.quick)), (true, true));
        harm(model());
        unawaited(n.start(b));
        await until(() => n.problem != null, 'it says so');
        expect((n.playing, n.waiting, n.problem, n.speech.broken, loads), (false, false, damaged, Pack.quick, 0));
        expect(packs.ready(Pack.quick), isFalse, reason: 'it can be downloaded again');
        await n.close();
      }
      model().writeAsStringSync('a voice, but short');
      await packs.vouch(Pack.quick);
      unawaited(n.start(b));
      await until(() => deck.log.isNotEmpty, 'it reads with new files');
      expect((loads, n.problem, n.speech.broken), (1, null, null));
    });

    test('that ended the app is not loaded again', () async {
      hangs = Completer();
      real();
      final b = await book(1, 5);
      unawaited(n.start(b));
      await until(() => loads == 1, 'it loads');
      // The app is gone here. The next one finds the same store.
      n = real();
      unawaited(n.start(b));
      await until(() => n.problem != null, 'it says so');
      expect((n.problem, loads), (fell, 1));
      expect(packs.ready(Pack.quick), isFalse);
    });

    test('is tried once more when its files are whole, since somebody may have closed the app', () async {
      await packs.vouch(Pack.quick);
      hangs = Completer();
      final b = await book(1, 5);
      for (var run = 1; run <= 2; run++) {
        real();
        unawaited(n.start(b));
        await until(() => loads == run, 'load $run');
      }
      real();
      unawaited(n.start(b));
      await until(() => n.problem != null, 'it says so');
      expect((n.problem, loads), (fell, 2));
    });

    test('a pack from an older version is summed up after its first good load', () async {
      real();
      expect(await packs.sound(Pack.quick), isNull);
      unawaited(n.start(await book(1, 5)));
      await until(() => deck.log.isNotEmpty, 'it reads');
      expect(await packs.sound(Pack.quick), isTrue);
    });

    test('a folder that was taken away counts as gone at once', () {
      narrator(1);
      expect(packs.ready(Pack.quick), isTrue);
      Directory(packs.dir(Pack.quick)).deleteSync(recursive: true);
      expect(packs.ready(Pack.quick), isFalse);
    });
  });
}

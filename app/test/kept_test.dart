import 'dart:async';
import 'dart:io';

import 'package:all4one/audio/ears.dart';
import 'package:all4one/audio/kept.dart';
import 'package:all4one/audio/matcher.dart';
import 'package:all4one/audio/narrator.dart';
import 'package:all4one/audio/packs.dart';
import 'package:all4one/audio/voices.dart';
import 'package:all4one/data/db.dart';
import 'package:all4one/data/importer.dart';
import 'package:all4one/data/library.dart';
import 'package:all4one/data/models.dart';
import 'package:all4one/data/settings.dart';
import 'package:all4one/platform/work.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart' hide Matcher;
import 'package:media_kit/media_kit.dart' show MediaKit;
import 'package:path/path.dart' as p;

/// Counts how many heavy models there are, without loading one.
class _Models {
  int made = 0, alive = 0, most = 0;
  Completer<void>? slow;
  Kept<int> keep(Duration idle) => Kept(() async {
        await slow?.future;
        most = (++alive) > most ? alive : most;
        return ++made;
      }, (_) async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        alive--;
      }, idle);
}

void main() {
  group('a kept model', () {
    testWidgets('is shared, and freed after the time without work', (t) async {
      final m = _Models(), k = m.keep(const Duration(minutes: 3));
      expect(await k.use((v) async => v), 1);
      await t.pump(const Duration(minutes: 2));
      expect(await k.use((v) async => v), 1);
      await t.pump(const Duration(minutes: 2, seconds: 59));
      expect(m.alive, 1);
      await t.pump(const Duration(seconds: 2));
      await t.pump(const Duration(seconds: 1));
      expect((m.alive, k.loaded), (0, false));
      expect(await k.use((v) async => v), 2);
      unawaited(k.free());
      await t.pump(const Duration(seconds: 1));
    });

    testWidgets('stays through a job that is longer than that', (t) async {
      final m = _Models(), k = m.keep(const Duration(seconds: 60)), job = Completer<void>();
      final done = k.use((_) => job.future);
      await t.pump(const Duration(minutes: 10));
      expect(m.alive, 1);
      unawaited(k.relax());
      await t.pump(const Duration(seconds: 1));
      expect(m.alive, 1, reason: 'a lack of memory does not take it from a job');
      job.complete();
      await done;
      unawaited(k.relax());
      await t.pump(const Duration(seconds: 1));
      expect(m.alive, 0);
    });

    testWidgets('is never there two times', (t) async {
      final m = _Models(), k = m.keep(const Duration(seconds: 60));
      final both = Future.wait([k.use((v) async => v), k.use((v) async => v)]);
      await t.pump();
      expect(await both, [1, 1]);
      unawaited(k.free());
      final next = k.use((v) async => v);
      await t.pump(const Duration(seconds: 1));
      expect(await next, 2);
      expect(m.most, 1);
      unawaited(k.free());
      await t.pump(const Duration(seconds: 1));
    });

    testWidgets('is tried again after it failed to load', (t) async {
      var fail = true;
      final k = Kept<int>(() async => fail ? throw StateError('no') : 7, (_) async {}, const Duration(seconds: 1));
      await expectLater(k.use((v) async => v), throwsStateError);
      expect(k.loaded, isFalse);
      fail = false;
      expect(await k.use((v) async => v), 7);
      await t.pump(const Duration(seconds: 2));
      expect(k.loaded, isFalse);
    });
  });

  group('in the app', () {
    late Directory dir;
    late Store store;
    late Library lib;
    late PackStore packs;
    setUp(() {
      dir = Directory.systemTemp.createTempSync('a4kept');
      store = Store(p.join(dir.path, 'a.db'));
      lib = Library(store, p.join(dir.path, 'books'), Settings(store));
      packs = PackStore(p.join(dir.path, 'models'));
    });
    tearDown(() {
      store.close();
      dir.deleteSync(recursive: true);
    });

    void install(Pack k) {
      Directory(packs.dir(k)).createSync(recursive: true);
      for (final f in [...k.files, 'done']) {
        File(p.join(packs.dir(k), f)).writeAsStringSync('x');
      }
    }

    Item audiobook(int chapters) {
      final i = Item(id: 'a', kind: Kind.audio, fmt: 'mp3', title: 'Book', author: 'Someone', addedAt: DateTime(2026))
        ..file = 'a.mp3'
        ..durationMs = chapters * 60000;
      lib.add(i, chapters: [for (var n = 0; n < chapters; n++) Chapter('$n', n * 60000, (n + 1) * 60000)], tracks: [Track('a.mp3', 0, chapters * 60000)]);
      return i;
    }

    test('one recogniser hears chapter after chapter', () async {
      install(Pack.ears);
      final made = <_Ears>[];
      final m = Matcher(lib, packs, dir.path, listen: (_) async => (made..add(_Ears())).last, decode: (_, _, {required startMs, required lengthMs}) async {});
      final book = audiobook(4);
      expect(await m.ask(book, null, 0), isTrue);
      expect(await m.ask(book, null, 1, ahead: false), isTrue);
      for (var n = 2; n < 4; n++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
        expect(await m.ask(book, null, n, ahead: false), isTrue);
      }
      expect(made, hasLength(1));
      expect(made.single.jobs, 4);
      expect(m.ears.idle, const Duration(seconds: 60));
      await m.relax();
      expect(made.single.stopped, isTrue);
    });

    test('Stop ends the chapter in the middle, and the next ask starts again', () async {
      install(Pack.ears);
      final ears = _Ears(wait: Completer());
      final m = Matcher(lib, packs, dir.path, listen: (_) async => ears, decode: (_, _, {required startMs, required lengthMs}) async {});
      final book = audiobook(2), first = m.ask(book, null, 0);
      while (ears.jobs == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 2));
      }
      m.stopAll();
      expect(await first, isFalse);
      expect(m.hasChapter(book, 0), isFalse);
      expect(m.failed(book, 0), isFalse);
      ears.wait = null;
      expect(await m.ask(book, null, 0), isTrue);
      await m.shutDown();
    });

    test('a Stop while the sound is read is not lost, and lasts until somebody asks again', () async {
      install(Pack.ears);
      final ears = _Ears(), sound = [Completer<void>()], ends = <bool>[];
      final m = Matcher(lib, packs, dir.path, listen: (_) async => ears, decode: (_, _, {required startMs, required lengthMs}) => sound.last.future)..onEnd = (_, _, ok) => ends.add(ok);
      final book = audiobook(2), first = m.ask(book, null, 0);
      expect(m.now(book)?.what, 'Turning speech into text');
      await Future<void>.delayed(const Duration(milliseconds: 5));
      Work.jobs.single.stop();
      expect(m.now(book), isNull, reason: 'it is gone from the screen at once');
      sound.single.complete();
      expect(await first, isFalse);
      expect(ears.jobs, 0);
      expect(m.failed(book, 0), isFalse);
      expect(ends, isEmpty);
      expect((m.off(book), await m.ask(book, null, 1)), (true, false), reason: 'the next chapter does not begin by itself');
      m.on(book);
      expect(await m.ask(book, null, 0), isTrue);
      expect(ends, [true]);
      await m.shutDown();
    });

    test('neither is a jump to another chapter', () async {
      install(Pack.ears);
      final ears = _Ears(), sound = Completer<void>(), heard = <int>[];
      final m = Matcher(lib, packs, dir.path, listen: (_) async => ears, decode: (_, _, {required startMs, required lengthMs}) {
        heard.add(startMs ~/ 60000);
        return heard.length == 1 ? sound.future : Future.value();
      });
      final book = audiobook(4), first = m.ask(book, null, 0);
      while (heard.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 2));
      }
      final jump = m.ask(book, null, 2);
      sound.complete();
      expect((await first, await jump), (false, true));
      expect(heard.take(2), [0, 2]);
      expect(m.hasChapter(book, 0), isFalse);
      await m.shutDown();
    });

    test('a transcription that was asked for begins when the recogniser arrives, after a restart too', () async {
      final book = audiobook(3);
      Matcher make() => Matcher(lib, packs, dir.path, listen: (_) async => _Ears(), decode: (_, _, {required startMs, required lengthMs}) async {});
      final gone = make()..wish(book, 1);
      expect(gone.now(book), isNull);
      await gone.shutDown();
      final m = make(), done = Completer<int>();
      m.onEnd = (_, n, _) => done.complete(n);
      install(Pack.ears);
      await packs.remove(Pack.voices);
      expect(await done.future.timeout(const Duration(seconds: 5)), 1);
      expect(m.hasChapter(book, 1), isTrue);
      await m.shutDown();
    });

    test('a transcription that the end of the app cut off goes on where it was', () async {
      install(Pack.ears);
      final i = Item(id: 'long', kind: Kind.audio, fmt: 'mp3', title: 'long', author: '', addedAt: DateTime(2026))..file = 'a.mp3';
      lib.add(i, chapters: [const Chapter('0', 0, 20 * 60000)], tracks: [const Track('a.mp3', 0, 20 * 60000)]);
      final heard = <int>[], stuck = Completer<void>();
      Matcher make(bool dies) => Matcher(lib, packs, dir.path, listen: (_) async => _Ears(), decode: (_, _, {required startMs, required lengthMs}) {
            heard.add(startMs ~/ 60000);
            return dies && heard.length == 3 ? stuck.future : Future.value();
          });
      // Killed, so nothing of it comes to an end.
      unawaited(make(true).ask(i, null, 0));
      while (heard.length < 3) {
        await Future<void>.delayed(const Duration(milliseconds: 2));
      }
      lib.settings.reset();
      expect(heard, [0, 5, 10]);
      heard.clear();
      final m = make(false), done = Completer<bool>();
      m.onEnd = (_, _, ok) => done.complete(ok);
      await m.goOn();
      expect(await done.future.timeout(const Duration(seconds: 5)), isTrue);
      expect(heard, [10, 15], reason: 'what was heard before is not listened to again');
      final words = store.words('long', 0)!.$2;
      expect({for (var k = 1; k < words.length; k += 3) (words[k] as int) ~/ 60000}, [0, 5, 10, 15]);
      expect(lib.settings.raw('hearNow'), isNull);
      expect(File(p.join(dir.path, 'heard.json')).existsSync(), isFalse);
      await m.shutDown();
      stuck.complete();
    });

    test('one that the reader stopped does not begin again, one that Android stopped does when the reader is back', () async {
      install(Pack.ears);
      final book = audiobook(2), ears = _Ears(wait: Completer());
      final m = Matcher(lib, packs, dir.path, listen: (_) async => ears, decode: (_, _, {required startMs, required lengthMs}) async {});
      Future<void> stop({required bool late}) async {
        final run = m.ask(book, null, 0), before = ears.jobs;
        while (ears.jobs == before) {
          await Future<void>.delayed(const Duration(milliseconds: 2));
        }
        expect(Work.jobs.single.again, isTrue);
        Work.jobs.single.stop(late: late);
        await run;
      }

      await stop(late: true);
      expect(lib.settings.raw('hearNow'), 'a/0/1');
      ears.wait = Completer();
      final before = ears.jobs;
      m.nudge();
      while (ears.jobs == before) {
        await Future<void>.delayed(const Duration(milliseconds: 2));
      }
      Work.jobs.single.stop();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(lib.settings.raw('hearNow'), isNull);
      final n = ears.jobs;
      m.nudge();
      await m.goOn();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(ears.jobs, n);
      await m.shutDown();
    });

    test('punctuation says how far it is', () async {
      final book = audiobook(2), seen = <double>[];
      store.setWords('a', 0, 'heard', ['hello', 0, 100]);
      install(Pack.points);
      final m = Matcher(lib, packs, dir.path, point: (_, data, onPart) async {
        onPart(.5);
        return ['Hello.', data[1], data[2]];
      });
      m.addListener(() {
        if (m.now(book) case final b?) seen.add(b.part);
      });
      expect(await m.polish(book, 0), isTrue);
      expect(seen, containsAllInOrder([0, .5]));
      expect(m.now(book), isNull);
      await m.shutDown();
    });

    test('plain transcripts get their punctuation as soon as the pack is there', () async {
      final book = audiobook(3);
      for (var n = 0; n < 2; n++) {
        store.setWords('a', n, 'heard', ['hello', 0, 100]);
      }
      store.setWords('a', 2, 'match', [0, 0]);
      final m = Matcher(lib, packs, dir.path, point: (_, data, _) async => ['Hello.', data[1], data[2]]);
      await m.polishAll();
      expect(m.plain(book, 0), isTrue, reason: 'there is no pack yet');
      install(Pack.points);
      final told = Completer<void>();
      m.addListener(() {
        if (!m.plain(book, 0) && !m.plain(book, 1) && !told.isCompleted) told.complete();
      });
      // Any news from the store will do.
      await packs.remove(Pack.voices);
      await told.future.timeout(const Duration(seconds: 5));
      expect(store.wordSource('a', 1), 'told');
      expect(store.words('a', 1)!.$2, ['Hello.', 0, 100]);
      expect(store.wordSource('a', 2), 'match');
      await m.shutDown();
    });

    test('books share one speaker, and it goes when memory is short and nobody listens', () async {
      MediaKit.ensureInitialized();
      install(Pack.voices);
      final made = <_Speaker>[], set = lib.settings;
      final books = (await Importer(lib).add([p.absolute('test/fixtures/tiny.epub'), p.absolute('test/fixtures/tiny.fb2')])).added;
      final n = Narrator(lib, set, packs, p.join(dir.path, 'speech'), speak: (_) async => (made..add(_Speaker())).last);
      for (final b in [...books, ...books]) {
        await n.start(b);
        expect(n.problem, isNull);
        await n.relax();
        expect(made.last.stopped, isFalse, reason: 'it is speaking');
        await n.close();
      }
      expect(made, hasLength(1));
      expect(n.speaker.idle, const Duration(minutes: 3));
      while (n.speaker.busy) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      await n.relax();
      expect(made.single.stopped, isTrue);
      await n.clearCache();
      await n.start(books.first);
      expect(made, hasLength(2));
      await n.shutDown();
      expect(made.last.stopped, isTrue);
    });

    test('clearing the cached narration goes on with the same sentence and makes the rest again', () async {
      MediaKit.ensureInitialized();
      install(Pack.voices);
      final speaker = _Speaker(), set = lib.settings, cache = Directory(p.join(dir.path, 'speech'));
      final book = (await Importer(lib).add([p.absolute('test/fixtures/tiny.epub')])).added.single;
      final n = Narrator(lib, set, packs, cache.path, speak: (_) async => speaker);
      List<String> files() => [for (final f in cache.listSync(recursive: true)) if (f.path.endsWith('.flac')) f.path]..sort();
      Future<void> settled() async {
        for (var still = 0, n = 0; still < 40 || n == 0; still++) {
          await Future<void>.delayed(const Duration(milliseconds: 5));
          if (speaker.said.length != n) still = 0;
          n = speaker.said.length;
        }
      }

      await n.start(book);
      await n.pause();
      await settled();
      expect(files().length, greaterThan(1));
      final before = files(), told = speaker.said.length, now = speaker.said.first, at = n.sentence;
      await n.clearCache();
      await settled();
      expect(files(), before);
      expect(speaker.said.skip(told), isNot(contains(now)), reason: 'the current sentence was kept');
      expect(speaker.said.skip(told), hasLength(before.length - 1));
      expect((n.sentence, n.problem), (at, null));

      cache.deleteSync(recursive: true);
      await n.forward();
      expect(n.problem, isNull);
      expect(files(), isNotEmpty, reason: 'a missing sentence is made again');
      await n.shutDown();
    });
  });

  test('Put every setting back keeps the language, the first start and the measured voices', () {
    final s = Settings(Store(':memory:'))
      ..set('lang', 'yo')
      ..set('welcomed', true)
      ..set('voiceSpeed.kokoro', 1.4)
      ..set('hearWish', 'a/1')
      ..set('notesAsked', true)
      ..set('theme', 'black');
    s.reset();
    expect([s.raw('lang'), s.raw('welcomed'), s.raw('voiceSpeed.kokoro'), s.raw('theme')], ['yo', true, 1.4, null]);
    expect((s.raw('hearWish'), s.raw('notesAsked')), ('a/1', true), reason: 'a transcription that waits for its pack is no setting');
  });
}

class _Ears implements Ears {
  _Ears({this.wait});
  Completer<void>? wait;
  int jobs = 0;
  bool stopped = false;
  @override
  Future<List<Heard>> hear(String wav, void Function(double part) onPart) async {
    jobs++;
    await wait?.future;
    onPart(1);
    return [('HELLO', 0, 200), ('THERE', 300, 500)];
  }

  @override
  void hush() => wait?.isCompleted == false ? wait!.complete() : null;
  @override
  Future<void> stop() async => stopped = true;
  @override
  Object? noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Speaker implements NaturalSpeaker {
  final said = <String>[];
  bool stopped = false;
  @override
  Future<void> make(String text, int sid, String out, {String lang = 'en', (int, int)? at}) async {
    said.add(text);
    keepClip(out, Float32List(24000 * 4), 24000, at: at);
  }

  @override
  Future<void> stop() async => stopped = true;
  @override
  Object? noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

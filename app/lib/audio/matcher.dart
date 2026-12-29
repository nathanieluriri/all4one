import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../data/lang.dart';
import '../data/library.dart';
import '../data/models.dart';
import '../data/pairing.dart';
import '../platform/work.dart';
import '../reader/document.dart';
import 'align.dart';
import 'ears.dart';
import 'kept.dart';
import 'packs.dart';
import 'punctuate.dart';
import 'sentences.dart';

/// What is done for a book right now, and how far it is.
typedef Busy = ({String what, int chapter, double part});

class _Job {
  _Job(this.audio, this.pair, this.chapter, this.asked);
  final Item audio;
  final Pairing? pair;
  final int chapter;

  /// Whether the reader wants this one, and it isn't only done ahead.
  final bool asked;
  final done = Completer<bool>();
  double part = 0;
  bool stop = false;
  String get key => '${audio.id}/$chapter';
  String get verb => t(pair == null ? 'match.writing' : 'match.matching');
}

/// Listens to audiobook chapters on the device, either to time the words of the
/// linked ebook or to write the words down when there is no ebook.
class Matcher extends ChangeNotifier {
  Matcher(this.lib, this.packs, this.dir, {Future<Ears> Function(String dir) listen = Ears.start, this.decode = decodeSound, this.point = punctuate})
      : ears = Kept(() async {
          // A damaged model would end the whole app.
          if (await packs.sound(Pack.ears) == false) {
            packs.spoil(Pack.ears);
            throw StateError('damaged');
          }
          return listen(packs.dir(Pack.ears));
        }, (e) => e.stop(), const Duration(seconds: 60)) {
    packs.addListener(_packs);
  }
  final Library lib;
  final PackStore packs;
  final String dir;

  /// Stays a while after the last chapter, since the next one often follows.
  final Kept<Ears> ears;
  final Future<void> Function(String from, String out, {required int startMs, required int lengthMs}) decode;
  final Future<List<Object?>> Function(String dir, List<dynamic> data, void Function(double part) onPart) point;

  /// Hears about each chapter that the reader waited for, unless a Stop ended it.
  void Function(Item audio, int chapter, bool ok)? onEnd;
  final _queue = <_Job>[];
  final _failed = <String>{};

  /// Books that the reader stopped the work for. They wait until it is asked for again.
  final _off = <String>{};
  _Job? _now;

  bool wants(Item audio) => audio.extra['hear'] == true;
  bool has(Item audio) => lib.store.wordChapters(audio.id) > 0;
  bool hasChapter(Item audio, int n) => lib.store.wordSource(audio.id, n) != null;
  int doneIn(Item audio) => lib.store.wordChapters(audio.id);

  /// What is done for [audio], in any of its chapters.
  Busy? now(Item audio) {
    final job = _now;
    if (job != null && !job.stop && job.audio.id == audio.id && !_polishing.containsKey(job.key)) return (what: job.verb, chapter: job.chapter, part: job.part);
    for (final e in _pointing.entries) {
      final at = e.key.lastIndexOf('/');
      if (e.key.substring(0, at) == audio.id) return (what: t('match.points'), chapter: int.parse(e.key.substring(at + 1)), part: e.value);
    }
    return null;
  }

  String? busy(Item audio, int n) => switch (now(audio)) { final b? when b.chapter == n => '${b.what} · ${(b.part * 100).floor()}%', _ => null };

  /// Whether it works on a book, or one waits for it.
  bool get wanted => _now != null || lib.settings.raw(_wish) != null;

  /// Whether [audio] waits for the recogniser to come.
  bool wishes(Item audio) => (lib.settings.raw(_wish) as String?)?.startsWith('${audio.id}/') ?? false;

  bool off(Item audio) => _off.contains(audio.id);

  /// Stops the work for [audio] until [on].
  void rest(Item audio) {
    _off.add(audio.id);
    _pointing.removeWhere((k, _) => k.startsWith('${audio.id}/'));
    stop(audio);
    notifyListeners();
  }

  /// Takes back a Stop or a failure.
  void on(Item audio) {
    _off.remove(audio.id);
    _failed.removeWhere((k) => k.startsWith('${audio.id}/'));
  }

  static const _wish = 'hearWish', _doing = 'hearNow';

  /// The app is about to end, or Android ran out of patience: what is under way goes on later.
  bool _later = false;

  /// Goes on with the chapter that the last run of the app was at.
  void _resume() {
    final said = lib.settings.raw(_doing) as String?;
    if (said == null || _now != null || !packs.ready(Pack.ears)) return;
    lib.settings.note(_doing, null);
    final [id, chapter, asked] = said.split('/');
    final audio = lib[id], n = int.parse(chapter);
    if (audio == null || n >= lib.store.chapters(id).length) return;
    final text = lib[audio.pair];
    unawaited(ask(audio, text == null ? null : Pairing(lib, text, audio), n, ahead: asked == '1'));
  }

  /// The reader is back.
  void nudge() {
    if (!_later) return;
    _later = false;
    _resume();
  }

  /// Works on chapter [n] as soon as the recogniser is here, even after a restart.
  void wish(Item audio, int n) {
    on(audio);
    lib.settings.note(_wish, '${audio.id}/$n');
    _grant();
  }

  void _grant() {
    final said = lib.settings.raw(_wish) as String?;
    if (said == null || !packs.ready(Pack.ears)) return;
    lib.settings.note(_wish, null);
    final at = said.lastIndexOf('/'), audio = lib[said.substring(0, at)], n = int.parse(said.substring(at + 1));
    if (audio == null || n >= lib.store.chapters(audio.id).length) return;
    final text = lib[audio.pair];
    unawaited(ask(audio, text == null ? null : Pairing(lib, text, audio), n));
  }

  bool failed(Item audio, int n) => _failed.contains('${audio.id}/$n');

  /// Works on one chapter, then on the one after it. True when words were saved.
  Future<bool> ask(Item audio, Pairing? pair, int n, {bool ahead = true}) async {
    if (!packs.ready(Pack.ears) || off(audio) || hasChapter(audio, n) || failed(audio, n)) {
      if (ahead && packs.ready(Pack.ears) && hasChapter(audio, n) && n + 1 < lib.store.chapters(audio.id).length) unawaited(ask(audio, pair, n + 1, ahead: false));
      return false;
    }
    final key = '${audio.id}/$n';
    if (_now?.key == key) return _now!.done.future;
    final old = _queue.where((j) => j.key == key).firstOrNull;
    if (old != null) return old.done.future;
    final job = _Job(audio, pair, n, ahead);
    if (ahead) {
      for (final j in _queue) {
        j.done.complete(false);
      }
      _queue
        ..clear()
        ..add(job);
      _halt();
    } else {
      _queue.add(job);
    }
    if (!_working) unawaited(_work());
    final ok = await job.done.future;
    if (ok && ahead && n + 1 < lib.store.chapters(audio.id).length) unawaited(ask(audio, pair, n + 1, ahead: false));
    return ok;
  }

  Future<void> stop(Item audio) async {
    _queue.removeWhere((j) {
      if (j.audio.id != audio.id) return false;
      j.done.complete(false);
      return true;
    });
    if (_now?.audio.id == audio.id) _halt();
  }

  Ears? _on;
  void _halt() {
    _now?.stop = true;
    _on?.hush();
  }

  /// Ends everything, until somebody asks for a chapter again.
  void stopAll() {
    for (final j in _queue) {
      j.done.complete(false);
    }
    _queue.clear();
    _halt();
    notifyListeners();
  }

  bool _working = false;

  Future<void> _work() async {
    _working = true;
    final first = _now = _queue.removeAt(0);
    await Work.run(() => first.verb, (progress) async {
      void tell() {
        final job = _now, b = job == null ? null : now(job.audio);
        if (b != null) progress(b.part, t('match.chapter', {'book': job!.audio.title, 'n': b.chapter + 1}));
      }

      addListener(tell);
      try {
        for (var job = first; ; job = _queue.removeAt(0)) {
          _now = job;
          lib.settings.note(_doing, '${job.key}/${job.asked ? 1 : 0}');
          notifyListeners();
          var ok = false;
          try {
            ok = await ears.use((e) => _do(job, _on = e));
            if (!ok && !job.stop) _failed.add(job.key);
          } on Object catch (e) {
            debugPrint('matching ${job.key}: $e');
            if (!job.stop) _failed.add(job.key);
          }
          _now = _on = null;
          if (ok || !_later) lib.settings.note(_doing, null);
          job.done.complete(ok);
          notifyListeners();
          if (job.asked && !job.stop) onEnd?.call(job.audio, job.chapter, ok);
          // Whoever waited for this chapter now asks for the next one.
          await Future<void>.delayed(Duration.zero);
          if (_queue.isEmpty || progress.stopped) break;
        }
      } finally {
        _working = false;
        removeListener(tell);
      }
    }, about: first.audio, again: true, onStop: (late) {
      _later = late;
      if (!late) _off.addAll([for (final j in [?_now, ..._queue]) j.audio.id]);
      stopAll();
    });
    if (_queue.isNotEmpty && !_working) unawaited(_work());
  }

  Future<bool> _do(_Job job, Ears ears) async {
    const piece = 5 * 60000;
    final ch = lib.store.chapters(job.audio.id)[job.chapter];
    await Directory(dir).create(recursive: true);
    final wav = p.join(dir, 'listen.wav'), kept = File(p.join(dir, 'heard.json')), key = '${job.key} ${ch.a} ${ch.b}';
    final (had, heard) = await _heardBefore(kept, key);
    try {
      for (final t in lib.store.tracks(job.audio.id)) {
        final from = max(ch.a, t.startMs), to = min(ch.b, t.startMs + t.durationMs);
        for (var at = from; at < to; at += piece) {
          final long = min(piece, to - at);
          if (long < 300 || at + long <= had) continue;
          if (job.stop) return false;
          await decode(lib.path(job.audio, t.file), wav, startMs: at - t.startMs, lengthMs: long);
          if (job.stop) return false;
          final words = await ears.hear(wav, (d) {
            job.part = ((at - ch.a) + long * d) / max(1, ch.b - ch.a);
            notifyListeners();
          });
          heard.addAll([for (final (w, a, b) in words) (w, a + at, b + at)]);
          if (!job.stop) await kept.writeAsString(jsonEncode({'of': key, 'to': at + long, 'words': [for (final (w, a, b) in heard) ...[w, a, b]]}));
        }
      }
    } finally {
      final f = File(wav);
      if (f.existsSync()) await f.delete();
    }
    if (job.stop) return false;
    if (kept.existsSync()) await kept.delete();
    if (heard.isEmpty) return false;
    final pair = job.pair;
    if (pair == null) {
      lib.store.setWords(job.audio.id, job.chapter, 'heard', [
        for (final (w, a, b) in heard) ...[_say(w), a, b],
      ]);
      await polish(job.audio, job.chapter);
      return true;
    }
    return _match(pair, job.chapter, heard);
  }

  /// The words of a chapter up to where it was left, so that nothing is listened to twice.
  static Future<(int, List<Heard>)> _heardBefore(File kept, String key) async {
    try {
      final was = kept.existsSync() ? jsonDecode(await kept.readAsString()) as Map : const {};
      if (was['of'] != key) return (0, <Heard>[]);
      final w = was['words'] as List;
      return (was['to'] as int, [for (var i = 0; i < w.length; i += 3) (w[i] as String, w[i + 1] as int, w[i + 2] as int)]);
    } on Object catch (e) {
      debugPrint('matching: $e');
      return (0, <Heard>[]);
    }
  }

  /// Whether the words of a chapter are still plain, without any punctuation.
  bool plain(Item audio, int n) => lib.store.wordSource(audio.id, n) == 'heard';

  final _polishing = <String, Future<bool>>{};
  final _pointing = <String, double>{};

  Future<bool> polish(Item audio, int n) => _polishing['${audio.id}/$n'] ??= _polish(audio.id, n).whenComplete(() {
        _polishing.remove('${audio.id}/$n');
      });

  Future<bool> _polish(String id, int n) async {
    final row = lib.store.words(id, n), key = '$id/$n';
    if (row == null || row.$1 != 'heard' || !packs.ready(Pack.points)) return false;
    try {
      _pointing[key] = 0;
      notifyListeners();
      if (await packs.sound(Pack.points) == false) {
        packs.spoil(Pack.points);
        return false;
      }
      final said = await point(packs.dir(Pack.points), row.$2, (v) {
        if (!_pointing.containsKey(key)) return;
        _pointing[key] = v;
        notifyListeners();
      });
      // The book may be gone by now.
      if (lib.store.wordSource(id, n) != 'heard') return false;
      lib.store.setWords(id, n, 'told', said);
      return true;
    } on Object catch (e) {
      debugPrint('punctuate: $e');
      return false;
    } finally {
      _pointing.remove(key);
      notifyListeners();
    }
  }

  bool _pointed = false, _coming = false;
  void _packs() {
    final coming = packs.progress(Pack.ears) != null;
    // Stopped by the reader, so what waited for it isn't wanted either.
    if (_coming && !coming && !packs.ready(Pack.ears) && packs.error(Pack.ears) == null) lib.settings.note(_wish, null);
    _coming = coming;
    _grant();
    final has = packs.ready(Pack.points);
    if (has && !_pointed) unawaited(polishAll());
    _pointed = has;
  }

  /// Goes on with what the last run of the app left.
  Future<void> goOn() {
    _resume();
    _grant();
    return polishAll();
  }

  /// Transcripts from before the punctuation pack came get theirs now.
  Future<void> polishAll() async {
    final plain = [for (final (id, n) in lib.store.wordsFrom('heard')) if (lib[id] case final i?) (i, n)];
    if (plain.isEmpty || !packs.ready(Pack.points)) return;
    await Work.run(() => t('match.punctuation'), (progress) async {
      for (final (i, (audio, n)) in plain.indexed) {
        if (progress.stopped) return;
        if (off(audio)) continue;
        void tell() => progress((i + (_pointing['${audio.id}/$n'] ?? 0)) / plain.length, t('match.chapter', {'book': audio.title, 'n': n + 1}));
        tell();
        addListener(tell);
        try {
          await polish(audio, n);
        } finally {
          removeListener(tell);
        }
      }
    }, about: plain.first.$1);
  }

  /// Gives the memory of the recogniser back when it has nothing to do.
  Future<void> relax() => ears.relax();

  Future<void> shutDown() async {
    packs.removeListener(_packs);
    _later = true;
    stopAll();
    await ears.free().timeout(const Duration(seconds: 2), onTimeout: () {});
  }

  static String _say(String w) {
    final s = w.toLowerCase();
    return s == 'i' || s.startsWith("i'") ? 'I${s.substring(1)}' : s;
  }

  Future<bool> _match(Pairing pair, int n, List<Heard> heard) async {
    final a = pair.audioChapters[n], j = pair.chapterOf[n];
    var from = pair.textAt(a.a), to = pair.textAt(max(a.a, a.b - 1));
    if (j != null) {
      from = pair.startOf(j);
      to = pair.endOf(j);
    } else {
      final slack = max(20000, pair.total ~/ 12);
      from = max(0, from - slack);
      to = min(pair.total, to + slack);
    }
    final doc = await Document.open(lib, pair.text);
    final words = <String>[], spots = <int>[];
    try {
      for (var s = 0; s < doc.sections; s++) {
        if (pair.globalOf(s, 0) >= to) break;
        if (pair.globalOf(s, 0) + pair.lens[s] <= from) continue;
        for (final b in (await doc.doc(s)).blocks) {
          final g = pair.globalOf(s, b.start);
          if (g + b.text.length <= from || g >= to) continue;
          for (final (x, y) in wordsOf(b.text)) {
            if (g + x < from || g + x >= to) continue;
            words.add(plainWord(b.text.substring(x, y)));
            spots.add(g + x);
          }
        }
      }
    } finally {
      await doc.close();
    }
    final said = [for (final h in heard) plainWord(h.$1)];
    final pairs = await Isolate.run(() => align(said, words));
    // Too few hits mean another edition, another language or another book.
    if (pairs.length < 8 || pairs.length < heard.length * .4) return false;
    lib.store.setWords(pair.audio.id, n, 'match', [
      for (final (x, y) in pairs) ...[heard[x].$2, spots[y]],
    ]);
    return true;
  }

  Future<void> forget(Item audio) async {
    await stop(audio);
    _failed.removeWhere((k) => k.startsWith('${audio.id}/'));
    lib.store.dropWords(audio.id);
    notifyListeners();
  }
}

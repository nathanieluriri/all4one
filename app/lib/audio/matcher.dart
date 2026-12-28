import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../data/library.dart';
import '../data/models.dart';
import '../data/pairing.dart';
import '../reader/document.dart';
import 'align.dart';
import 'ears.dart';
import 'packs.dart';
import 'punctuate.dart';
import 'sentences.dart';

class _Job {
  _Job(this.audio, this.pair, this.chapter);
  final Item audio;
  final Pairing? pair;
  final int chapter;
  final done = Completer<bool>();
  double part = 0;
  bool stop = false;
  String get key => '${audio.id}/$chapter';
}

/// Listens to audiobook chapters on the device, either to time the words of the
/// linked ebook or to write the words down when there is no ebook.
class Matcher extends ChangeNotifier {
  Matcher(this.lib, this.packs, this.dir);
  final Library lib;
  final PackStore packs;
  final String dir;
  final _queue = <_Job>[];
  final _failed = <String>{};
  _Job? _now;

  bool wants(Item audio) => audio.extra['hear'] == true;
  bool has(Item audio) => lib.store.wordChapters(audio.id) > 0;
  bool hasChapter(Item audio, int n) => lib.store.words(audio.id, n) != null;
  int doneIn(Item audio) => lib.store.wordChapters(audio.id);

  String? busy(Item audio, int n) {
    final job = _now;
    if (job == null || job.key != '${audio.id}/$n') return null;
    final verb = job.pair == null ? 'Turning speech into text' : 'Matching the words to the voice';
    return '$verb · ${(job.part * 100).round()}%';
  }

  String lineFor(Item audio, int n) {
    if (busy(audio, n) case final b?) return b.toLowerCase();
    return 'text ready';
  }

  bool failed(Item audio, int n) => _failed.contains('${audio.id}/$n');

  /// Works on one chapter, then on the one after it. True when words were saved.
  Future<bool> ask(Item audio, Pairing? pair, int n, {bool ahead = true}) async {
    if (!packs.ready(Pack.ears) || hasChapter(audio, n) || failed(audio, n)) {
      if (ahead && packs.ready(Pack.ears) && hasChapter(audio, n) && n + 1 < lib.store.chapters(audio.id).length) unawaited(ask(audio, pair, n + 1, ahead: false));
      return false;
    }
    final key = '${audio.id}/$n';
    if (_now?.key == key) return _now!.done.future;
    final old = _queue.where((j) => j.key == key).firstOrNull;
    if (old != null) return old.done.future;
    final job = _Job(audio, pair, n);
    if (ahead) {
      for (final j in _queue) {
        j.done.complete(false);
      }
      _queue
        ..clear()
        ..add(job);
      _now?.stop = true;
    } else {
      _queue.add(job);
    }
    if (_now == null) unawaited(_work());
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
    if (_now?.audio.id == audio.id) _now!.stop = true;
  }

  Future<void> _work() async {
    Ears? ears;
    try {
      while (_queue.isNotEmpty) {
        final job = _now = _queue.removeAt(0);
        notifyListeners();
        var ok = false;
        try {
          ears ??= await Ears.start(packs.dir(Pack.ears));
          ok = await _do(job, ears);
          if (!ok && !job.stop) _failed.add(job.key);
        } on Object catch (e) {
          debugPrint('matching ${job.key}: $e');
          if (!job.stop) _failed.add(job.key);
        }
        _now = null;
        job.done.complete(ok);
        notifyListeners();
      }
    } finally {
      ears?.stop();
    }
  }

  Future<bool> _do(_Job job, Ears ears) async {
    const piece = 5 * 60000;
    final ch = lib.store.chapters(job.audio.id)[job.chapter];
    final heard = <Heard>[];
    await Directory(dir).create(recursive: true);
    final wav = p.join(dir, 'listen.wav');
    try {
      for (final t in lib.store.tracks(job.audio.id)) {
        final from = max(ch.a, t.startMs), to = min(ch.b, t.startMs + t.durationMs);
        for (var at = from; at < to; at += piece) {
          final long = min(piece, to - at);
          if (long < 300) continue;
          if (job.stop) return false;
          await decodeSound(lib.path(job.audio, t.file), wav, startMs: at - t.startMs, lengthMs: long);
          final words = await ears.hear(wav, (d) {
            job.part = ((at - ch.a) + long * d) / max(1, ch.b - ch.a);
            notifyListeners();
          });
          heard.addAll([for (final (w, a, b) in words) (w, a + at, b + at)]);
        }
      }
    } finally {
      final f = File(wav);
      if (f.existsSync()) await f.delete();
    }
    if (job.stop || heard.isEmpty) return false;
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

  /// Whether the words of a chapter are still plain, without any punctuation.
  bool plain(Item audio, int n) => lib.store.words(audio.id, n)?.$1 == 'heard';

  Future<bool> polish(Item audio, int n) async {
    final row = lib.store.words(audio.id, n);
    if (row == null || row.$1 != 'heard' || !packs.ready(Pack.points)) return false;
    try {
      lib.store.setWords(audio.id, n, 'told', await punctuate(packs.dir(Pack.points), row.$2));
      return true;
    } on Object catch (e) {
      debugPrint('punctuate: $e');
      return false;
    }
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

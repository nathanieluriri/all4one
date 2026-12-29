import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart' as mk;
import 'package:path/path.dart' as p;

import '../data/library.dart';
import '../data/models.dart';
import '../data/settings.dart';
import '../platform/files.dart';
import '../reader/document.dart';
import '../reader/pdf_script.dart';
import '../reader/piece.dart' show Run;
import 'kept.dart';
import 'packs.dart';
import 'player.dart' show Sleep;
import 'sentences.dart';
import 'sound.dart';
import 'voices.dart';

/// Reads an ebook or a PDF out loud, sentence by sentence, with speech made on this
/// device. Finished sentences are kept, so going back is instant.
class Narrator extends Sound {
  Narrator(this.lib, this.settings, this.packs, this.cache, {Future<NaturalSpeaker> Function(String dir) speak = NaturalSpeaker.start})
      : speaker = Kept(() => speak(packs.dir(Pack.voices)), (s) => s.stop(), const Duration(minutes: 3));
  final Library lib;
  final Settings settings;
  final PackStore packs;
  final String cache;

  /// One for the whole app, so the next book starts at once.
  final Kept<NaturalSpeaker> speaker;

  @override
  Item? item;
  Document? doc;
  int section = 0, _at = 0;
  List<Sentence> _list = const [];
  List<Spoken> words = const [];

  /// Getting the next sentence ready.
  bool waiting = false;
  String? problem;

  /// Something to tell once, while the reading goes on.
  String? notice;
  @override
  bool playing = false;
  @override
  double speed = 1;
  Sleep? sleep;
  DateTime? _sleepAt;
  Voice? voice;

  mk.Player? _mk;
  final _clips = <(int, int), Future<Clip>>{};
  final _clock = Stopwatch();
  int _base = 0, _length = 0, _round = 0;
  Sitting? _sitting;
  int _slow = 0;

  Sentence? get sentence => _at < _list.length ? _list[_at] : null;
  int get chapter => doc == null ? 0 : doc!.chapterAt(section, sentence?.from ?? 0);

  @override
  String get heading => item?.title ?? '';
  String get chapterTitle => doc == null || doc!.chapters.isEmpty ? '' : chapterName(doc!.chapters[chapter].title, chapter);
  @override
  String get line => chapterTitle.isEmpty ? 'Narrating' : chapterTitle;
  @override
  double get part => doc == null ? 0 : doc!.partOf(chapter, section, sentence?.from ?? 0);
  @override
  int get chapterLengthMs {
    final d = doc;
    if (d == null || d.chapters.isEmpty) return 1;
    final (s, o) = d.endOf(chapter);
    return max(1, (d.global(s, o) - d.global(d.chapters[chapter].a, d.chapters[chapter].b)) * 68);
  }

  @override
  int get chapterMs => (part * chapterLengthMs).round();

  /// Milliseconds into the sentence, smooth between the engine's reports.
  int get sentenceMs => min(_length, _base + (_clock.isRunning ? (_clock.elapsedMicroseconds * speed / 1000).round() : 0));
  int get sentenceLength => _length;

  Spoken? get word => wordIn(0);

  /// The word that will be said in [ahead] milliseconds.
  Spoken? wordIn(int ahead) {
    final now = sentenceMs + ahead;
    Spoken? hit;
    for (final w in words) {
      if (w.start > now) break;
      hit = w;
    }
    return hit;
  }

  Run? get sentenceRun => sentence == null ? null : Run(section, sentence!.start, sentence!.end);
  Run? get wordRun {
    final w = word, s = sentence;
    return w == null || s == null ? null : Run(section, s.from + w.from, s.from + w.to);
  }

  String? get sleepLabel => sleep == null
      ? null
      : sleep!.chapter
          ? 'End of ch.'
          : '${max(1, (_sleepAt!.difference(DateTime.now()).inSeconds / 60).ceil())} min';

  void setSleep(Sleep? s) {
    sleep = s;
    _sleepAt = s == null || s.chapter ? null : DateTime.now().add(Duration(minutes: s.minutes));
    notifyListeners();
  }

  /// The voice from the settings, if it can speak right now.
  Future<Voice?> pickVoice() async {
    final want = settings.voice;
    final natural = packs.ready(Pack.voices);
    if (natural && !want.startsWith('sys:') && !(settings.systemVoiceOnSlow && settings.raw('naturalAnyway') != true && await Files.lowMemory && (await SystemVoices.all()).isNotEmpty)) {
      return naturalVoices.firstWhere((v) => v.id == want, orElse: () => naturalVoices.first);
    }
    final all = await SystemVoices.all();
    if (all.isEmpty) return natural ? naturalVoices.first : null;
    return all.where((v) => v.id == want).firstOrNull ?? all.first;
  }

  /// Starts at the sentence that holds [offset].
  Future<void> start(Item book, {int? s, int? o}) async {
    final v = await pickVoice();
    if (v == null) return;
    voice = v;
    if (item?.id != book.id || doc == null) {
      await close();
      item = book;
      doc = book.kind == Kind.pdf ? await PdfScript.open(lib, book) : await Document.open(lib, book);
      speed = (book.extra['speed'] as num?)?.toDouble() ?? settings.speed;
      _sitting = Sitting(lib, book, Act.listen, () => book.progress);
      setSleep(Sleep.parse(settings.sleep));
    }
    final (s0, o0) = doc!.spotOf(book.place);
    await jump(s ?? s0, o ?? o0);
  }

  /// While paused, it can move there without a [start].
  Future<void> jump(int s, int o, {bool start = true}) async {
    final d = doc;
    if (d == null) return;
    final round = ++_round;
    _stopClock(0);
    words = const [];
    if (s != section || _list.isEmpty) {
      section = s;
      _list = sentencesOf(await d.doc(s));
      if (round != _round) return;
    }
    _at = 0;
    for (final (i, x) in _list.indexed) {
      if (x.from <= o || i == 0) _at = i;
    }
    // Never in the middle of a sentence that is spoken in parts.
    while (_at > 0 && _list[_at - 1].start == _list[_at].start) {
      _at--;
    }
    if (_list.isEmpty) return _section(1, round, start);
    await _say(round, start);
  }

  Future<void> _section(int dir, int round, [bool start = true]) async {
    final d = doc!;
    var s = section + dir;
    while (s >= 0 && s < d.sections) {
      final l = sentencesOf(await d.doc(s));
      if (round != _round) return;
      if (l.isNotEmpty) {
        section = s;
        _list = l;
        _at = dir > 0 ? 0 : l.length - 1;
        return _say(round, start);
      }
      s += dir;
    }
    await _finish();
  }

  Future<void> _finish() async {
    playing = false;
    _stopClock(_length);
    _sitting?.rest();
    final i = item!;
    lib.moveTo(i, place: i.place!, progress: 1, unit: max(0, i.units - 1));
    notifyListeners();
  }

  Future<mk.Player> _engine() async {
    if (_mk case final m?) return m;
    final m = _mk = mk.Player(configuration: const mk.PlayerConfiguration(title: 'all4one'));
    final n = m.platform! as mk.NativePlayer;
    await n.setProperty('audio-client-name', 'all4one');
    await n.setProperty('audio-fallback-to-null', 'yes');
    // Keeps the device open between sentences.
    await n.setProperty('gapless-audio', 'yes');
    await n.setProperty('audio-stream-silence', 'yes');
    m.stream.position.listen((d) {
      if (!playing || waiting) return;
      _base = d.inMilliseconds;
      _clock
        ..reset()
        ..start();
    });
    m.stream.completed.listen((v) {
      if (v && playing && !waiting) _next();
    });
    return m;
  }

  void _stopClock(int at) {
    _clock
      ..stop()
      ..reset();
    _base = at;
  }

  String _file(Sentence x) => p.join(cache, item!.id, '${sha1.convert('${voice!.id}|${x.text}'.codeUnits).toString().substring(0, 20)}.wav');

  int _made = 0;

  /// Keeps the newest hour or so of speech, since a whole book takes gigabytes.
  Future<void> _tidy() async {
    if (_made++ % 40 != 0) return;
    try {
      final all = [
        await for (final f in Directory(cache).list(recursive: true))
          if (f is File) (f, await f.stat()),
      ]..sort((a, b) => b.$2.modified.compareTo(a.$2.modified));
      var kept = 0;
      for (final (f, s) in all) {
        kept += s.size;
        if (kept > 200 << 20) await f.delete();
      }
    } on FileSystemException {
      return;
    }
  }

  /// Clearing the storage may take a sentence that was ready. It is made again.
  Future<Clip> _clip(int s, int n, Sentence x, {bool again = true}) async {
    final job = _make(s, n, x);
    try {
      final clip = await job;
      if (!again || File(clip.path).existsSync()) return clip;
    } on FileSystemException {
      if (!again) rethrow;
    }
    if (_clips[(s, n)] == job) unawaited(_clips.remove((s, n)));
    return _clip(s, n, x, again: false);
  }

  Future<Clip> _make(int s, int n, Sentence x) => _clips[(s, n)] ??= () async {
        final file = File(_file(x)), v = voice!;
        if (!file.existsSync()) {
          await file.parent.create(recursive: true);
          unawaited(_tidy());
          final text = x.text.replaceAll(RegExp(r'[_*]+'), ' ').replaceAll('\n', ' ');
          final watch = Stopwatch()..start();
          if (v.natural) {
            await speaker.use((s) => s.make(text, v.sid, file.path));
          } else {
            await SystemVoices.make(text, v.id, file.path);
          }
          final clip = await readClip(file.path);
          if (v.natural && clip.ms > 1500) _slow = watch.elapsedMilliseconds > clip.ms * 1.1 ? _slow + 1 : 0;
          return clip;
        }
        return readClip(file.path);
      }();

  Future<void> _say(int round, [bool start = true]) async {
    final x = _list[_at];
    waiting = true;
    playing = start;
    problem = null;
    words = const [];
    _stopClock(0);
    notifyListeners();
    final Clip clip;
    try {
      clip = await _clip(section, _at, x);
    } on Object catch (e) {
      if (round != _round) return;
      debugPrint('narrate: $e');
      _clips.clear();
      playing = waiting = false;
      problem = 'This voice couldn\'t speak. Try another one in Listening settings.';
      _sitting?.rest();
      notifyListeners();
      return;
    }
    if (round != _round) return;
    _length = clip.ms;
    words = timeWords(x.text, clip.ms, clip.quiet, clip.weights);
    final m = await _engine();
    waiting = false;
    if (playing) _sitting?.go();
    _sitting?.tick();
    await m.open(mk.Media(Uri.file(clip.path).toString()), play: playing);
    await m.setRate(speed);
    if (playing) _clock.start();
    final d = doc!;
    lib.moveTo(item!, place: d.placeAt(section, x.from), progress: min(.99, d.readAt(section, x.from)), unit: d.unitAt(section, x.from), quiet: true);
    notifyListeners();
    unawaited(_ahead(round));
    if (_slow >= 3 && settings.systemVoiceOnSlow) {
      _slow = 0;
      final all = await SystemVoices.all();
      if (all.isNotEmpty && voice!.natural) {
        voice = all.first;
        _clips.clear();
        notice = 'This device makes natural speech too slowly, so ${all.first.name} took over. You can turn that off in Listening settings.';
        notifyListeners();
      }
    }
  }

  /// Makes the next few sentences while this one plays.
  Future<void> _ahead(int round) async {
    for (var i = _at + 1; i < min(_list.length, _at + 4); i++) {
      if (round != _round) return;
      try {
        await _clip(section, i, _list[i]);
      } on Object {
        unawaited(_clips.remove((section, i)));
        return;
      }
    }
    if (_clips.length > 60) _clips.remove(_clips.keys.first);
  }

  Future<void> _next() async {
    final round = ++_round, before = chapter;
    if (_sleepAt != null && !DateTime.now().isBefore(_sleepAt!)) {
      setSleep(null);
      return pause();
    }
    if (_at + 1 < _list.length) {
      final gap = _list[_at].heading || _list[_at + 1].heading;
      if ((sleep?.chapter ?? false) && doc!.chapterAt(section, _list[_at + 1].from) != before) {
        setSleep(null);
        return pause();
      }
      if (gap) await Future<void>.delayed(const Duration(milliseconds: 350));
      if (round != _round) return;
      _at++;
      return _say(round);
    }
    if (sleep?.chapter ?? false) {
      setSleep(null);
      return pause();
    }
    await _section(1, round);
  }

  @override
  Future<void> play() async {
    if (item == null || playing) return;
    if (_mk == null || _length == 0 || (_mk!.state.completed && !waiting)) return _say(++_round);
    playing = true;
    if (waiting) return notifyListeners();
    _sitting?.go();
    _clock.start();
    notifyListeners();
    await _mk!.play();
  }

  @override
  Future<void> pause() async {
    playing = false;
    _base = sentenceMs;
    _clock
      ..stop()
      ..reset();
    _sitting?.rest();
    notifyListeners();
    await _mk?.pause();
  }

  Future<void> _step(int by) async {
    final round = ++_round;
    int head(int i) => _list.indexWhere((x) => x.start == _list[i].start);
    var to = head(_at);
    if (by < 0) to = to == 0 ? -1 : head(to - 1);
    if (by > 0) to = _list.lastIndexWhere((x) => x.start == _list[_at].start) + 1;
    if (to < 0) return _section(-1, round, playing);
    if (to >= _list.length) return _section(1, round, playing);
    _at = to;
    await _say(round, playing);
  }

  @override
  Future<void> back() => _step(sentenceMs > 2500 || (sentence != null && sentence!.from > sentence!.start) ? 0 : -1);
  @override
  Future<void> forward() => _step(1);

  @override
  Future<void> nextChapter() async {
    final d = doc;
    if (d == null || chapter + 1 >= d.chapters.length) return;
    final c = d.chapters[chapter + 1];
    await jump(c.a, c.b, start: playing);
  }

  @override
  Future<void> previousChapter() async {
    final d = doc;
    if (d == null || d.chapters.isEmpty) return;
    final here = d.chapters[chapter];
    final start = here.a == section && _at < _list.length && _list.take(_at).where((x) => x.from >= here.b).length < 2;
    final c = d.chapters[max(0, start ? chapter - 1 : chapter)];
    await jump(c.a, c.b, start: playing);
  }

  @override
  Future<void> seekInChapter(int ms) async {
    final d = doc;
    if (d == null || d.chapters.isEmpty) return;
    final c = d.chapters[chapter];
    final (es, eo) = d.endOf(chapter);
    final a = d.global(c.a, c.b), b = d.global(es, eo);
    final (s, o) = d.at((a + (b - a) * ms / chapterLengthMs) / d.total);
    await jump(s, o);
  }

  Future<void> setSpeed(double v) async {
    speed = double.parse(v.clamp(.5, 3).toStringAsFixed(2));
    item?.extra['speed'] = speed;
    if (item != null) lib.store.putItem(item!);
    _base = sentenceMs;
    if (_clock.isRunning) _clock.reset();
    await _mk?.setRate(speed);
    notifyListeners();
  }

  Future<void> setVoice(Voice v) async {
    if (v.natural) settings.set('naturalAnyway', true);
    settings.set('voice', v.id);
    final use = await pickVoice();
    if (use == null || item == null) return;
    voice = v.natural == use.natural ? v : use;
    _clips.clear();
    if (playing) {
      await _say(++_round);
    } else {
      _length = 0;
      notifyListeners();
    }
  }

  @override
  Future<void> close() async {
    _round++;
    playing = waiting = false;
    _sitting?.rest();
    _sitting = null;
    await _mk?.stop();
    _clips.clear();
    final d = doc;
    doc = null;
    item = null;
    _list = const [];
    words = const [];
    await d?.close();
    notifyListeners();
  }

  /// Deletes the speech that was made, apart from the sentence that is playing,
  /// and makes what comes next again.
  Future<void> clearCache() async {
    String? now() => item == null || sentence == null || voice == null ? null : _file(sentence!);
    _clips.removeWhere((k, _) => k != (section, _at));
    final d = Directory(cache);
    if (d.existsSync()) {
      await for (final f in d.list(recursive: true)) {
        final keep = now();
        if (f is! File || keep != null && f.path.startsWith(keep)) continue;
        try {
          await f.delete();
        } on FileSystemException catch (e) {
          debugPrint('narration cache: $e');
        }
      }
    }
    if (now() != null && !waiting) unawaited(_ahead(_round));
  }

  /// Gives the memory of the voice back while nobody listens.
  Future<void> relax() async {
    if (!playing) await speaker.relax();
  }

  Future<void> shutDown() async {
    await close();
    await speaker.free().timeout(const Duration(seconds: 2), onTimeout: () {});
    await _mk?.dispose();
    _mk = null;
  }
}

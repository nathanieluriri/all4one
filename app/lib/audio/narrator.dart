import 'dart:async';
import 'dart:math';

import '../data/library.dart';
import '../data/models.dart';
import '../data/settings.dart';
import '../reader/document.dart';
import '../reader/piece.dart' show Run;
import 'deck.dart';
import 'kept.dart';
import 'packs.dart';
import 'player.dart' show Sleep;
import 'sentences.dart';
import 'sound.dart';
import 'speech.dart';
import 'voice_choice.dart';
import 'voices.dart';

/// Reads an ebook or a PDF out loud, sentence by sentence. [speech] makes the
/// speech; this plays it, and never goes on into a sentence that isn't ready.
class Narrator extends Sound {
  Narrator(this.lib, this.settings, this.packs, this.cache, {Future<NaturalSpeaker> Function(String dir)? speak, Deck Function()? deck, Speech? speech, VoiceChoice? choice, this.breath = const Duration(milliseconds: 350)})
      : _newDeck = deck ?? MpvDeck.new,
        speech = speech ?? Speech(lib, settings, packs, cache, speak: speak),
        choice = choice ?? VoiceChoice(settings, packs) {
    this.speech
      ..played = (() => sentenceMs)
      ..addListener(_made);
  }
  final Library lib;
  final Settings settings;
  final PackStore packs;
  final String cache;
  final Speech speech;
  final VoiceChoice choice;
  final Deck Function() _newDeck;

  /// The pause around a heading.
  final Duration breath;
  Kept<NaturalSpeaker> get speaker => speech.speaker;

  @override
  Item? item;
  Document? get doc => item == null ? null : speech.doc;
  int section = 0, _at = 0;
  List<Sentence> _list = const [];
  List<Spoken> words = const [];

  /// Getting enough speech ready.
  bool waiting = false;

  /// What the reader waits for. It stays while the place or the voice changes meanwhile, so that no stray tap on the
  /// page ends the wait or makes it shorter.
  Why? _held;
  bool get holds => _held != null;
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

  Deck? _deck;
  final _clock = Stopwatch();
  int _base = 0, _length = 0, _round = 0;
  Sitting? _sitting;

  Sentence? get sentence => _at < _list.length ? _list[_at] : null;
  int get chapter => doc == null ? 0 : doc!.chapterAt(section, sentence?.from ?? 0);

  @override
  String get heading => item?.title ?? '';
  String get chapterTitle => doc == null || doc!.chapters.isEmpty ? '' : chapterName(doc!.chapters[chapter].title, chapter);
  @override
  String get line => waiting ? 'Getting ready' : chapterTitle.isEmpty ? 'Narrating' : chapterTitle;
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
    _queue();
    notifyListeners();
  }

  /// The voice for English books, if there is one that can speak right now.
  Future<Voice?> pickVoice() => choice.english();

  Future<Choice> _choose(Item book) async => choice.forLanguage(await languageOf(book, speech.doc!));

  /// Starts at the sentence that holds [offset].
  Future<void> start(Item book, {int? s, int? o}) async {
    final mine = _opening = Object();
    try {
      await _start(book, s, o);
    } finally {
      if (_opening == mine) _opening = null;
    }
  }

  /// There while a book is on its way to be read. No page may get in between then.
  Object? _opening;

  Future<void> _start(Item book, int? s, int? o) async {
    final left = item?.id == book.id ? null : _leave(), round = ++_round;
    await left;
    if (round != _round) return;
    await speech.open(book);
    if (round != _round) return;
    final c = await _choose(book);
    if (round != _round) return;
    if (c.voice == null) return speech.close();
    voice = c.voice;
    speech.use(c.voice!, lang: c.lang);
    if (item?.id != book.id) {
      item = book;
      speech.speed = speed = (book.extra['speed'] as num?)?.toDouble() ?? settings.speed;
      _sitting = Sitting(lib, book, Act.listen, () => book.progress);
      setSleep(Sleep.parse(settings.sleep));
      if (c.note != null && book.extra['told'] != c.lang) {
        book.extra['told'] = c.lang;
        notice = c.note;
      }
    }
    final (s0, o0) = doc!.spotOf(book.place);
    await jump(s ?? s0, o ?? o0, why: Why.start);
  }

  /// Gets a book ready that was read out before, as soon as it is opened.
  Future<void> headStart(Item book) async {
    if (item != null || _opening != null || speech.telling || !lib.sessions.any((s) => s.item == book.id && s.act == Act.listen)) return;
    await speech.open(book);
    if (item != null || _opening != null || speech.item?.id != book.id) return;
    final c = await _choose(book), v = c.voice, d = speech.doc;
    if (item != null || _opening != null || speech.item?.id != book.id || d == null) return;
    if (v == null || !v.made) return speech.close();
    final (s, o) = d.spotOf(book.place);
    final l = await speech.list(s);
    if (item != null || _opening != null || speech.item?.id != book.id) return;
    speech
      ..speed = (book.extra['speed'] as num?)?.toDouble() ?? settings.speed
      ..use(v, lang: c.lang)
      ..aim(s, _indexAt(l, o));
  }

  /// The reader closed the page of [book].
  void leave(Item book) {
    if (item == null && _opening == null && speech.item?.id == book.id) unawaited(speech.close());
  }

  /// The sentence at [o], never the middle of one that is spoken in parts.
  static int _indexAt(List<Sentence> l, int o) {
    var at = 0;
    for (final (i, x) in l.indexed) {
      if (x.from <= o || i == 0) at = i;
    }
    while (at > 0 && l[at - 1].start == l[at].start) {
      at--;
    }
    return at;
  }

  /// While paused, it can move there without a [start].
  Future<void> jump(int s, int o, {bool start = true, Why why = Why.jump}) async {
    final d = doc;
    if (d == null) return;
    final round = ++_round;
    _stopClock(0);
    words = const [];
    if (s != section || _list.isEmpty) {
      section = s;
      final l = await speech.list(s);
      if (round != _round) return;
      _list = l;
    }
    _at = _indexAt(_list, o);
    if (_list.isEmpty) return _section(1, round, start, why);
    await _say(round, start, why);
  }

  Future<void> _section(int dir, int round, [bool start = true, Why why = Why.dry]) async {
    final d = doc!;
    var s = section + dir;
    while (s >= 0 && s < d.sections) {
      final l = await speech.list(s);
      if (round != _round) return;
      if (l.isNotEmpty) {
        section = s;
        _list = l;
        _at = dir > 0 ? 0 : l.length - 1;
        return _say(round, start, why);
      }
      s += dir;
    }
    await _finish();
  }

  Future<void> _finish() async {
    playing = speech.playing = false;
    if (holds) {
      waiting = false;
      _held = null;
      speech.leaveWait();
    }
    _stopClock(_length);
    _sitting?.rest();
    final i = item!;
    lib.moveTo(i, place: i.place!, progress: 1, unit: max(0, i.units - 1));
    notifyListeners();
  }

  Deck _engine() {
    if (_deck case final d?) return d;
    final d = _deck = _newDeck();
    d.position.listen((ms) {
      // The end of the sentence before may still be told.
      if (!playing || waiting || _base == 0 && ms > sentenceMs + 800) return;
      _base = ms;
      _clock
        ..reset()
        ..start();
    });
    d.done.listen((_) {
      if (playing && !waiting) _next();
    });
    return d;
  }

  void _stopClock(int at) {
    _clock
      ..stop()
      ..reset();
    _base = at;
  }

  /// Plays the sentence at [_at], or waits until enough of it is ready.
  Future<void> _say(int round, [bool start = true, Why why = Why.jump]) async {
    final held = _held;
    if (held != null) why = held;
    _settled = false;
    playing = speech.playing = start;
    problem = null;
    speech.aim(section, _at);
    await speech.known(why);
    if (round != _round) return;
    if (start && !(held == null ? speech.enough(why) : speech.reached(why))) {
      waiting = true;
      _held = why;
      words = const [];
      _length = 0;
      _stopClock(0);
      _sitting?.rest();
      unawaited(_deck?.pause());
      notifyListeners();
      final ok = await speech.wait(why);
      if (round != _round || !waiting) return;
      _held = null;
      if (!ok) return _stay();
    } else {
      _held = null;
      // A wait for another place is over when this one has enough at once.
      if (speech.waiting) speech.leaveWait();
    }
    await _play(round);
  }

  /// There is nothing to play.
  void _stay() {
    _stopClock(0);
    _length = 0;
    playing = waiting = speech.playing = false;
    _held = null;
    problem = speech.problem;
    _sitting?.rest();
    notifyListeners();
  }

  Future<void> _play(int round) async {
    waiting = true;
    final clip = await speech.head();
    if (round != _round) return;
    if (clip == null) return _stay();
    final x = _list[_at], d = doc!;
    _stopClock(0);
    _length = clip.ms;
    words = timeWords(x.text, clip.ms, clip.quiet, clip.weights);
    waiting = false;
    if (playing) _sitting?.go();
    _sitting?.tick();
    final m = _engine();
    await m.open(clip.path, speed: speed, play: playing);
    if (round != _round) return;
    if (playing) _clock.start();
    lib.moveTo(item!, place: d.placeAt(section, x.from), progress: min(.99, d.readAt(section, x.from)), unit: d.unitAt(section, x.from), quiet: true);
    _settled = true;
    notifyListeners();
    _queue();
  }

  /// The player is in the sentence at [_at].
  bool _settled = false;

  /// Lets the player go on into the next sentence without a gap, where none is
  /// wanted and nothing stops there.
  void _queue() {
    if (_deck == null || !_settled || waiting || !playing) return;
    unawaited(_deck!.queue(_follows()?.path));
  }

  Clip? _follows() {
    final x = sentence;
    if (speech.following case (final next, final clip)? when x != null && !x.heading && !next.sentence.heading) {
      if (sleep?.chapter ?? false) return doc!.chapterAt(next.section, next.sentence.from) == chapter ? clip : null;
      final left = Duration(milliseconds: (_length - sentenceMs) ~/ speed);
      return _sleepAt != null && !DateTime.now().add(left).isBefore(_sleepAt!) ? null : clip;
    }
    return null;
  }

  /// Shows what went wrong with the voice while nothing waited for it.
  void _made() {
    _queue();
    if (item != null && !playing && !waiting && speech.problem != problem && speech.problem != null) {
      problem = speech.problem;
      notifyListeners();
    }
  }

  /// "Start now", before everything that was asked for is ready.
  void startNow() => speech.startNow();

  /// Gets it ready without the reader, who is told when it is.
  void tellMe() {
    if (!waiting) return;
    _round++;
    playing = waiting = speech.playing = false;
    _held = null;
    speech.tellMe();
    notifyListeners();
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
      if (gap) await Future<void>.delayed(breath);
      if (round != _round) return;
      _at++;
      return _say(round, true, Why.dry);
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
    if (_deck == null || _length == 0 || _deck!.ended) return _say(++_round, true, Why.start);
    playing = speech.playing = true;
    if (waiting) return notifyListeners();
    _sitting?.go();
    _clock.start();
    notifyListeners();
    await _deck!.play();
  }

  @override
  Future<void> pause() async {
    playing = speech.playing = false;
    if (speech.waiting || holds) {
      // It goes on getting ready, without starting by itself.
      _round++;
      waiting = false;
      _held = null;
      speech.leaveWait();
    }
    _base = sentenceMs;
    _clock
      ..stop()
      ..reset();
    _sitting?.rest();
    notifyListeners();
    await _deck?.pause();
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
    speech.speed = speed = double.parse(v.clamp(.5, 3).toStringAsFixed(2));
    item?.extra['speed'] = speed;
    if (item != null) lib.store.putItem(item!);
    _base = sentenceMs;
    if (_clock.isRunning) _clock.reset();
    await _deck?.rate(speed);
    notifyListeners();
  }

  /// Takes [v] from here on, and for the books to come.
  Future<void> setVoice(Voice v) async {
    settings.set('voice', v.id);
    if (v.engine == Engine.world) settings.set('worldVoice', v.id);
    if (item == null || v.engine.pack != null && !choice.ready(v.engine)) return;
    voice = v;
    speech.use(v, lang: v.engine == Engine.natural || v.engine == Engine.quick ? 'en' : speech.lang);
    if (playing) {
      await _say(++_round);
    } else {
      _length = 0;
      notifyListeners();
    }
  }

  Future<void> _leave() async {
    _round++;
    playing = waiting = speech.playing = false;
    _held = null;
    _sitting?.rest();
    _sitting = null;
    item = null;
    _list = const [];
    words = const [];
    _length = 0;
    await _deck?.stop();
  }

  @override
  Future<void> close() async {
    await _leave();
    await speech.close();
    notifyListeners();
  }

  /// Deletes the speech that was made, apart from the sentence that is playing,
  /// and makes what comes next again.
  Future<void> clearCache() => speech.clear();

  /// Gives the memory of the voice back while nobody listens.
  Future<void> relax() => speech.relax();

  Future<void> shutDown() async {
    await _leave();
    await speech.shutDown();
    await _deck?.dispose();
    _deck = null;
  }
}

import 'dart:async';
import 'dart:io';
import 'dart:math';

import '../data/lang.dart';
import '../data/library.dart';
import '../data/models.dart';
import '../data/settings.dart';
import '../reader/document.dart';
import '../reader/piece.dart' show Run;
import 'deck.dart';
import 'drowse.dart';
import 'kept.dart';
import 'language.dart' show worldLanguages;
import 'packs.dart';
import 'player.dart' show Sleep;
import 'say_like.dart';
import 'sentences.dart';
import 'sound.dart';
import 'speech.dart';
import 'voice_choice.dart';
import 'voices.dart';

/// Reads an ebook or a PDF out loud, sentence by sentence. [speech] makes the
/// speech; this plays it, and never goes on into a sentence that isn't ready.
class Narrator extends Sound {
  Narrator(this.lib, this.settings, this.packs, this.cache, {Future<NaturalSpeaker> Function(String dir)? speak, Deck Function()? deck, Speech? speech, VoiceChoice? choice, this.breath = const Duration(milliseconds: 500), this.beat = const Duration(milliseconds: 550)})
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

  /// How long the first words wait for the finish of the loader, when its big word has landed.
  final Duration beat;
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

  /// On the way to the first sound, whether it has to wait for it or not.
  bool get begins => _opening != null || playing && _length == 0;

  /// The book has nothing to read out.
  bool wordless = false;
  String? get problem => _trouble?.call();
  set problem(String? s) => _trouble = s == null ? null : () => s;
  String Function()? _trouble;

  /// Something to tell once, while the reading goes on.
  String? get notice => _notice?.call();
  set notice(String? s) => _notice = s == null ? null : () => s;
  String Function()? _notice;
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

  /// The round that is on its way to a sentence. Play and pause in the meantime only say what happens there.
  int _way = -1;
  bool get _moving => _way == _round;

  /// The player has the sentence at [_at], and [_open] when it took it.
  bool _settled = false, _open = false;
  Sitting? _sitting;

  Sentence? get sentence => _at < _list.length ? _list[_at] : null;
  int get chapter => doc == null ? 0 : doc!.chapterAt(section, sentence?.from ?? 0);

  @override
  String get heading => item?.title ?? '';
  String get chapterTitle => doc == null || doc!.chapters.isEmpty ? '' : chapterName(doc!.chapters[chapter].title, chapter);
  @override
  String get line => waiting ? t('narration.gettingReady') : chapterTitle.isEmpty ? t('narration.narrating') : chapterTitle;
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
  int get sentenceMs => min(_length, max(0, _base + (_clock.isRunning ? (_clock.elapsedMicroseconds * speed / 1000).round() : 0)));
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
          ? t('narration.sleep.chapter')
          : t('voice.time.bare.minutes', {'n': max(1, ((_sleepLeft ?? _sleepAt!.difference(clock())).inSeconds / 60).ceil())});

  void setSleep(Sleep? s) {
    sleep = s;
    _sleepAt = null;
    _sleepLeft = s == null || s.chapter ? null : Duration(minutes: s.minutes);
    if (_settled && playing) _runSleep();
    _queue();
    _doze();
    notifyListeners();
  }

  @override
  void addTime(int minutes) {
    if (_sleepAt == null) return setSleep(Sleep.minutes(minutes));
    _sleepAt = _sleepAt!.add(Duration(minutes: minutes));
    _doze();
    _queue();
    notifyListeners();
  }

  /// Where the voice began to fade. With a timer in minutes the next evening goes on from there.
  Piece? _dimmed;
  @override
  late final drowse = Drowse(
    () {
      if (!playing || waiting || sleep == null) return null;
      if (_sleepAt case final at?) return at.difference(clock());
      final d = doc, now = chapter, ms = d == null ? null : speech.until((x) => d.chapterAt(x.section, x.sentence.from) != now);
      return ms == null ? null : Duration(milliseconds: (ms - sentenceMs) ~/ speed);
    },
    (v) {
      if (v < 1 && sentence != null) _dimmed ??= Piece(section, _at, sentence!, _list);
      if (v == 1) _dimmed = null;
      if (_deck case final Fades d) d.volume(v);
    },
  );
  void _doze() => drowse.look(playing: playing, timed: sleep != null);

  /// What is left of the timer while nothing can be heard yet. Waiting for speech doesn't use it up.
  Duration? _sleepLeft;
  void _runSleep() {
    if (_sleepLeft == null) return;
    _sleepAt = clock().add(_sleepLeft!);
    _sleepLeft = null;
  }

  void _holdSleep() {
    if (_sleepAt == null) return;
    _sleepLeft = _sleepAt!.difference(clock());
    _sleepAt = null;
  }

  /// The voice for English books, if there is one that can speak right now.
  Future<Voice?> pickVoice() => choice.english();

  Future<Choice> _choose(Item book) => choiceFor(book, speech.doc!);

  /// Who reads [book]: the voice that was picked for it, as long as that is here and can.
  Future<Choice> choiceFor(Item book, Document d) async {
    final lang = await languageOf(book, d), own = await choice.byId(book.extra['voice'] as String?);
    if (own != null && (own.speaks(lang ?? 'en') || own.engine == Engine.world && worldLanguages.contains(lang ?? 'en'))) return (voice: own, lang: lang ?? 'en', offerWorld: false, note: null);
    return choice.forLanguage(lang);
  }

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

  /// Somebody asked for silence before the book was open.
  bool _hush = false;

  /// The language of the book, whatever the voice speaks.
  String _lang = 'en';

  Future<void> _start(Item book, int? s, int? o) async {
    _hush = false;
    final left = item?.id == book.id ? null : _leave(), round = ++_round;
    await left;
    if (round != _round) return;
    await speech.open(book);
    if (round != _round) return;
    final (s0, o0) = speech.doc!.spotOf(book.place);
    final speaks = await speech.speaks(s ?? s0);
    if (round != _round) return;
    if (!speaks) {
      item = book;
      return _wordless();
    }
    final c = await _choose(book);
    if (round != _round) return;
    if (c.voice == null) return speech.close();
    voice = c.voice;
    speech.use(c.voice!, lang: _lang = c.lang);
    if (item?.id != book.id) {
      item = book;
      speech.speed = speed = (book.extra['speed'] as num?)?.toDouble() ?? settings.speed;
      _sitting = Sitting(lib, book, Act.listen, () => book.progress);
      setSleep(Sleep.parse(settings.sleep));
      if (c.note != null && book.extra['told'] != c.lang) {
        book.extra['told'] = c.lang;
        _notice = () => wrongLanguage(c.voice!, c.lang);
      }
    }
    await jump(s ?? s0, o ?? o0, start: !_hush, why: Why.start);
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

  /// Sets off for another sentence. What was on its way before is void.
  int _go([bool? play]) {
    _settled = _open = false;
    if (play != null) playing = speech.playing = play;
    return _way = ++_round;
  }

  /// While paused, it can move there without a [start].
  Future<void> jump(int s, int o, {bool start = true, Why why = Why.jump}) async {
    final d = doc;
    if (d == null) return;
    final round = _go(start);
    unawaited(_deck?.pause());
    _stopClock(0);
    words = const [];
    if (s != section || _list.isEmpty) {
      final l = await speech.list(s);
      if (round != _round) return;
      section = s;
      _list = l;
    }
    _at = _indexAt(_list, o);
    if (_list.isEmpty) {
      final to = await _beyond(1, round) ?? await _beyond(-1, round);
      if (round != _round) return;
      if (to == null) return _wordless();
      _take(to);
    }
    await _say(round, why);
  }

  /// The next sentence in the sections after this one, or the last one in those before it.
  Future<Piece?> _beyond(int dir, int round) async {
    final d = doc!;
    for (var s = section + dir; s >= 0 && s < d.sections; s += dir) {
      final l = await speech.list(s);
      if (round != _round) return null;
      if (l.isNotEmpty) return Piece(s, dir > 0 ? 0 : l.length - 1, dir > 0 ? l.first : l.last, l);
    }
    return null;
  }

  void _take(Piece x) {
    section = x.section;
    _list = x.list ?? _list;
    _at = x.index;
  }

  void _wordless() {
    _stay();
    wordless = true;
    _trouble = () => t('narration.noWords');
    notifyListeners();
  }

  void _finish() {
    _way = -1;
    playing = speech.playing = false;
    if (holds) {
      waiting = false;
      _held = null;
      speech.leaveWait();
    }
    _stopClock(0);
    _length = 0;
    _sitting?.rest();
    final i = item!;
    lib.moveTo(i, place: i.place ?? doc!.placeAt(section, sentence?.from ?? 0), progress: 1, unit: max(0, i.units - 1));
    notifyListeners();
  }

  Deck _engine() {
    if (_deck case final d?) return d;
    final d = _deck = _newDeck();
    d.position.listen((ms) {
      // The end of the sentence before may still be told.
      if (!playing || !_open || _base == 0 && ms > sentenceMs + 800) return;
      _base = ms;
      _clock
        ..reset()
        ..start();
    });
    d.done.listen((_) {
      if (_open && !waiting) _next();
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
  Future<void> _say(int round, [Why why = Why.jump]) async {
    final held = _held;
    if (held != null) why = held;
    problem = null;
    speech.aim(section, _at);
    await speech.known(why);
    if (round != _round) return;
    if (playing && !(held == null ? speech.enough(why) : speech.reached(why))) {
      waiting = true;
      _held = why;
      words = const [];
      _length = 0;
      _stopClock(0);
      _sitting?.rest();
      _holdSleep();
      unawaited(_deck?.pause());
      notifyListeners();
      final long = Stopwatch()..start(), ok = await speech.wait(why);
      if (round != _round || !waiting) return;
      _held = null;
      if (!ok) return _stay();
      notifyListeners();
      if (why == Why.start && !speech.early && long.elapsed > beat * 1.5) await Future<void>.delayed(beat);
      if (round != _round) return;
    } else {
      _held = null;
      // A wait for another place is over when this one has enough at once.
      if (speech.waiting) speech.leaveWait();
    }
    await _play(round);
  }

  /// There is nothing to play.
  void _stay() {
    _way = -1;
    _stopClock(0);
    _length = 0;
    playing = waiting = speech.playing = false;
    _held = null;
    _trouble = speech.trouble;
    _sitting?.rest();
    notifyListeners();
  }

  Future<void> _play(int round, {bool again = false}) async {
    waiting = true;
    final clip = await speech.head();
    if (round != _round) return;
    if (clip == null) return _stay();
    final x = _list[_at], m = _engine(), loud = playing;
    _stopClock(0);
    _length = clip.ms;
    words = timeWords(x.text, clip.ms, clip.quiet, SayLike.weigh(x.text, SayLike(settings).of(item), clip.weights));
    waiting = false;
    _way = -1;
    _settled = true;
    if (playing) _sitting?.go();
    _sitting?.tick();
    if (playing) _runSleep();
    _doze();
    try {
      await m.open(clip.path, speed: speed, play: playing);
      if (!File(clip.path).existsSync()) throw FileSystemException('gone', clip.path);
    } on Object {
      // Somebody cleared the storage in this moment. It is made once more.
      if (round != _round) return;
      if (again) return _stay();
      _settled = false;
      speech.lost();
      return _play(round, again: true);
    }
    if (round != _round) return;
    if (playing != loud) unawaited(playing ? m.play() : m.pause());
    if (playing) _clock.start();
    _keep();
    _open = true;
    notifyListeners();
    _queue();
  }

  /// The book opens here the next time.
  void _keep() {
    final d = doc!, o = _list[_at].from;
    lib.moveTo(item!, place: d.placeAt(section, o), progress: min(.99, d.readAt(section, o)), unit: d.unitAt(section, o), quiet: true);
  }

  /// Lets the player go on into the next sentence by itself, unless something stops there.
  void _queue() {
    if (_deck == null || !_open || waiting || !playing) return;
    final next = _follows();
    unawaited(_deck!.queue(next?.$2.path, breath: next != null && _rests(next.$1.sentence) ? breath : Duration.zero));
  }

  /// There is a pause on both sides of a heading.
  bool _rests(Sentence next) => next.heading || (sentence?.heading ?? false);

  (Piece, Clip)? _follows() {
    final next = speech.following;
    if (next == null || sentence == null) return null;
    final left = Duration(milliseconds: (_length - sentenceMs) ~/ speed);
    return _ends(next.$1, clock().add(left)) ? null : next;
  }

  /// Whether the timer stops the reading before [next], which begins at [then].
  bool _ends(Piece next, DateTime then) =>
      (sleep?.chapter ?? false) && doc!.chapterAt(next.section, next.sentence.from) != chapter || _sleepAt != null && !then.isBefore(_sleepAt!);

  /// Shows what went wrong with the voice while nothing waited for it.
  void _made() {
    _queue();
    if (item != null && !playing && !waiting && speech.problem != problem && speech.problem != null) {
      _trouble = speech.trouble;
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
    final round = _go(), l = _list, at = _at + 1;
    var next = at < l.length ? Piece(section, at, l[at]) : await _beyond(1, round);
    if (round != _round) return;
    if (next == null) return _finish();
    if (_ends(next, clock())) {
      // It goes on with the next sentence, another day too, or with those that were already hard to hear.
      if (!(sleep?.chapter ?? true)) next = _dimmed ?? next;
      playing = speech.playing = false;
      _sitting?.rest();
      drowse.sleep();
      setSleep(null);
      _take(next);
      _keep();
    } else if (_deck!.ended && _rests(next.sentence)) {
      await Future<void>.delayed(breath);
      if (round != _round) return;
    }
    _take(next);
    await _say(round, Why.dry);
  }

  @override
  Future<void> play() async {
    _hush = false;
    if (item == null || playing) return;
    if (!_moving && _list.isEmpty) return jump(section, 0, why: Why.start);
    if (!_moving && (_deck == null || _length == 0 || _deck!.ended)) return _say(_go(true), Why.start);
    // Nothing of this place was heard yet, and there is not enough of it to go on without a stop.
    if (_moving ? waiting : sentenceMs == 0 && !speech.enough(Why.jump)) return _say(_go(true));
    playing = speech.playing = true;
    notifyListeners();
    if (_moving) return;
    _sitting?.go();
    _runSleep();
    _doze();
    _clock.start();
    await _deck!.play();
    _queue();
  }

  @override
  Future<void> pause() async {
    _hush = true;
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
    _doze();
    notifyListeners();
    await _deck?.pause();
  }

  Future<void> _step(int by) async {
    final round = _go();
    int head(int i) => _list.indexWhere((x) => x.start == _list[i].start);
    if (_list.isEmpty) return _wordless();
    unawaited(_deck?.pause());
    var to = head(_at);
    if (by < 0) to = to == 0 ? -1 : head(to - 1);
    if (by > 0) to = _list.lastIndexWhere((x) => x.start == _list[_at].start) + 1;
    if (to < 0 || to >= _list.length) {
      final next = await _beyond(by, round);
      if (round != _round) return;
      if (next == null && by > 0) return _finish();
      // Before the first sentence there is only the first one again.
      _take(next ?? Piece(section, 0, _list.first));
    } else {
      _at = to;
    }
    await _say(round);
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
    await jump(s, o, start: playing);
  }

  Future<void> setSpeed(double v) async {
    speech.speed = speed = double.parse(v.clamp(.5, 3).toStringAsFixed(2));
    item?.extra['speed'] = speed;
    if (item != null) lib.store.putItem(item!);
    _base = sentenceMs;
    if (_clock.isRunning) _clock.reset();
    await _deck?.rate(speed);
    _queue();
    notifyListeners();
  }

  /// Takes [v] from here on. The book that is open keeps it, and other books follow only [everywhere].
  Future<void> setVoice(Voice v, {bool everywhere = false}) async {
    if (item case final i?) {
      i.extra['voice'] = v.id;
      lib.store.putItem(i);
    }
    if (everywhere || item == null || settings.voice == null) {
      settings.set('voice', v.id);
      if (v.engine == Engine.world) settings.set('worldVoice', v.id);
    }
    if (item == null || v.engine.pack != null && !choice.ready(v.engine)) return;
    voice = v;
    speech.use(v, lang: _lang);
    if (playing || _moving) {
      final round = _go();
      unawaited(_deck?.pause());
      await _say(round);
    } else {
      _length = 0;
      notifyListeners();
    }
  }

  Future<void> _leave() async {
    _round++;
    _settled = _open = false;
    playing = waiting = speech.playing = false;
    _held = null;
    _sitting?.rest();
    _sitting = null;
    item = null;
    problem = null;
    wordless = false;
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

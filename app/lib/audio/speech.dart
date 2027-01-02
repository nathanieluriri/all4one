import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../data/fmt.dart' show timer;
import '../data/lang.dart';
import '../data/library.dart';
import '../data/models.dart';
import '../data/settings.dart';
import '../platform/battery.dart';
import '../platform/work.dart';
import '../reader/document.dart';
import '../reader/pdf_script.dart';
import 'kept.dart';
import 'language.dart';
import 'packs.dart';
import 'say_like.dart';
import 'sentences.dart';
import 'tally.dart';
import 'voices.dart';

const _second = 1000, _minute = 60 * _second;

/// Speech from here on, before "Start now" is there.
const soonest = 20 * _second;

/// How far ahead speech is made while nobody waits for it.
const farAhead = 30 * _minute;

/// What [Speech.problem] says when the device is full.
String get noRoom => t('voice.noRoom');

/// Why the reading has to wait: for its first start at a place, after a jump, or
/// because it caught up with the voice.
enum Why { start, jump, dry }

enum Stage {
  /// No book, or nothing to do for it.
  off,

  /// Trying how fast the voice is here.
  fitting,

  /// Making speech.
  making,

  /// Far enough ahead, or at the end of the book.
  ahead,

  /// Resting to save the battery.
  saving,

  /// It can't go on, and [Speech.problem] says why.
  stuck,
}

/// A sentence that was just made.
class Made {
  const Made(this.number, this.words, this.ms);

  /// Counts up from 1, over the life of the app.
  final int number;
  final List<String> words;
  final int ms;
}

/// One sentence of a book and where it is.
class Piece {
  const Piece(this.section, this.index, this.sentence, [this.list]);
  final int section, index;
  final Sentence sentence;

  /// All of its section, for those who go there.
  final List<Sentence>? list;
}

/// A book that is open to be spoken. It closes when the last one lets go of it.
class Script {
  Script(this.item, this.doc);
  static Future<Script> open(Library lib, Item item) async => Script(item, item.kind == Kind.pdf ? await PdfScript.open(lib, item) : await Document.open(lib, item));
  final Item item;
  final Document doc;
  final _lists = <int, Future<List<Sentence>>>{};
  int _users = 0;

  Future<List<Sentence>> list(int s) {
    if (_lists.length > 40) _lists.remove(_lists.keys.first);
    return _lists[s] ??= doc.doc(s).then((d) => sentencesOf(d, languageCode(item.language) ?? item.extra['guessed'] as String?)).catchError((Object e) {
      debugPrint('speech: section $s: $e');
      return const <Sentence>[];
    });
  }

  /// The first sentence at [index] or in a section after it.
  Future<Piece?> from(int s, int index) async {
    for (; s < doc.sections; s++, index = 0) {
      final l = await list(s);
      if (index < l.length) return Piece(s, index, l[index]);
    }
    return null;
  }

  /// Whether there is anything to read out, looked for from section [s] on first.
  Future<bool> speaks(int s) async => await from(s, 0) != null || await from(0, 0) != null;

  int global(Piece x) => doc.global(x.section, x.sentence.from);
  int get total => doc.sections == 0 ? 0 : doc.global(doc.sections - 1, doc.lens.isEmpty ? 0 : doc.lens.last);

  void hold() => _users++;
  Future<void> drop() async {
    if (--_users == 0) await doc.close();
  }
}

/// How much more can be made ready at once.
enum More { chapter, hours, book }

/// What one of those takes.
typedef Cost = ({More what, int ms, int bytes, Duration? time});

class _Extra {
  _Extra(this.script, this.voice, this.lang, this.section, this.index, {required this.until, required this.most, required this.total});
  final Script script;
  final Voice voice;
  final String lang;
  int section, index;

  /// Ends at this letter of the book, or after so many milliseconds.
  final int until;
  final int? most;

  /// About how much it will be.
  final int total;
  int done = 0;
  bool waits = false;
  final over = Completer<void>();
}

/// Long work that has all the time the reader doesn't need, sentence by sentence.
abstract interface class LongWork {
  /// Whether there is anything to do at all.
  bool get busy;

  /// The next sentence, or null while it has to wait.
  Future<({Script script, Piece piece, Voice voice, String lang})?> next();

  /// It can't go on, and why.
  void failed(String Function() why);

  /// The books whose speech stays, however little room there is.
  Set<String> get keeps;
}

/// Makes all speech, and knows how much of it lies ahead of the reader. The
/// narrator only plays what this has made.
class Speech extends ChangeNotifier {
  Speech(this.lib, this.settings, this.packs, this.cache, {Future<NaturalSpeaker> Function(String dir)? speak, Future<Charge?> Function()? battery, int Function()? now})
      : _battery = battery ?? Battery.now,
        now = now ?? (() => _watch.elapsedMilliseconds) {
    _start = speak == null ? (dir, n) => NaturalSpeaker.start(dir, threads: n) : (dir, _) => speak(dir);
    speaker = Kept(() => _load(_engine, threadsOf(_engine)), (s) => s.stop(), const Duration(minutes: 3));
    settings.addListener(_changed);
  }

  static final _watch = Stopwatch()..start();
  final Library lib;
  final Settings settings;
  final PackStore packs;
  final String cache;
  final Future<Charge?> Function() _battery;

  /// Milliseconds on some clock, only for measuring.
  final int Function() now;
  late final Future<NaturalSpeaker> Function(String dir, int threads) _start;

  /// One voice model for the whole app, so the next book starts at once.
  late final Kept<NaturalSpeaker> speaker;
  Engine _engine = Engine.natural;

  /// The voices that have to be downloaded again, when that is the [problem].
  Pack? get broken => problem == null ? null : _broken;
  Pack? _broken;
  String? _loading;

  /// Loads a voice model. Files that are damaged can end the whole app there, so they are looked at first, and a load
  /// that never came back is not tried again just like that.
  Future<NaturalSpeaker> _load(Engine e, int threads) async {
    final k = e.pack!, key = 'voiceLoad.${k.id}', fell = settings.raw(key) as int? ?? 0, whole = await packs.sound(k);
    if (whole == false || fell > (whole == null ? 0 : 1)) {
      settings.note(key, null);
      packs.spoil(k);
      _broken = k;
      throw _Broken(() => t(whole == false ? 'voice.damaged' : 'voice.fell', {'voices': k.what}));
    }
    settings.note(_loading = key, fell + 1);
    try {
      final s = await _start(packs.dir(k), threads);
      if (whole == null) unawaited(packs.vouch(k));
      return s;
    } finally {
      if (_loading == key) settings.note(key, null);
      _loading = null;
    }
  }

  LongWork? long;
  Tally? tally;

  /// Called when a book is ready that the reader wanted to be told about.
  void Function(Item book)? onReady;

  Script? _script;
  Voice? voice;
  String lang = 'en';
  double _speed = 1;

  Item? get item => _script?.item;
  Document? get doc => _script?.doc;

  // The line of made sentences, without a gap, from the playhead on.

  final _line = <(Piece, Clip)>[];
  int _sum = 0;

  /// Where the line ends. Null when it goes to the end of the book.
  Piece? _next;
  bool _open = false;
  int _round = 0;
  final _known = <String, Clip>{};

  /// How much of the first sentence was heard already.
  int Function() played = () => 0;

  /// Speech from the playhead on without a gap, in milliseconds at normal speed.
  int get readyMs => max(0, _sum - (_line.isEmpty ? 0 : min(played(), _line.first.$2.ms)));

  /// Whether the speech goes on to the last sentence of the book.
  bool get toTheEnd => _open && _next == null;

  /// Seconds of speech made in a second. Null until that is known.
  double? get rate => voice == null ? null : rateOf(voice!.engine);
  double? rateOf(Engine e) => _rates[e]?.rate ?? (settings.raw('voiceSpeed.${_keyOf(e)}') as num?)?.toDouble();
  int threadsOf(Engine e) => (settings.raw('voiceSpeed.${_keyOf(e)}.threads') as int?) ?? NaturalSpeaker.someThreads;
  static String _keyOf(Engine e) => e.pack?.id ?? e.name;
  final _rates = <Engine, _Rate>{};

  /// Whether the voice stays ahead of the reading by itself.
  bool get fast => (rate ?? 0) >= _speed * 1.15;

  /// Whether the reading will catch up with the voice.
  bool get slow => rate != null && rate! < _speed;

  // Waiting

  Completer<bool>? _gate;
  Why _why = Why.start;
  bool _tell = false, _playing = false, _halted = false;

  /// The reader waits for the reading to begin.
  bool get waiting => _gate != null;

  /// The reader went away and wants to be told.
  bool get telling => _tell;
  Why get why => _why;
  Stage stage = Stage.off;
  String? get problem => trouble?.call();

  /// The same as a question, so that it follows the language of the app.
  String Function()? trouble;

  /// What is waited for, in milliseconds of speech.
  int get goalMs => toTheEnd ? max(1, readyMs) : max(1, _goal(_why));

  /// Whether that is all there is left of the book.
  bool get allOfIt => toTheEnd || _restMs() <= _want(_why);
  double get part => (readyMs / goalMs).clamp(0, 1);

  /// The time until the goal is reached.
  Duration? get left {
    final r = rate, more = goalMs - readyMs;
    return r == null || r <= 0 ? null : Duration(milliseconds: more <= 0 ? 0 : more ~/ r);
  }

  /// How long [ms] of speech plays before the voice is caught up with. Null when
  /// that never happens. During a wait it stays what it was until it is quite wrong.
  Duration? lasts(int ms) {
    if (!slow) return null;
    final now = ms / _speed / max(.01, 1 - rate! / _speed), key = (ms, _speed, voice?.engine);
    if (!waiting || _lasted == null || _lastedOf != key || (now / _lasted! - 1).abs() > .35) {
      _lasted = now;
      _lastedOf = key;
    }
    return Duration(milliseconds: _lasted!.round());
  }

  double? _lasted;
  Object? _lastedOf;

  bool get canStartNow => waiting && _line.isNotEmpty && (readyMs >= soonest || toTheEnd);

  double get speed => _speed;
  set speed(double v) {
    if (_speed == v) return;
    _speed = v;
    _look();
    notifyListeners();
  }

  /// The newest sentences, the last one first, and how many there were ever.
  final made = <Made>[];
  int count = 0;

  /// The next sentences to be made.
  List<String> coming = const [];

  /// Whole minutes that are ready.
  int get minutes => readyMs ~/ _minute;

  int get _chapter => _place == null || doc == null || doc!.chapters.isEmpty ? -1 : doc!.chapterAt(_place!.section, _place!.sentence.from);
  String get chapter => _chapter < 0 ? '' : chapterName(doc!.chapters[_chapter].title, _chapter);
  String get nextChapter => _chapter < 0 || _chapter + 1 >= doc!.chapters.length ? '' : chapterName(doc!.chapters[_chapter + 1].title, _chapter + 1);
  Piece? _place;

  int _goal(Why why) => min(_want(why), _restMs());

  int _want(Why why) {
    final set = switch (settings.speechAhead) { 'safe' => _safe(), final m => int.parse(m) * _minute };
    return switch (why) { Why.start => set, Why.jump => min(set, slow ? 2 * _minute : 30 * _second), Why.dry => 2 * _minute };
  }

  /// Enough that the reading gets to the end of the chapter without a stop.
  int _safe() {
    final r = rate;
    if (r == null || fast) return soonest;
    final d = doc, at = _place;
    if (d == null || at == null) return soonest;
    final (es, eo) = d.chapters.isEmpty ? (d.sections - 1, d.lens.isEmpty ? 0 : d.lens.last) : d.endOf(_chapter);
    return max(soonest, ((d.global(es, eo) - _script!.global(at)) * _perLetter * (1 - r / _speed) * 1.15).round());
  }

  /// Milliseconds of speech for a letter, better known with every sentence made.
  double _perLetter = 68;

  /// About how much speech the book has from the playhead on: what is made, and a guess for the rest of it.
  int _restMs() {
    final s = _script;
    if (s == null || _place == null || s.total == 0) return 1 << 40;
    if (_next == null) return max(1, readyMs);
    final more = max(_second, ((s.total - s.global(_next!)) * _perLetter).round()), step = more > _minute ? 10 * _second : _second;
    return ((readyMs + more) / step).ceil() * step;
  }

  void _weigh() {
    final s = _script;
    if (s == null || _line.isEmpty) return;
    final n = (_next == null ? s.total : s.global(_next!)) - s.global(_line.first.$1);
    // A few sentences say little, so the usual speed counts like some more of them.
    _perLetter = ((_sum + 68 * 300) / (max(0, n) + 300)).clamp(20, 400);
  }

  /// The sentence after the one at the playhead, when it is made.
  (Piece, Clip)? get following => _line.length > 1 && !_clearing ? _line[1] : null;
  bool _clearing = false;

  /// How much speech there is from the playhead on until [over], or null when that isn't made yet.
  int? until(bool Function(Piece) over) {
    var ms = 0;
    for (final (x, clip) in _line) {
      if (over(x)) return ms;
      ms += clip.ms;
    }
    return toTheEnd ? ms : null;
  }

  // Opening and moving

  /// Opens [book]. Speech is made for it once a voice and a place are known.
  Future<void> open(Item book) async {
    _halted = _left = _ended = false;
    if (_script?.item.id == book.id) return;
    await close(anyway: true);
    final n = ++_opens, s = (await Script.open(lib, book))..hold();
    // Another book was opened, or this one closed, while the file was read.
    if (n != _opens) return s.drop();
    _script = s;
    _perLetter = 68;
  }

  int _opens = 0;

  /// Takes this voice from here on. What it made for the book before is found again.
  void use(Voice v, {String lang = 'en'}) {
    if (problem != null) {
      trouble = null;
      if (stage == Stage.stuck) stage = Stage.off;
    }
    lang = spokenBy(v.engine, lang);
    if (voice?.id == v.id && this.lang == lang) return;
    voice = v;
    this.lang = lang;
    _again();
  }

  Future<List<Sentence>> list(int s) => _script!.list(s);
  Future<bool> speaks(int s) async => await _script?.speaks(s) ?? false;

  /// The reader is at this sentence. Speech is made from here on.
  void aim(int section, int index) {
    final hit = _line.indexWhere((x) => x.$1.section == section && x.$1.index == index);
    if (hit >= 0) {
      for (final (_, c) in _line.take(hit)) {
        _sum -= c.ms;
      }
      _line.removeRange(0, hit);
      _place = _line.first.$1;
    } else if (_next != null && _next!.section == section && _next!.index == index) {
      _line.clear();
      _sum = 0;
      _place = _next;
    } else {
      return _again((section, index));
    }
    _wake();
    notifyListeners();
  }

  /// Where the line begins, once somebody said so.
  (int, int)? _from;

  void _again([(int, int)? to]) {
    _moves++;
    _shut(false);
    _over(to);
  }

  /// How often somebody went to another place, or took another voice.
  int _moves = 0;

  void _over([(int, int)? to]) {
    _round++;
    _from = to ?? (_place == null ? _from : (_place!.section, _place!.index));
    _line.clear();
    _sum = 0;
    _next = _place = null;
    _open = false;
    notifyListeners();
    _wake();
  }

  Future<void>? _scanning;

  /// Finds what is on the disk already, from the end of the line on.
  Future<void> _scan() => _scanning ??= () async {
        while (_script != null && _from != null) {
          final round = _round, s = _script!;
          if (!_open) {
            final first = await s.from(_from!.$1, _from!.$2);
            if (round != _round) continue;
            _place = _next = first;
            _open = true;
          }
          while (_next != null && _sum < _target) {
            final x = _next!, clip = await _find(x.sentence.text);
            if (round != _round) break;
            if (clip == null) break;
            final then = await s.from(x.section, x.index + 1);
            if (round != _round) break;
            _add(x, clip, then);
          }
          if (round != _round) continue;
          await _see(round);
          if (round == _round) break;
        }
      }()
          .whenComplete(() => _scanning = null);

  void _add(Piece x, Clip clip, Piece? then) {
    if (_line.isEmpty) _place = x;
    _line.add((x, clip));
    _sum += clip.ms;
    _next = then;
    if (!_grew.isCompleted) _grew.complete();
  }

  var _grew = Completer<void>();

  /// Keeps the words of the next sentences at hand, for showing them.
  Future<void> _see(int round) async {
    final out = <String>[];
    var x = _next;
    while (x != null && out.length < 6) {
      out.add(x.sentence.text);
      x = await _script?.from(x.section, x.index + 1);
      if (round != _round) return;
    }
    coming = out;
    _weigh();
  }

  int get _target => max(farAhead, _tell || waiting ? _goal(_why) : 0);

  String _path(Item i, Voice v, String lang, String text) => p.join(cache, i.id, '${clipName(v.id, lang, said(i, text))}.flac');

  /// The words of a sentence the way the reader wants them said. A sentence that this changes gets a file of its own.
  String said(Item i, String text) => SayLike.apply(text, SayLike(settings).of(i));

  /// The reader changed how a word is said: what has it is made again, and the rest is found as it is.
  void resaid() => _script == null ? null : _over();

  /// Says a few words apart from any book, and gives the file.
  Future<String> taste(Voice v, String text) async {
    // Another voice model would throw out the one that a book needs now.
    final now = voice ?? _extra?.voice;
    if (now != null && now.engine != v.engine) v = now;
    final out = p.join(cache, v.made ? 'taste.flac' : 'taste.wav');
    await Directory(cache).create(recursive: true);
    if (!v.made) {
      await SystemVoices.make(text, v.id, out);
      return out;
    }
    if (_engine != v.engine) {
      await speaker.free();
      _engine = v.engine;
    }
    await speaker.use((m) => m.make(text, v.sid, out, lang: v.engine == Engine.world ? lang : 'en'));
    return out;
  }

  /// The file for a sentence, if there is one. Older versions kept WAVs.
  Future<Clip?> _find(String text, {Voice? by, String? of, Item? from}) async {
    final i = from ?? item, v = by ?? voice;
    if (i == null || v == null) return null;
    final path = _path(i, v, of ?? lang, text);
    if (_known[path] case final c?) return c;
    for (final f in [path, '${path.substring(0, path.length - 5)}.wav']) {
      try {
        final file = File(f);
        if (!await file.exists() || await file.length() == 0) continue;
        return _known[path] = await readClip(f);
      } on Object catch (e) {
        debugPrint('speech: $f: $e');
      }
    }
    return null;
  }

  /// Knows how much is made from the playhead on, as far as [why] needs it.
  Future<void> known(Why why) async {
    if (_open && _line.isNotEmpty && (_scanning == null || enough(why))) return;
    var over = false;
    unawaited(_scan().whenComplete(() => over = true));
    while (!over && !enough(why)) {
      if (_grew.isCompleted) _grew = Completer();
      await Future.any([_grew.future, _scanning ?? Future<void>.value()]);
    }
  }

  /// The sentence the reader is at, once it is made. Null when the reader moved on
  /// or it can't be made.
  Future<Clip?> head() async {
    final round = _round, moves = _moves;
    _halted = false;
    if (_line.isEmpty) trouble = null;
    _asked++;
    try {
      await known(Why.dry);
      while (round == _round && _line.isEmpty && _next != null && problem == null) {
        _wake();
        await _step.future;
      }
    } finally {
      _asked--;
    }
    // The files went, the reader didn't.
    if (round != _round && moves == _moves && _script != null) return head();
    if (round != _round || _line.isEmpty) return null;
    final clip = _line.first.$2;
    if (await File(clip.path).exists()) return round == _round ? clip : null;
    // Somebody cleared the storage. It is made again.
    lost();
    return head();
  }

  var _step = Completer<void>();
  void _told() {
    final s = _step;
    _step = Completer();
    s.complete();
    notifyListeners();
  }

  /// Files are gone, so everything is looked up again. Who waits goes on waiting.
  void lost() {
    _known.clear();
    _over();
  }

  // Waiting for enough

  /// Whether the reading can begin without waiting. [known] has to be awaited first.
  bool enough(Why why) => _line.isNotEmpty && (why == Why.dry || reached(why) || readyMs >= soonest && fast);

  /// Whether all that was waited for is there.
  bool reached(Why why) => _line.isNotEmpty && (toTheEnd || readyMs >= _goal(why));

  /// Ends with true when enough is ready or the reader pressed "Start now", and
  /// with false when the reader moved, paused or stopped it.
  Future<bool> wait(Why why) {
    _quiet();
    early = false;
    _why = why;
    _halted = false;
    _lasted = null;
    trouble = null;
    final gate = _gate = Completer<bool>();
    _hold(gate.future);
    _wake();
    _look();
    notifyListeners();
    return gate.future;
  }

  void startNow() {
    if (!canStartNow) return;
    early = true;
    _shut(true);
  }

  /// The reader ended the last wait before everything was ready.
  bool early = false;

  /// Goes on getting ready without playing, and tells the reader when it is.
  void tellMe() {
    if (!waiting) return;
    _tell = true;
    final all = _promise = Completer<bool>();
    _shut(false);
    _hold(all.future);
    notifyListeners();
  }

  Completer<bool>? _promise;

  void _shut(bool ok) {
    final g = _gate;
    _gate = null;
    if (g != null && !g.isCompleted) g.complete(ok);
  }

  void leaveWait() {
    _shut(false);
    notifyListeners();
  }

  /// Holds the work while the reader is away, with one notification.
  void _hold(Future<bool> until) {
    if (_goal(_why) < _minute) return;
    unawaited(Work.run(() => t('voice.work.book'), (progress) async {
      void tell() => progress(part, t('wait.ready', {'ready': timer(min(readyMs, goalMs)), 'goal': _spoken(goalMs)}));
      tell();
      addListener(tell);
      try {
        await until;
      } finally {
        removeListener(tell);
      }
    }, about: item, onStop: (_) => halt()));
  }

  static String _spoken(int ms) => ms < _minute ? t('voice.time.bare.seconds', {'n': ms ~/ _second}) : t('voice.time.bare.minutes', {'n': ms ~/ _minute});

  /// Lets the reading begin when there is enough.
  void _look() {
    if (!waiting && !_tell || _line.isEmpty) return;
    if (!toTheEnd && readyMs < _goal(_why)) return;
    if (waiting) return _shut(true);
    _tell = false;
    _promise?.complete(true);
    _promise = null;
    if (item case final i?) onReady?.call(i);
    if (_left) unawaited(close());
  }

  /// Nothing is made until the reader does something again.
  void halt() {
    _halted = true;
    _quiet();
    _extra?.over.complete();
    _extra = null;
    notifyListeners();
  }

  void _quiet() {
    _tell = false;
    _promise?.complete(false);
    _promise = null;
    _shut(false);
  }

  /// How many ask for the sentence at the playhead right now.
  int _asked = 0;

  /// Whether the book is being read out now.
  bool get playing => _playing;
  set playing(bool v) {
    if (_playing == v) return;
    _playing = v;
    if (v) {
      _halted = false;
      // Whoever listens already needn't be told that it is ready.
      if (_tell) _quiet();
    }
    _wake();
  }

  bool _left = false;

  /// Lets go of the book, unless the reader waits to be told about it.
  Future<void> close({bool anyway = false}) async {
    _playing = false;
    if (_tell && !anyway) {
      _left = true;
      return;
    }
    _left = false;
    final s = _script;
    _opens++;
    _moves++;
    _round++;
    _script = null;
    _quiet();
    _line.clear();
    _sum = 0;
    _next = _place = voice = null;
    _open = false;
    _from = null;
    coming = const [];
    _known.clear();
    trouble = null;
    // A voice is tried out for every book, so that goes on.
    if (_trying == null) stage = Stage.off;
    notifyListeners();
    await s?.drop();
  }

  void _changed() {
    if (_script == null) return;
    _look();
    _wake();
    notifyListeners();
  }

  // Making

  bool _running = false, _poked = false;
  Timer? _later;
  int _failed = 0;

  void _wake() {
    _poked = true;
    if (_running) return;
    _running = true;
    _later?.cancel();
    unawaited(_run().whenComplete(() {
      _running = false;
      if (_poked) _wake();
    }));
  }

  /// Works through everything there is to do, one sentence after the other.
  Future<void> _run() async {
    while (true) {
      _poked = false;
      if (_fits.isNotEmpty) {
        await _fit(_fits.first);
        continue;
      }
      if (_resting && _halted) return;
      if (_halted || problem != null) {
        if ((long?.busy ?? false) && await _longer()) continue;
        return;
      }
      await _scan();
      _look();
      _told();
      final s = _script, x = _next;
      if (s != null && x != null && _sum < _target) {
        if (!await _may(_needed)) return;
        _turn(Stage.making);
        await _make(s, x, voice!, lang);
        continue;
      }
      final e = _extra;
      if (e != null) {
        final x = await _missing(e);
        if (x == null) continue;
        e.waits = !await _may(false);
        if (e.waits) return _told();
        _turn(Stage.making);
        await _make(e.script, x, e.voice, e.lang, side: true);
        continue;
      }
      if ((long?.busy ?? false) && await _longer()) continue;
      _turn(_open ? Stage.ahead : Stage.off);
      if (_poked) continue;
      // Now that nobody waits, there is time to find the best speed.
      _later = Timer(const Duration(minutes: 1), () {
        final v = voice;
        if (v == null || !v.made || _playing || _halted || settings.raw('voiceSpeed.${_keyOf(v.engine)}.threads') != null) return;
        _fits.add(v.engine);
        _wake();
      });
      return;
    }
  }

  /// Makes one sentence of the long work. False when there is none.
  Future<bool> _longer() async {
    final w = long, x = await w?.next();
    if (w == null || x == null || w != long || _resting) return false;
    if (problem == null) _turn(Stage.making);
    await _make(x.script, x.piece, x.voice, x.lang, side: true, long: w);
    return true;
  }

  /// The long work has something to do again.
  void wake() {
    _resting = false;
    _wake();
  }

  bool _resting = false;

  void _turn(Stage s) {
    if (stage == s) return;
    stage = s;
    notifyListeners();
  }

  bool get _needed => waiting || _tell || _asked > 0 || _playing && readyMs < 2 * _minute;

  Future<bool> _may(bool needed) async {
    if (needed || !Battery.low(await _battery())) return true;
    _turn(Stage.saving);
    _later = Timer(const Duration(minutes: 1), _wake);
    return false;
  }

  Future<void> _make(Script s, Piece x, Voice v, String lang, {bool side = false, LongWork? long}) async {
    void stuck(String Function() why) => long == null ? _stuck(why) : long.failed(why);
    final round = _round, out = _path(s.item, v, lang, x.sentence.text), at = (x.section, x.sentence.from);
    final text = said(s.item, x.sentence.text).replaceAll(RegExp(r'[_*]+'), ' ').trim().replaceAll(RegExp(r'(?<![.!?…:;,])\s*\n\s*'), x.sentence.heading ? '. ' : ' ').replaceAll('\n', ' ');
    Clip clip;
    var took = 1, file = out;
    try {
      await File(out).parent.create(recursive: true);
      if (_count++ % 40 == 0) await tidy();
      if (v.made) {
        if (_engine != v.engine) {
          await speaker.free();
          _engine = v.engine;
        }
        await speaker.use((m) async {
          final from = now();
          await m.make(text, v.sid, out, lang: lang, at: at);
          took = max(1, now() - from);
        });
      } else {
        final from = now(), wav = '${out.substring(0, out.length - 5)}.sys';
        await SystemVoices.make(text, v.id, wav);
        file = await pressClip(wav, out, at: at);
        took = max(1, now() - from);
      }
      clip = _known[out] = await readClip(file);
      (_rates[v.engine] ??= _Rate((settings.raw('voiceSpeed.${_keyOf(v.engine)}') as num?)?.toDouble())).add(clip.ms, took);
      _failed = 0;
    } on Object catch (e) {
      if (_ended || s != _script && !side) return;
      debugPrint('speech: $e');
      if ('$e'.contains(diskFull) || e is FileSystemException && const {28, 112, 122}.contains(e.osError?.errorCode)) {
        return stuck(() => noRoom);
      }
      if (e is _Broken) return stuck(e.why);
      if ('$e'.contains('stopped')) return;
      // Once more, and then it is either the sentence or the voice.
      if (_failed++ == 0) return;
      if (!await _speaks(v)) return stuck(() => t('voice.silent'));
      _failed = 0;
      keepClip(out, Float32List(12000), 24000, at: at);
      clip = _known[out] = await readClip(out);
    }
    // The app closed meanwhile. The file is found again the next time.
    if (_ended) return;
    _note(v.engine);
    tally?.made(s.item.id, clip.path, clip.ms);
    made.insert(0, Made(++count, [for (final (a, b) in wordsOf(x.sentence.text)) x.sentence.text.substring(a, b)], clip.ms));
    if (made.length > 24) made.removeLast();
    if (round == _round && s == _script && identical(_next, x)) {
      final then = await s.from(x.section, x.index + 1);
      if (round == _round && identical(_next, x)) _add(x, clip, then);
    }
    _look();
    _told();
  }

  int _count = 0;

  /// Whether [v] can say something plain.
  Future<bool> _speaks(Voice v) async {
    final out = p.join(cache, v.made ? 'try.flac' : 'try.wav');
    try {
      await (v.made ? speaker.use((m) => m.make('Here we go.', v.sid, out)) : SystemVoices.make('Here we go.', v.id, out));
      return true;
    } on Object catch (e) {
      debugPrint('speech: ${v.id}: $e');
      return false;
    } finally {
      for (final f in [out, '$out.json']) {
        if (File(f).existsSync()) File(f).deleteSync();
      }
    }
  }

  /// Remembers a speed that turned out different, after a minute of speech.
  void _note(Engine e) {
    final r = _rates[e];
    if (r == null || r.seen < _minute) return;
    r.seen = 0;
    final v = r.rate ?? 1, had = (settings.raw('voiceSpeed.${_keyOf(e)}') as num?)?.toDouble();
    if (had == null || (v / had - 1).abs() > .1) settings.note('voiceSpeed.${_keyOf(e)}', double.parse(v.toStringAsFixed(2)));
  }

  void _stuck(String Function() why) {
    trouble = why;
    stage = Stage.stuck;
    _failed = 0;
    final e = _extra;
    _extra = null;
    e?.over.complete();
    _quiet();
    _told();
  }

  // Fitting

  final _fits = <Engine>{};

  /// Whose speed is being tried out now.
  Engine? get fitting => _trying ?? _fits.firstOrNull;
  Engine? _trying;

  /// From 0 to 1 while the voice is tried out.
  double fitted = 0;

  /// Times a voice that was just downloaded, before it is used.
  Future<void> fit(Engine e) {
    if (_trying == null) fitted = 0;
    _fits.add(e);
    _wake();
    return Work.run(() => tHere('voice.fitting'), (progress) async {
      void tell() => progress(fitted);
      addListener(tell);
      try {
        while (_fits.contains(e)) {
          await _step.future;
        }
      } finally {
        removeListener(tell);
      }
    }, about: e, onStop: (_) {
      _fits.remove(e);
      _told();
    });
  }

  /// About eight seconds of speech.
  static const _try = 'The rain had stopped before the morning came, and the whole street smelled of wet earth, warm bread and the smoke of the first fires.';

  Future<void> _fit(Engine e) async {
    final key = 'voiceSpeed.${_keyOf(e)}', out = p.join(cache, 'fit.flac'), all = threadsToTry();
    var best = 0.0, threads = NaturalSpeaker.someThreads;
    fitted = 0;
    _trying = e;
    _turn(Stage.fitting);
    try {
      await Directory(cache).create(recursive: true);
      await speaker.free();
      final rates = <int, double>{};
      for (final (i, n) in all.indexed) {
        if (!_fits.contains(e)) return;
        void at(double part) {
          fitted = (i + part) / all.length;
          _told();
        }

        final m = await _load(e, n);
        at(.35);
        try {
          await m.make('Here we go.', voicesOf(e).first.sid, out);
          at(.5);
          final from = now();
          await m.make(_try, voicesOf(e).first.sid, out);
          rates[n] = (await readClip(out)).ms / max(1, now() - from);
        } finally {
          await m.stop();
        }
        at(1);
      }
      (threads, best) = pickThreads(rates);
      _rates[e] = _Rate(best);
      settings
        ..note(key, double.parse(best.toStringAsFixed(2)))
        ..note('$key.threads', threads);
    } on Object catch (x) {
      debugPrint('fit ${e.name}: $x');
      settings.note('$key.threads', threads);
    } finally {
      _trying = null;
      _fits.remove(e);
      for (final f in [out, '$out.json']) {
        if (File(f).existsSync()) File(f).deleteSync();
      }
      _look();
      _told();
    }
  }

  // Getting more ready

  _Extra? _extra;

  /// How far "Get more ready" is, or null.
  ({double part, int ms, bool waits})? get more => _extra == null ? null : (part: (_extra!.done / _extra!.total).clamp(0, 1), ms: _extra!.done, waits: _extra!.waits);

  /// What this chapter, three hours and the whole book take from here on.
  List<Cost> costs() {
    final s = _script, x = _place, v = voice;
    if (s == null || x == null || v == null) return const [];
    final d = s.doc, here = s.global(x), rest = _restMs();
    final (es, eo) = d.chapters.isEmpty ? (d.sections - 1, d.lens.isEmpty ? 0 : d.lens.last) : d.endOf(_chapter);
    final chapter = max(_second, ((d.global(es, eo) - here) * _perLetter).round());
    Cost cost(More what, int ms) => (what: what, ms: ms, bytes: ms * bytesPerMs(v.engine), time: rate == null ? null : Duration(milliseconds: max(0, ms - readyMs) ~/ rate!));
    return [cost(More.chapter, min(chapter, rest)), if (rest > 180 * _minute) cost(More.hours, 180 * _minute), cost(More.book, rest)];
  }

  /// Measured over an hour of each.
  static int bytesPerMs(Engine e) => e == Engine.world ? 45 : 27;

  /// The room for kept speech that [c] needs, in megabytes, or null when it is more
  /// than there can be.
  int? roomFor(Cost c) => [250, 500, 1000, 2000].where((m) => m >= settings.speechRoom && c.bytes < m * 950000).firstOrNull;

  Future<void> getMore(More what) async {
    final s = _script, x = _place, v = voice, c = costs().where((c) => c.what == what).firstOrNull;
    if (s == null || x == null || v == null || c == null) return;
    final room = roomFor(c);
    if (room == null) return;
    if (room > settings.speechRoom) settings.set('speechRoom', room);
    _extra?.over.complete();
    final d = s.doc, last = _chapter + 1 >= d.chapters.length;
    final (es, eo) = last ? (0, 0) : d.endOf(_chapter);
    final e = _extra = _Extra(s..hold(), v, lang, x.section, x.index, until: what == More.chapter && !last ? d.global(es, eo) : 1 << 60, most: what == More.hours ? c.ms : null, total: max(1, c.ms));
    _halted = false;
    try {
      await Work.run(() => t('voice.work.more'), (progress) async {
        void tell() => progress(e.done / e.total, e.waits ? t('voice.work.charger') : t('voice.work.moreHow', {'done': _spoken(e.done), 'all': _spoken(e.total)}));
        addListener(tell);
        _wake();
        try {
          await e.over.future;
        } finally {
          removeListener(tell);
        }
      }, about: e.script.item, onStop: (_) => stopMore());
    } finally {
      await s.drop();
      notifyListeners();
    }
  }

  void stopMore() {
    final e = _extra;
    _extra = null;
    if (e != null && !e.over.isCompleted) e.over.complete();
    _told();
  }

  /// The next sentence of [e] that isn't there. Null when it is done.
  Future<Piece?> _missing(_Extra e) async {
    while (e == _extra) {
      final x = await e.script.from(e.section, e.index);
      if (x == null || e.script.global(x) >= e.until || e.done >= (e.most ?? 1 << 60)) {
        stopMore();
        return null;
      }
      final clip = await _find(x.sentence.text, by: e.voice, of: e.lang, from: e.script.item);
      if (clip == null) return x;
      e
        ..section = x.section
        ..index = x.index + 1
        ..done += clip.ms;
    }
    return null;
  }

  // The space it takes

  /// Keeps to the space the reader gave it. What lies ahead of the reader stays.
  Future<void> tidy() async {
    final places = <String, List<int>>{};
    for (final i in lib.everything) {
      if (i.place case {'s': final int s, 'o': final int o}) places[i.id] = [s, o];
      if (i.place case {'page': final int s}) places[i.id] = [s, i.place!['o'] as int? ?? 0];
    }
    if (_place case final x?) places[item!.id] = [x.section, x.sentence.from];
    final keep = {for (final (_, c) in _line) c.path}, room = settings.speechRoom << 20, dir = cache, now = {?item?.id, ?_extra?.script.item.id}, own = {...?long?.keeps, for (final i in lib.everything) if (i.extra['sounds'] != null) i.id};
    try {
      final gone = await _tidied(dir, room, places, now, keep, own);
      _known.removeWhere((_, c) => gone.contains(c.path));
      if (gone.isNotEmpty) tally?.gone(gone);
    } on FileSystemException catch (e) {
      debugPrint('speech: $e');
    }
  }

  static Future<Set<String>> _tidied(String dir, int room, Map<String, List<int>> places, Set<String> now, Set<String> keep, Set<String> own) => Isolate.run(() => tidySpeech(dir, room, places: places, now: now, keep: keep, own: own));

  /// Deletes the speech that was made, apart from the sentence at the playhead, and
  /// makes what comes next again.
  Future<void> clear() async {
    final keep = _line.firstOrNull?.$2.path, d = Directory(cache);
    // The player must not go on into a file that is gone.
    _clearing = true;
    notifyListeners();
    _known.clear();
    if (d.existsSync()) {
      await for (final f in d.list(recursive: true)) {
        if (f is! File || keep != null && f.path.startsWith(keep)) continue;
        try {
          await f.delete();
        } on FileSystemException catch (e) {
          debugPrint('speech: $e');
        }
      }
    }
    _clearing = false;
    tally?.cleared(keep: keep == null ? null : p.basenameWithoutExtension(keep));
    if (_script != null) lost();
  }

  /// Forgets what one voice made for [i], after its files were deleted.
  void without(Item i, Set<String> gone) {
    _known.removeWhere((_, c) => gone.contains(c.path));
    if (item?.id == i.id && _line.any((x) => gone.contains(x.$2.path))) lost();
  }

  /// Gives the memory of the voice back, unless somebody waits for it. Long work goes on after a minute.
  Future<void> relax() async {
    if (_needed || _playing) return;
    _halted = _resting = true;
    _later?.cancel();
    _rested?.cancel();
    _rested = Timer(const Duration(minutes: 1), wake);
    while (_running) {
      await _step.future.timeout(const Duration(milliseconds: 50), onTimeout: () {});
    }
    await speaker.relax();
  }

  Timer? _rested;

  bool _ended = false;

  Future<void> shutDown() async {
    _resting = _ended = true;
    _rested?.cancel();
    settings.removeListener(_changed);
    if (_loading case final key?) settings.note(key, null);
    _loading = null;
    halt();
    _fits.clear();
    _later?.cancel();
    await close(anyway: true);
    await speaker.free().timeout(const Duration(seconds: 2), onTimeout: () {});
  }
}

class _Broken implements Exception {
  _Broken(this.why);
  final String Function() why;
  @override
  String toString() => why();
}

/// A speed that follows the last half minute or so.
class _Rate {
  _Rate(double? first) : _ms = first == null ? 0 : first * 8000, _took = first == null ? 0 : 8000;
  double _ms, _took;

  /// Milliseconds of speech since it was last written down.
  int seen = 0;
  /// The first sentence says little, since the model is still waking up.
  double? get rate => _took == 0 || _ms < 6000 ? null : _ms / _took;
  void add(int ms, int took) {
    seen += ms;
    final keep = exp(-took / 20000);
    _ms = _ms * keep + ms;
    _took = _took * keep + took;
  }
}

/// How many threads are worth trying here.
List<int> threadsToTry() {
  final speeds = <int>[];
  for (var i = 0; i < Platform.numberOfProcessors; i++) {
    try {
      speeds.add(int.parse(File('/sys/devices/system/cpu/cpu$i/cpufreq/cpuinfo_max_freq').readAsStringSync().trim()));
    } on Object {
      break;
    }
  }
  return ({2, 4, fastCores(speeds)}.map((n) => min(n, min(8, Platform.numberOfProcessors))).where((n) => n > 0).toSet().toList())..sort();
}

/// Most phones have a few fast cores beside slow ones. Those that are not in the
/// slowest group count, or all when they are the same.
int fastCores(List<int> speeds) {
  if (speeds.isEmpty) return 0;
  final least = speeds.reduce(min), quick = speeds.where((s) => s > least * 1.05).length;
  return quick == 0 ? speeds.length : quick;
}

/// The fastest, but fewer threads when that costs less than 8 %.
(int, double) pickThreads(Map<int, double> rates) {
  final best = rates.values.reduce(max), n = (rates.keys.toList()..sort()).firstWhere((n) => rates[n]! >= best * .92);
  return (n, rates[n]!);
}

/// Deletes the oldest speech until the rest fits into [room] bytes, first the WAVs
/// of older versions, then what other books have, then what was heard already.
/// Speech ahead of the reader in the books that are open [now] always stays.
/// Books that were converted on purpose, [own], have room of their own.
/// Returns the files that went.
Set<String> tidySpeech(String cache, int room, {Map<String, List<int>> places = const {}, Set<String> now = const {}, Set<String> keep = const {}, Set<String> own = const {}}) {
  final all = <(String path, int size, int age, int rank)>[], gone = <String>{};
  var sum = 0;
  final dir = Directory(cache);
  if (!dir.existsSync()) return gone;
  final files = [for (final f in dir.listSync(recursive: true)) if (f is File) f.path], there = files.toSet();
  for (final path in files) {
    if (own.contains(p.basename(p.dirname(path)))) continue;
    final stat = FileStat.statSync(path);
    sum += stat.size;
    if (path.endsWith('.json') || path.endsWith('.words') || keep.contains(path)) continue;
    final book = p.basename(p.dirname(path));
    var rank = path.endsWith('.flac') ? 1 : 0;
    if (rank == 1 && now.contains(book)) {
      final at = there.contains('$path.json') ? RegExp(r'"at":\[(\d+),(\d+)\]').firstMatch(File('$path.json').readAsStringSync()) : null, here = places[book];
      if (at != null && here != null) {
        final s = int.parse(at[1]!), o = int.parse(at[2]!);
        rank = s > here[0] || s == here[0] && o >= here[1] ? 3 : 2;
      }
    }
    if (rank < 3) all.add((path, stat.size, stat.modified.millisecondsSinceEpoch, rank));
  }
  if (sum <= room) return gone;
  all.sort((a, b) => a.$4 != b.$4 ? a.$4 - b.$4 : a.$3 - b.$3);
  for (final (path, size, _, _) in all) {
    if (sum <= room) break;
    sum -= size;
    gone.add(path);
    for (final f in [path, '$path.json', '$path.words']) {
      final file = File(f);
      if (!there.contains(f)) continue;
      if (f != path) sum -= file.lengthSync();
      file.deleteSync();
    }
  }
  return gone;
}

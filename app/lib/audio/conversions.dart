import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/fmt.dart';
import '../data/lang.dart';
import '../data/library.dart';
import '../data/models.dart';
import '../data/settings.dart';
import '../platform/battery.dart';
import '../platform/work.dart';
import 'speech.dart';
import 'tally.dart';
import 'voices.dart';

/// Why the list rests, though there is something to do.
enum Rest { charger, battery, heat, night, listening, late }

/// A whole book that is made with one voice.
class Conversion {
  Conversion(this.item, this.voice, this.lang, {this.paused = false, this.done = false, this.mate});
  final Item item;
  final Voice voice;
  final String lang;
  bool paused, done;

  /// The paired device that makes a part of it.
  String? mate;
  String Function()? trouble;
  bool get waits => !paused && !done;
}

/// Picks what this device makes when two of them share a book.
abstract interface class Share {
  /// The sentence to make next, or null when the rest is being made elsewhere.
  int? pick(Conversion c, Lines lines, int from);

  /// Whether another device is at [c] too, so that this one may still get something.
  bool shared(Conversion c);

  /// The sentence with this name is ready here.
  void made(String item, String name);
}

/// The books that are converted to sound one after the other, whatever happens to the app meanwhile. What the reader
/// listens to right now always goes first, and every sentence that is made stays.
class Conversions extends ChangeNotifier implements LongWork {
  Conversions(this.lib, this.settings, this.speech, this.tally, {required this.voice, Future<Charge?> Function()? battery, Future<bool> Function()? hot})
      : _battery = battery ?? Battery.now,
        _hot = hot ?? Battery.hot {
    speech
      ..long = this
      ..tally = tally;
    tally.onMade = (item, name) => share?.made(item, name);
    lib.addListener(_books);
    settings.addListener(wake);
    tally.addListener(notifyListeners);
  }

  final Library lib;
  final Settings settings;
  final Speech speech;
  final Tally tally;

  /// The voice with this id, or null when it isn't on the device.
  final Future<Voice?> Function(String id) voice;
  final Future<Charge?> Function() _battery;
  final Future<bool> Function() _hot;
  Share? share;

  final list = <Conversion>[];
  Rest? rest;
  bool _late = false, _closed = false;

  /// The one that is worked on, or will be next.
  Conversion? get now => list.where((c) => c.waits).firstOrNull;
  Conversion? of(Item i, [String? voice]) => list.where((c) => c.item.id == i.id && (voice == null || c.voice.id == voice)).firstOrNull;
  Count? countOf(Conversion c) => tally.of(c.item).where((x) => x.voice == c.voice.id && x.lang == spokenBy(c.voice.engine, c.lang)).firstOrNull;

  @override
  bool get busy => _script != null || now != null;

  @override
  Set<String> get keeps => {for (final c in list) c.item.id};

  /// Goes on with what the last run of the app left.
  Future<void> open() async {
    for (final r in lib.store.conversions()) {
      final item = lib[r['item']! as String], id = r['voice']! as String;
      if (item == null) continue;
      final here = await voice(id), v = here ?? madeVoices.where((v) => v.id == id).firstOrNull;
      if (v == null || of(item, id) != null) continue;
      final c = Conversion(item, v, r['lang']! as String, paused: r['paused'] == 1, done: r['done'] == 1, mate: r['mate'] as String?);
      if (here == null && c.waits) {
        c
          ..paused = true
          ..trouble = () => t('convert.noVoice');
      }
      list.add(c);
    }
    notifyListeners();
    wake();
  }

  void saved() => _save();
  void _save() {
    lib.store.setConversions([
      for (final (i, c) in list.indexed) {'item': c.item.id, 'voice': c.voice.id, 'lang': c.lang, 'pos': i, 'paused': c.paused ? 1 : 0, 'done': c.done ? 1 : 0, 'mate': c.mate},
    ]);
    _tellPhone();
    notifyListeners();
  }

  /// After the phone was restarted only a notification can ask for the app.
  void _tellPhone() => unawaited(Work.later(now == null ? null : (title: _label(), text: t('convert.later'))));

  /// Nothing about the books shows while the app has a lock.
  String _label() => now == null || settings.pinHash != null ? t('convert.title') : t('convert.work', {'book': now!.item.title});

  /// About how many bytes the sound of [i] takes.
  static int bytesFor(Item i, Engine e) => (((i.extra['lens'] as List?)?.cast<int>().fold<int>(0, (a, b) => a + b) ?? i.units * 1800) * 68) * Speech.bytesPerMs(e);

  Conversion add(Item item, Voice voice, String lang, {String? mate}) {
    var c = of(item, voice.id);
    if (c == null) {
      list.add(c = Conversion(item, voice, lang, mate: mate));
    } else {
      c
        ..paused = false
        ..done = false
        ..trouble = null
        ..mate = mate ?? c.mate;
    }
    _save();
    wake();
    return c;
  }

  void pause(Conversion c, bool on) {
    c
      ..paused = on
      ..trouble = null;
    _save();
    wake();
  }

  void pauseAll() {
    for (final c in list.where((c) => c.waits)) {
      c.paused = true;
    }
    _save();
    wake();
  }

  void remove(Conversion c) {
    list.remove(c);
    if (_script?.item.id == c.item.id) _shut();
    _save();
    wake();
  }

  void move(int from, int to) {
    list.insert(to, list.removeAt(from));
    _save();
    wake();
  }

  /// Deletes what [count] has made, and takes it from the list.
  Future<void> erase(Item i, Count count) async {
    if (of(i, count.voice) case final c?) remove(c);
    speech.without(i, await tally.remove(i, count));
  }

  void _books() {
    final gone = list.where((c) => lib[c.item.id] == null).toList();
    if (gone.isNotEmpty && gone.any((c) => !lib.going.contains(c.item.id))) gone.where((c) => !lib.going.contains(c.item.id)).forEach(remove);
  }

  /// The reader is back, or something changed that it waited for.
  void wake({bool back = false}) {
    if (_closed) return;
    if (back) _late = false;
    _later?.cancel();
    _hold();
    if (now != null) speech.wake();
  }

  Timer? _later;
  Script? _script;
  Conversion? _at;

  void _shut() {
    final s = _script;
    _script = null;
    _at = null;
    if (s != null) unawaited(s.drop());
  }

  static bool isNight(DateTime d) => d.hour >= 22 || d.hour < 7;

  Future<Rest?> _resting(Conversion c) async {
    if (_late) return Rest.late;
    // Two voice models would throw each other out with every sentence.
    if (speech.playing && speech.voice != null && speech.voice!.engine != c.voice.engine) return Rest.listening;
    if (settings.convertNight && !isNight(clock())) return Rest.night;
    final b = await _battery();
    if (settings.convertCharging && b != null && !b.charging) return Rest.charger;
    if (Battery.low(b)) return Rest.battery;
    return settings.convertCool && await _hot() ? Rest.heat : null;
  }

  /// Whether this device may make speech now, for itself or for another one.
  Future<bool> able(Conversion c) async => await _resting(c) == null;

  @override
  Future<({Script script, Piece piece, Voice voice, String lang})?> next() async {
    while (!_closed) {
      final c = now;
      if (c == null || lib[c.item.id] == null) {
        _shut();
        _say(null);
        return null;
      }
      // What is left may have come from another device while this one rests.
      final why = countOf(c)?.whole ?? false ? null : await _resting(c);
      if (c != now) continue;
      _say(why);
      if (why != null) return _wait(const Duration(minutes: 1));
      try {
        if (_at != c || _script == null) {
          _shut();
          final s = (await Script.open(lib, c.item))..hold();
          _script = s;
          _at = c;
        }
        final l = await tally.lines(c.item, c.voice, c.lang);
        if (c != now || _at != c) continue;
        if (l == null || l.all.isEmpty) {
          failed(() => t('convert.noWords'));
          continue;
        }
        final i = l.count.whole ? null : share != null && c.mate != null ? share!.pick(c, l, start(c, l)) : missing(l, start(c, l));
        if (i == null) {
          if (!l.count.whole) return _wait(const Duration(seconds: 5));
          c.done = true;
          tally.flush();
          _shut();
          _save();
          _hold();
          continue;
        }
        final x = l.all[i], s = await _script!.list(x.section);
        if (c != now || _at != c) continue;
        return (script: _script!, piece: Piece(x.section, x.index, s[x.index], s), voice: c.voice, lang: spokenBy(c.voice.engine, c.lang));
      } on Object catch (e) {
        debugPrint('convert ${c.item.id}: $e');
        failed(() => t('convert.wontOpen'));
      }
    }
    return null;
  }

  Null _wait(Duration d) {
    _later?.cancel();
    _later = Timer(d, speech.wake);
  }

  /// The sentence the reader is at, because what comes next is heard first.
  int start(Conversion c, Lines l) {
    final (s, o) = switch (c.item.place) {
      {'s': final int s, 'o': final int o} => (s, o),
      {'page': final int p} => (p, 0),
      _ => (0, 0),
    };
    if (c.item.finished) return 0;
    final i = l.all.indexWhere((x) => x.section > s || x.section == s && x.from >= o);
    return i < 0 ? 0 : i;
  }

  /// The first sentence from [from] on that isn't there, and then those before it.
  static int? missing(Lines l, int from) {
    for (var k = 0; k < l.all.length; k++) {
      final i = (from + k) % l.all.length;
      if (!l.has(i)) return i;
    }
    return null;
  }

  void _say(Rest? why) {
    if (rest == why) return;
    rest = why;
    _hold();
    notifyListeners();
  }

  @override
  void failed(String Function() why) {
    final c = now;
    if (c == null) return;
    c
      ..trouble = why
      ..paused = true;
    _shut();
    _save();
    _hold();
  }

  /// How long the rest of [c] takes here, when that can be told.
  Duration? left(Conversion c) {
    final n = countOf(c), rate = speech.rateOf(c.voice.engine), about = n?.about;
    return about == null || rate == null || rate <= 0 ? null : Duration(milliseconds: (about - n!.ms) ~/ rate);
  }

  /// "1,240 of 5,300 sentences", and why it rests.
  String line(Conversion c) {
    final n = countOf(c), why = rest;
    return [
      if (n != null) t('convert.sentences', {'done': whole(n.ready), 'all': whole(n.all)}) else t('convert.counting'),
      if (c == now && why != null) restLine(why) else if (c == now) if (left(c) case final d?) t('convert.left', {'time': span(d.inSeconds)}),
    ].join(' · ');
  }

  static String restLine(Rest r) => t('convert.rest.${r.name}');

  // Android lets the app work while this is there.

  Completer<void>? _held;
  void _hold() {
    // With a low battery nothing is worth keeping the phone awake for.
    final c = now, on = c != null && !_late && (rest != Rest.battery || (share?.shared(c) ?? false));
    if (!on) {
      _held?.complete();
      _held = null;
      return;
    }
    if (_held != null) return;
    final over = _held = Completer<void>();
    unawaited(Work.run(_label, (progress) async {
      void tell() {
        final c = now;
        if (c == null) return;
        final more = list.where((x) => x.waits).length - 1;
        progress(countOf(c)?.part ?? 0, [line(c), if (more > 0) t('convert.more', {'n': more})].join(' · '));
      }

      tell();
      addListener(tell);
      try {
        await over.future;
      } finally {
        removeListener(tell);
      }
    }, about: this, again: true, pauses: true, onStop: (late) {
      if (_held == over) _held = null;
      if (!over.isCompleted) over.complete();
      if (!late) return pauseAll();
      _late = true;
      _say(Rest.late);
    }));
  }

  Future<void> close() async {
    _closed = true;
    _later?.cancel();
    speech.long = null;
    lib.removeListener(_books);
    settings.removeListener(wake);
    tally
      ..removeListener(notifyListeners)
      ..flush();
    _held?.complete();
    _held = null;
    _shut();
  }
}

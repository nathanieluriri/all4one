import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../data/library.dart';
import '../data/models.dart';
import 'language.dart';
import 'say_like.dart';
import 'speech.dart';
import 'voice_choice.dart' show languageOf;
import 'voices.dart';

/// One sentence of a book: where it is, and how the file with its sound is called.
class Line {
  const Line(this.section, this.index, this.from, this.name);
  final int section, index, from;
  final String name;
}

/// The language a voice really speaks when a book is in [lang]. Quick and Natural only know English, and Worldwide makes
/// no sound at all in a language it doesn't know.
String spokenBy(Engine e, String lang) => e == Engine.quick || e == Engine.natural || e == Engine.world && !worldLanguages.contains(lang) ? 'en' : lang;

/// How the file of a sentence is called, without its ending. Everybody who makes speech has to agree on this.
String clipName(String voice, String lang, String said) => sha1.convert('$voice${lang == 'en' ? '' : '.$lang'}|$said'.codeUnits).toString().substring(0, 20);

/// How much of a book one voice has made.
class Count {
  Count(this.item, this.voice, this.lang, this.rules, this.all, this.ready, this.ms, this.bytes, this.parts);
  final String item, voice, lang;

  /// What the names of the files depend on, besides the words of the book.
  final String rules;
  int all, ready, ms, bytes;

  /// For each chapter, how many sentences it has and how many are ready.
  final List<(int all, int ready)> parts;

  bool get whole => all > 0 && ready >= all;
  double get part => all == 0 ? 0 : ready / all;

  /// About how long the whole book is with this voice. Null while nothing says so.
  int? get about => ready == 0 ? null : whole ? ms : ms * all ~/ ready;

  static Count fromRow(Map<String, Object?> r) => Count(
        r['item']! as String, r['voice']! as String, r['lang']! as String, r['rules']! as String, r['total']! as int, r['ready']! as int, r['ms']! as int, r['bytes']! as int, //
        [for (final x in jsonDecode(r['parts']! as String) as List) ((x as List)[0] as int, x[1] as int)],
      );

  Map<String, Object?> toRow() => {
        'item': item, 'voice': voice, 'lang': lang, 'rules': rules, 'total': all, 'ready': ready, 'ms': ms, 'bytes': bytes, //
        'parts': jsonEncode([for (final (a, r) in parts) [a, r]]),
      };
}

/// A voice of a book, sentence by sentence.
class Lines {
  Lines(this.count, this.all, this.chapterOf, this.made) : where = {} {
    for (final (i, l) in all.indexed) {
      (where[l.name] ??= []).add(i);
    }
  }
  final Count count;
  final List<Line> all;
  final List<int> chapterOf;

  /// The files that are there, with their length and size. Two sentences with the same words share one.
  final Map<String, (int ms, int bytes)> made;
  final Map<String, List<int>> where;

  bool has(int i) => made.containsKey(all[i].name);

  bool _put(String name, int ms, int bytes) {
    final at = where[name];
    if (at == null || made.containsKey(name)) return false;
    made[name] = (ms, bytes);
    _sum(name, 1);
    return true;
  }

  bool _drop(String name) {
    if (!where.containsKey(name) || !made.containsKey(name)) return false;
    _sum(name, -1);
    made.remove(name);
    return true;
  }

  void _sum(String name, int sign) {
    final (ms, bytes) = made[name]!;
    final at = where[name]!;
    count
      ..ready += sign * at.length
      ..ms += sign * ms * at.length
      ..bytes += sign * bytes;
    for (final i in at) {
      final c = chapterOf[i];
      if (c < 0 || c >= count.parts.length) continue;
      final (a, r) = count.parts[c];
      count.parts[c] = (a, r + sign);
    }
  }
}

/// Knows for every voice how much of a book is ready. The sums are in the database, so that a page shows them at once,
/// and every file that comes or goes is counted as it does.
class Tally extends ChangeNotifier {
  Tally(this.lib, this.cache);
  final Library lib;
  final String cache;
  final _open = <String, Lines>{}, _busy = <String, Future<void>>{};
  final _rows = <String, List<Count>>{};
  void Function(String item, String name)? onMade;
  static String _key(String item, String voice, String lang) => '$item|$voice|$lang';

  /// What is known about [i] already, the voice with the most first.
  List<Count> of(Item i) => _rows[i.id] ??= [for (final r in lib.store.spoken(i.id)) Count.fromRow(r)]..sort((a, b) => b.ready - a.ready);
  bool counting(Item i) => _busy.containsKey(i.id);

  /// Whether a voice has ever made anything for [i].
  bool any(Item i) => of(i).any((c) => c.ready > 0) || Directory(p.join(cache, i.id)).existsSync();

  static String rulesOf(Library lib, Item i) {
    final ways = SayLike(lib.settings).of(i), keys = ways.keys.toList()..sort();
    return sha1.convert(utf8.encode(jsonEncode([1, i.hash, languageCode(i.language) ?? i.extra['guessed'], for (final k in keys) [k, ways[k]]]))).toString().substring(0, 16);
  }

  /// Counts [i] again, for [voice] too when that has nothing yet. Reading a whole book takes a while, so it is done once.
  Future<void> count(Item i, {Voice? voice, String lang = 'en'}) async {
    // A page may ask while it is being built, and can't be told of a change then.
    await null;
    while (_busy[i.id] != null) {
      await _busy[i.id];
    }
    final rules = rulesOf(lib, i), want = voice == null ? null : (voice.id, spokenBy(voice.engine, lang));
    final had = of(i), stale = had.isEmpty || had.any((c) => c.rules != rules) || want != null && !had.any((c) => (c.voice, c.lang) == want);
    final job = stale ? _read(i, want) : _look(i, had);
    _busy[i.id] = job;
    notifyListeners();
    try {
      await job;
    } on Object catch (e) {
      debugPrint('tally ${i.id}: $e');
    } finally {
      _busy.remove(i.id)?.ignore();
      notifyListeners();
    }
  }

  /// All sentences of [i] with the files there are for [voice].
  Future<Lines?> lines(Item i, Voice voice, String lang) async {
    final l = spokenBy(voice.engine, lang), key = _key(i.id, voice.id, l);
    if (_open[key] case final x? when x.count.rules == rulesOf(lib, i)) return x;
    await count(i, voice: voice, lang: lang);
    return _open[key];
  }

  Future<void> _read(Item i, (String, String)? want) async {
    final s = (await Script.open(lib, i))..hold();
    final texts = <(int, int, int, String)>[], starts = <int>[];
    try {
      final ways = SayLike(lib.settings).of(i), d = s.doc;
      if (languageCode(i.language) == null && i.extra['guessed'] == null) {
        await languageOf(i, d);
        lib.store.putItem(i);
      }
      final rules = rulesOf(lib, i);
      for (var n = 0; n < d.sections; n++) {
        for (final (k, x) in (await s.list(n)).indexed) {
          texts.add((n, k, x.from, SayLike.apply(x.text, ways)));
        }
        // Somebody may be scrolling.
        await Future<void>.delayed(Duration.zero);
      }
      starts.addAll([for (final c in d.chapters) d.global(c.a, c.b)]);
      final at = [for (final (n, _, from, _) in texts) d.global(n, from)], book = languageCode(i.language) ?? i.extra['guessed'] as String? ?? 'en';
      final tries = {?want, for (final v in madeVoices) (v.id, spokenBy(v.engine, book)), for (final c in of(i)) (c.voice, c.lang)};
      _take(i, rules, await _sorted(p.join(cache, i.id), texts, at, starts, tries, want));
    } finally {
      await s.drop();
    }
  }

  static Future<List<Lines>> _sorted(String dir, List<(int, int, int, String)> texts, List<int> at, List<int> starts, Set<(String, String)> tries, (String, String)? want) => Isolate.run(() {
        final files = _files(dir), chapter = <int>[];
        var c = -1;
        for (final g in at) {
          while (c + 1 < starts.length && starts[c + 1] <= g) {
            c++;
          }
          chapter.add(max(0, c));
        }
        return [
          for (final (voice, lang) in tries)
            if (files.isNotEmpty || (voice, lang) == want)
              () {
                final all = [for (final (s, k, from, said) in texts) Line(s, k, from, clipName(voice, lang, said))];
                return all.any((l) => files.containsKey(l.name)) || (voice, lang) == want ? _lines('', voice, lang, '', all, chapter, max(1, starts.length), files) : null;
              }()
        ].nonNulls.toList();
      });

  static Lines _lines(String item, String voice, String lang, String rules, List<Line> all, List<int> chapter, int chapters, Map<String, (int, int)> files) {
    final parts = List.filled(chapters, (0, 0), growable: true);
    for (final c in chapter) {
      parts[c] = (parts[c].$1 + 1, parts[c].$2);
    }
    final out = Lines(Count(item, voice, lang, rules, all.length, 0, 0, 0, parts), all, chapter, {});
    for (final name in out.where.keys) {
      if (files[name] case (final ms, final bytes)) out._put(name, ms, bytes);
    }
    return out;
  }

  /// What lies in the folder of a book: the name of each sound without its ending, its length and its size.
  static Map<String, (int, int)> _files(String dir) {
    final out = <String, (int, int)>{}, d = Directory(dir);
    if (!d.existsSync()) return out;
    for (final f in d.listSync()) {
      if (f is! File) continue;
      final end = p.extension(f.path);
      if (end != '.flac' && end != '.wav') continue;
      final size = f.lengthSync();
      if (size == 0) continue;
      var ms = end == '.wav' ? max(0, size - 44) ~/ 48 : 0;
      if (end == '.flac') {
        final more = File('${f.path}.json');
        if (!more.existsSync()) continue;
        ms = int.tryParse(RegExp(r'"ms":(\d+)').firstMatch(more.readAsStringSync())?[1] ?? '') ?? 0;
      }
      out[p.basenameWithoutExtension(f.path)] = (ms, size);
    }
    return out;
  }

  void _take(Item i, String rules, List<Lines> found) {
    _open.removeWhere((k, _) => k.startsWith('${i.id}|'));
    final rows = <Count>[];
    lib.store.write(() {
      lib.store.dropSpoken(i.id);
      for (final l in found) {
        final c = l.count, mine = Count(i.id, c.voice, c.lang, rules, c.all, c.ready, c.ms, c.bytes, c.parts);
        _open[_key(i.id, c.voice, c.lang)] = Lines(mine, l.all, l.chapterOf, l.made);
        rows.add(mine);
        lib.store.putSpoken(mine.toRow(), _pack(l));
      }
    });
    _rows[i.id] = rows..sort((a, b) => b.ready - a.ready);
  }

  static String _pack(Lines l) => [for (final (n, x) in l.all.indexed) '${x.section} ${x.index} ${x.from} ${l.chapterOf[n]} ${x.name}'].join('\n');

  /// Nothing about the book has changed, so only the folder is looked at.
  Future<void> _look(Item i, List<Count> had) async {
    final packed = [for (final c in had) lib.store.spokenLines(i.id, c.voice, c.lang) ?? ''];
    _take(i, had.first.rules, await _again(p.join(cache, i.id), packed, [for (final c in had) (c.voice, c.lang, c.parts.length)]));
  }

  static Future<List<Lines>> _again(String dir, List<String> packed, List<(String, String, int)> had) => Isolate.run(() {
        final files = _files(dir);
        return [
          for (final (n, (voice, lang, chapters)) in had.indexed)
            () {
              final all = <Line>[], chapter = <int>[];
              for (final row in packed[n].split('\n')) {
                final x = row.split(' ');
                if (x.length != 5) continue;
                all.add(Line(int.parse(x[0]), int.parse(x[1]), int.parse(x[2]), x[4]));
                chapter.add(int.parse(x[3]));
              }
              return _lines('', voice, lang, '', all, chapter, chapters, files);
            }(),
        ];
      });

  Timer? _later;
  bool _closed = false;
  final _changed = <Count>{};
  void _write(Count c) {
    if (_closed) return;
    _changed.add(c);
    _later ??= Timer(const Duration(seconds: 2), flush);
    notifyListeners();
  }

  /// Nothing can be written down after this. What is made then is found in the folder the next time.
  void end() {
    flush();
    _closed = true;
  }

  /// Writes down what changed lately.
  void flush() {
    _later?.cancel();
    _later = null;
    if (_changed.isEmpty) return;
    lib.store.write(() {
      for (final c in _changed) {
        lib.store.putSpoken(c.toRow());
      }
    });
    _changed.clear();
  }

  /// A file was made.
  void made(String item, String path, int ms) {
    final name = p.basenameWithoutExtension(path);
    for (final e in _open.entries) {
      if (e.value.count.item != item || !e.value.where.containsKey(name)) continue;
      var size = 0;
      try {
        size = File(path).lengthSync();
      } on FileSystemException {
        return;
      }
      if (!e.value._put(name, ms, size)) return;
      _write(e.value.count);
      return onMade?.call(item, name);
    }
  }

  /// Files went, to make room or because somebody said so.
  void gone(Iterable<String> paths) {
    final by = <String, Set<String>>{};
    for (final x in paths) {
      (by[p.basename(p.dirname(x))] ??= {}).add(p.basenameWithoutExtension(x));
    }
    for (final e in by.entries) {
      for (final l in _open.values.where((l) => l.count.item == e.key)) {
        var any = false;
        for (final n in e.value) {
          any |= l._drop(n);
        }
        if (any) _write(l.count);
      }
      // A book that nobody looks at is counted when somebody does.
      if (_open.values.every((l) => l.count.item != e.key) && lib[e.key] != null) unawaited(count(lib[e.key]!));
    }
  }

  /// All kept speech went, apart from what [keep] says.
  void cleared({String? keep}) {
    for (final l in _open.values) {
      l.made.keys.toList().where((n) => n != keep).forEach(l._drop);
    }
    _open.clear();
    _rows.clear();
    _changed.clear();
    lib.store.emptySpoken();
    notifyListeners();
  }

  /// Deletes what one voice has made for [i], and gives the paths that went.
  Future<Set<String>> remove(Item i, Count c) async {
    final l = _open[_key(i.id, c.voice, c.lang)], names = l != null ? l.made.keys.toSet() : {for (final row in (lib.store.spokenLines(i.id, c.voice, c.lang) ?? '').split('\n')) row.split(' ').last};
    final gone = await _deleted(p.join(cache, i.id), names);
    lib.store.dropSpoken(i.id, c.voice, c.lang);
    _open.remove(_key(i.id, c.voice, c.lang));
    _rows[i.id]?.remove(c);
    _changed.remove(c);
    notifyListeners();
    return gone;
  }

  static Future<Set<String>> _deleted(String dir, Set<String> names) => Isolate.run(() {
        final gone = <String>{};
        for (final n in names) {
          for (final end in const ['.flac', '.flac.json', '.wav', '.wav.words']) {
            final f = File(p.join(dir, '$n$end'));
            if (!f.existsSync()) continue;
            f.deleteSync();
            gone.add(f.path);
          }
        }
        return gone;
      });

  /// Lets go of the sentences of a book that nobody works on.
  void close(String item) => _open.removeWhere((_, l) => l.count.item == item);
}

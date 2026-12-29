import 'dart:math';

import '../data/library.dart';
import '../data/models.dart';
import '../data/pairing.dart';
import '../formats/book.dart';
import '../reader/document.dart';
import 'phrases.dart';

class SungWord {
  const SungWord(this.para, this.from, this.to, this.start, this.end);

  /// Which paragraph it is in, and where in its text.
  final int para, from, to;

  /// When it is said, in milliseconds from the start of the audiobook.
  final int start, end;
}

/// The words of one audio chapter with the time each one is spoken.
class Lyrics {
  Lyrics(this.paras, this.words, {required this.exact, required this.fromEbook});
  final List<String> paras;
  final List<SungWord> words;

  /// Whether times were measured from the sound, or worked out from the length
  /// of the text.
  final bool exact, fromEbook;

  late final List<Phrase> phrases = phrasesOf(this);
  late final String whole = paras.join('\n');

  /// The line being said at [ms]. It stays until the next one starts.
  int phraseAt(int ms) {
    var lo = 0, hi = phrases.length - 1;
    while (lo < hi) {
      final mid = (lo + hi + 1) ~/ 2;
      phrases[mid].start <= ms ? lo = mid : hi = mid - 1;
    }
    return max(0, lo);
  }

  int wordAt(int ms) {
    var lo = 0, hi = words.length - 1;
    while (lo < hi) {
      final mid = (lo + hi + 1) ~/ 2;
      words[mid].start <= ms ? lo = mid : hi = mid - 1;
    }
    return lo;
  }
}

final _token = RegExp(r'\S+');

/// Lyrics for audio chapter [n] from the linked ebook.
Future<Lyrics?> lyricsFromEbook(Pairing pair, Document doc, int n) async {
  final a = pair.audioChapters[n];
  final j = pair.chapterOf[n];
  int from, to;
  if (j != null) {
    from = pair.startOf(j);
    to = pair.endOf(j);
  } else {
    from = pair.textAt(a.a);
    to = pair.textAt(a.b);
  }
  final exact = loadAnchors(pair, n);
  if (pair.matchedRange(n) case (final a, final b)? when j == null) {
    from = a;
    to = b;
  }
  if (to - from < 20) return null;
  final paras = <String>[];
  final spots = <(int para, int from, int to, int global)>[];
  final (firstSection, _) = _split(pair, from);
  for (var s = firstSection; s < doc.sections && pair.globalOf(s, 0) < to; s++) {
    final d = await doc.doc(s);
    for (final b in d.blocks) {
      if (b.kind == BlockKind.image || b.kind == BlockKind.rule || b.text.trim().isEmpty) continue;
      final g = pair.globalOf(s, b.start);
      if (g + b.text.length <= from || g >= to) continue;
      final cut = max(0, from - g), end = min(b.text.length, to - g), text = b.text.substring(cut, end);
      if (text.trim().isEmpty) continue;
      for (final m in _token.allMatches(text)) {
        spots.add((paras.length, m.start, m.end, g + cut + m.start));
      }
      paras.add(text);
    }
  }
  if (spots.isEmpty) return null;
  final words = <SungWord>[];
  if (exact) {
    for (final (i, w) in spots.indexed) {
      final (s, o) = _split(pair, w.$4);
      final start = pair.msAt(s, o);
      final next = i + 1 < spots.length ? spots[i + 1].$4 : w.$4 + w.$3 - w.$2 + 1;
      final (s2, o2) = _split(pair, min(next, pair.total - 1));
      words.add(SungWord(w.$1, w.$2, w.$3, start, max(start + 40, pair.msAt(s2, o2))));
    }
  } else {
    // A little longer for each stop, as a reader pauses there.
    double weigh((int, int, int, int) w) {
      final t = paras[w.$1].substring(w.$2, w.$3);
      return 2 + t.length + (RegExp(r'[.!?;:][”"’]?$').hasMatch(t) ? 6 : t.endsWith(',') ? 3 : 0) + (w.$3 >= paras[w.$1].length ? 8 : 0);
    }

    final all = spots.fold(0.0, (x, w) => x + weigh(w));
    var at = a.a.toDouble();
    for (final w in spots) {
      final long = (a.b - a.a) * weigh(w) / all;
      words.add(SungWord(w.$1, w.$2, w.$3, at.round(), (at + long).round()));
      at += long;
    }
  }
  return Lyrics(paras, words, exact: exact, fromEbook: true);
}

(int, int) _split(Pairing p, int global) {
  var s = 0;
  while (s + 1 < p.lens.length && p.globalOf(s + 1, 0) <= global) {
    s++;
  }
  return (s, global - p.globalOf(s, 0));
}

/// Puts saved matching points into the pairing. Returns whether there are any.
bool loadAnchors(Pairing pair, int n) {
  final row = pair.lib.store.words(pair.audio.id, n);
  if (row == null || row.$1 != 'match') return false;
  final d = row.$2.cast<int>();
  if (d.length < 8) return false;
  pair.setAnchors(n, [for (var i = 0; i + 1 < d.length; i += 2) (d[i], d[i + 1])]);
  return true;
}

/// Lyrics made by the speech model, for audiobooks with no ebook.
Lyrics? lyricsFromSpeech(Library lib, Item audio, int n) {
  final row = lib.store.words(audio.id, n);
  if (row == null || !const {'heard', 'told'}.contains(row.$1) || row.$2.isEmpty) return null;
  final paras = <StringBuffer>[StringBuffer()];
  final words = <SungWord>[];
  var last = 0;
  for (var i = 0; i + 2 < row.$2.length; i += 3) {
    final text = row.$2[i]! as String, a = row.$2[i + 1]! as int, b = row.$2[i + 2]! as int;
    if (words.isNotEmpty && a - last > 1100 && paras.last.length > 160) paras.add(StringBuffer());
    if (paras.last.isNotEmpty) paras.last.write(' ');
    final from = paras.last.length;
    paras.last.write(text);
    words.add(SungWord(paras.length - 1, from, from + text.length, a, b));
    last = b;
  }
  return Lyrics([for (final p in paras) p.toString()], words, exact: true, fromEbook: false);
}

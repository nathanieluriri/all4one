import 'dart:math';

import '../formats/book.dart';

class Sentence {
  const Sentence(this.from, this.to, this.text, {this.heading = false, int? start, int? end}) : start = start ?? from, end = end ?? to;

  /// Offsets in the section. A long sentence is spoken in parts, and [start]
  /// and [end] are then those of the whole sentence.
  final int from, to, start, end;
  final String text;
  final bool heading;
}

const _short = {
  'mr', 'mrs', 'ms', 'dr', 'st', 'prof', 'sr', 'jr', 'vs', 'etc', 'vol', 'fig', 'gen', 'col', 'capt', 'lt', 'rev', 'hon', 'messrs', 'mme', 'mlle', 'esq', 'cf', 'viz', //
  'nr', 'hr', 'bzw', 'ca', 'vgl', 'abs', 'str', 'sra', 'srta', 'ud', 'uds', 'pág', 'sig', 'dott',
};

/// Languages that write "3." for "third".
const _nth = {'de', 'da', 'no', 'fi', 'et', 'lv', 'cs', 'sk', 'sl', 'hr', 'sr', 'hu', 'pl', 'tr'};

/// Signs that end a sentence before a space, and those that need none.
final _end = RegExp(r'''[.!?…؟\u037e]+["'”’“»«)\]]*(?:\s»)?(?=\s|$)|[。！？｡।॥۔።]+[」』）】〉》”’"')\]]*|\n''');
final _quoted = RegExp(r'''^[。！？｡].*[」』）】〉》”’"')\]]$'''), _fresh = RegExp(r'''^[\s「『（【〈《“‘"'(\[]''');

/// Where a long sentence can be cut: at its commas, or where a reader would take a breath.
final _comma = RegExp(r'[;:,—،؛][”"’]?\s|—|[、，；：][」』”’]?');
final _breath = RegExp(r'\s(?=(?:and|but|or|nor|which|who|whom|whose|that|when|where|while|because|until|than|as|if|to whom|in which|of which|for which)\s)');

/// Letters that take about three times as long to say, and the end of a word among them, as far as that can be seen.
final _slow = RegExp(r'[\u3040-\u30ff\u3400-\u9fff\uac00-\ud7af]'), _kana = RegExp(r'[\u3040-\u309f](?=[\u30a0-\u30ff\u3400-\u9fff])');
final _spoken = RegExp(r'[\p{L}\p{N}]', unicode: true), _sign = RegExp(r'[^\p{L}\p{N}\p{M}]', unicode: true), _space = RegExp(r'\s');
final _low = RegExp(r'^\p{Ll}', unicode: true), _high = RegExp(r'^\p{Lu}', unicode: true), _tail = RegExp(r'[\p{L}\p{N}]+$', unicode: true);

/// Splits a section into sentences, keeping where each one sits. [lang] is the code of its language, if that is known.
List<Sentence> sentencesOf(SectionDoc doc, [String? lang]) {
  final out = <Sentence>[];
  for (final b in doc.blocks) {
    if (b.text.trim().isEmpty || b.kind == BlockKind.image || b.kind == BlockKind.rule) continue;
    final t = b.text;
    if (b.kind == BlockKind.heading) {
      if (_spoken.hasMatch(t)) out.add(Sentence(b.start, b.end, t.trim(), heading: true));
      continue;
    }
    final k = _slow.allMatches(t).length * 3 > t.length ? 3 : 1;
    var from = 0;
    void cut(int to) {
      var a = from, z = to;
      while (a < z && t[a].trim().isEmpty) {
        a++;
      }
      while (z > a && t[z - 1].trim().isEmpty) {
        z--;
      }
      from = to;
      if (z <= a || !_spoken.hasMatch(t.substring(a, z))) return;
      // The voice starts sooner when a long sentence is cut at its commas.
      final start = b.start + a, end = b.start + z;
      int last(RegExp where, int within, {int before = 80, int after = 0}) {
        var at = -1;
        for (final m in where.allMatches(t.substring(a, min(z, a + within ~/ k)))) {
          if (m.end > before ~/ k && z - a - m.end > after ~/ k) at = m.end;
        }
        return at;
      }

      while (z - a > 190 ~/ k) {
        var at = last(_comma, 190, before: 50, after: 25);
        if (at < 0 && z - a <= 320 ~/ k) break;
        if (at < 0) at = last(_breath, 250, after: 40);
        if (at < 0) at = last(_space, 260);
        if (at < 0) at = last(k > 1 ? _kana : _sign, 260);
        // Better too long than in the middle of a word.
        if (at < 0) at = t.substring(a, z).indexOf(k > 1 ? _kana : _space, min(z - a, 260 ~/ k)) + 1;
        if (at <= 0) break;
        out.add(Sentence(b.start + a, b.start + a + at, t.substring(a, a + at).trim(), start: start, end: end));
        a += at;
        while (a < z && t[a].trim().isEmpty) {
          a++;
        }
      }
      if (a < z) out.add(Sentence(b.start + a, b.start + z, t.substring(a, z), start: start, end: end));
    }

    /// Whether the sentence goes on after the sign that [m] found.
    bool on(Match m) {
      final sign = m[0]!, after = t.substring(m.end), rest = after.trimLeft();
      if (sign == '\n' || rest.isEmpty) return false;
      // 「行く！」と言った
      if (_quoted.hasMatch(sign)) return !_fresh.hasMatch(after);
      if ('。！？｡।॥۔።'.contains(sign[0])) return false;
      if (_low.hasMatch(rest)) return true;
      if (sign != '.') return false;
      final before = t.substring(from, m.start), word = _tail.firstMatch(before)?[0] ?? '', digits = int.tryParse(word) != null;
      if (_short.contains(word.toLowerCase()) || word.length == 1 && word != 'I' && !digits) return true;
      if (word.toLowerCase() == 'no' && RegExp(r'^\d').hasMatch(rest)) return true;
      return _nth.contains(lang) && (digits && word.length < 3 || RegExp(r'^[IVX]{2,}$').hasMatch(word)) && _high.hasMatch(rest) && before.trim().length > word.length;
    }

    for (final m in _end.allMatches(t)) {
      if (!on(m)) cut(m.end);
    }
    cut(t.length);
  }
  return out;
}

class Spoken {
  const Spoken(this.from, this.to, this.start, this.end);

  /// Offsets in the text, then milliseconds.
  final int from, to, start, end;
}

final _word = RegExp(r"[\p{L}\p{N}\p{M}]+(?:['’.,-][\p{L}\p{N}\p{M}]+)*", unicode: true);
List<(int, int)> wordsOf(String t) => [for (final m in _word.allMatches(t)) (m.start, m.end)];

/// Says when each word is spoken, from the length of the words and the pauses
/// that can be heard in the recording.
List<Spoken> timeWords(String text, int ms, List<(int, int)> quiet, [List<double>? weights]) {
  final words = wordsOf(text);
  if (words.isEmpty) return const [];
  final lead = quiet.isNotEmpty && quiet.first.$1 == 0 ? min(quiet.first.$2, ms ~/ 3) : 0;
  final tail = quiet.isNotEmpty && quiet.last.$2 >= ms - 10 && quiet.last.$1 > 0 ? quiet.last.$1 : ms;
  final inner = [for (final (a, b) in quiet) if (a > lead && b < tail) (a, b)];

  double weigh((int, int) w) {
    final s = text.substring(w.$1, w.$2);
    final digits = RegExp(r'\d').allMatches(s).length;
    return 1.6 + s.length + digits * 3;
  }

  // Text is cut where a pause is likely, then the pauses heard are laid on the
  // cuts that fit best in time.
  final cuts = <int>[];
  for (var i = 0; i + 1 < words.length; i++) {
    if (RegExp(r'[,;:.!?…—()]').hasMatch(text.substring(words[i].$2, words[i + 1].$1))) cuts.add(i);
  }
  final sums = [0.0], known = weights?.length == words.length;
  for (final (i, w) in words.indexed) {
    sums.add(sums.last + (known ? weights![i] : weigh(w)));
  }
  final speech = max(1.0, (tail - lead) - inner.fold(0.0, (n, q) => n + q.$2 - q.$1));
  final anchors = <int, (int, int)>{};
  var from = 0;
  for (final q in inner) {
    if (q.$2 - q.$1 < 90) continue;
    final heard = (q.$1 - lead - inner.where((x) => x.$2 <= q.$1).fold(0.0, (n, x) => n + x.$2 - x.$1)) / speech;
    var best = -1, gap = .12;
    for (var k = from; k < cuts.length; k++) {
      final d = (sums[cuts[k] + 1] / sums.last - heard).abs();
      if (d < gap) {
        gap = d;
        best = k;
      }
    }
    if (best >= 0) {
      anchors[cuts[best]] = q;
      from = best + 1;
    }
  }

  final out = <Spoken>[];
  var a = 0, start = lead.toDouble();
  void lay(int z, double end) {
    final span = sums[z + 1] - sums[a];
    for (var i = a; i <= z; i++) {
      final s = start + (end - start) * (sums[i] - sums[a]) / span, e = start + (end - start) * (sums[i + 1] - sums[a]) / span;
      out.add(Spoken(words[i].$1, words[i].$2, s.round(), e.round()));
    }
    a = z + 1;
  }

  for (final k in anchors.keys.toList()..sort()) {
    lay(k, anchors[k]!.$1.toDouble());
    start = anchors[k]!.$2.toDouble();
  }
  if (a < words.length) lay(words.length - 1, tail.toDouble());
  return out;
}

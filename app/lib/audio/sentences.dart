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

const _short = {'mr', 'mrs', 'ms', 'dr', 'st', 'prof', 'sr', 'jr', 'vs', 'etc', 'no', 'vol', 'fig', 'gen', 'col', 'capt', 'lt', 'rev', 'hon', 'messrs', 'mme', 'mlle', 'esq', 'cf', 'viz'};

/// Splits a section into sentences, keeping where each one sits.
List<Sentence> sentencesOf(SectionDoc doc) {
  final out = <Sentence>[];
  for (final b in doc.blocks) {
    if (b.text.trim().isEmpty || b.kind == BlockKind.image || b.kind == BlockKind.rule) continue;
    final t = b.text;
    if (b.kind == BlockKind.heading) {
      out.add(Sentence(b.start, b.end, t.trim(), heading: true));
      continue;
    }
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
      if (z <= a || !RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(t.substring(a, z))) return;
      // The voice starts sooner when a long sentence is cut at its commas.
      final start = b.start + a, end = b.start + z;
      while (z - a > 190) {
        final room = min(z, a + 190);
        var at = -1;
        for (final m in RegExp(r'[;:,—][”"’]?\s|—').allMatches(t.substring(a, room))) {
          if (m.end > 50 && z - a - m.end > 25) at = m.end;
        }
        if (at < 0 && z - a <= 320) break;
        if (at < 0) {
          // Where a reader would take a breath.
          for (final m in RegExp(r'\s(?=(?:and|but|or|nor|which|who|whom|whose|that|when|where|while|because|until|than|as|if|to whom|in which|of which|for which)\s)').allMatches(t.substring(a, min(z, a + 250)))) {
            if (m.end > 80 && z - a - m.end > 40) at = m.end;
          }
        }
        if (at < 0) at = max(120, t.substring(a, min(z, a + 260)).lastIndexOf(' '));
        out.add(Sentence(b.start + a, b.start + a + at, t.substring(a, a + at).trim(), start: start, end: end));
        a += at;
        while (a < z && t[a].trim().isEmpty) {
          a++;
        }
      }
      out.add(Sentence(b.start + a, b.start + z, t.substring(a, z), start: start, end: end));
    }

    for (final m in RegExp(r'''[.!?…]+["'”’»)\]]*(?=\s|$)|\n''').allMatches(t)) {
      if (m[0] != '\n') {
        final rest = t.substring(m.end).trimLeft();
        if (rest.isNotEmpty && RegExp(r'^\p{Ll}', unicode: true).hasMatch(rest)) continue;
        if (m[0] == '.') {
          final word = RegExp(r'([\p{L}]+)$', unicode: true).firstMatch(t.substring(from, m.start))?[1];
          if (word != null && rest.isNotEmpty && (_short.contains(word.toLowerCase()) || (word.length == 1 && word != 'I'))) continue;
        }
      }
      cut(m.end);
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

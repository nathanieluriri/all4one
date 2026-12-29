import 'dart:math';

import 'read_along.dart';

/// A few words that are read in one go and shown as one line.
class Phrase {
  const Phrase(this.first, this.last, this.text, this.spots, this.start, this.end);

  /// Which words of the chapter it holds.
  final int first, last;
  final String text;

  /// Where each of its words sits in [text].
  final List<(int, int)> spots;
  final int start, end;
}

final _stop = RegExp(r'''[.!?…]["'”’»)\]]*$'''), _pause = RegExp(r'''[,;:—–-]["'”’»)\]]*$''');
const _short = {'mr.', 'mrs.', 'ms.', 'dr.', 'st.', 'prof.', 'no.', 'vol.', 'capt.', 'col.', 'rev.'};
const _joins = {'and', 'but', 'or', 'nor', 'so', 'yet', 'for', 'that', 'which', 'who', 'whom', 'whose', 'where', 'when', 'while', 'because', 'if', 'as', 'than', 'though', 'although', 'until', 'unless'};
const _leads = {'to', 'of', 'in', 'on', 'at', 'by', 'with', 'from', 'into', 'over', 'under', 'through', 'after', 'before', 'without', 'upon', 'about', 'between', 'like'};
const _clings = {'a', 'an', 'the', 'my', 'his', 'her', 'its', 'our', 'their', 'your', 'this', 'these', 'those', 'very', 'not', 'no'};

/// Cuts the text of a chapter where a reader would take a breath. With [wide],
/// which measures text, no line gets wider than [most].
List<Phrase> phrasesOf(Lyrics l, {double most = 58, double Function(String)? wide}) {
  final w = l.words, out = <Phrase>[];
  if (w.isEmpty) return out;
  String text(int i) => l.paras[w[i].para].substring(w[i].from, w[i].to);
  int letters(int a, int b) => w[b].to - w[a].from;
  double length(int a, int b) => wide == null ? letters(a, b).toDouble() : wide(l.paras[w[a].para].substring(w[a].from, w[b].to));
  final slack = wide == null ? 14 : 0;
  int gap(int i) => l.exact ? w[i + 1].start - w[i].end : 0;

  void put(int a, int b) {
    final from = w[a].from;
    out.add(Phrase(a, b, l.paras[w[a].para].substring(from, w[b].to), [for (var i = a; i <= b; i++) (w[i].from - from, w[i].to - from)], w[a].start, w[b].end));
  }

  void cut(int a, int b) {
    final long = length(a, b);
    if (a >= b || long <= most || b - a < 3 && long <= most + slack) return put(a, b);
    var best = (a + b) ~/ 2, top = double.negativeInfinity;
    for (var i = a; i < b; i++) {
      final left = length(a, i), right = length(i + 1, b), word = text(i), next = text(i + 1).toLowerCase();
      if (min(left, right) < most * .155 && long > most) continue;
      var score = -(left - right).abs() / long * 2.2;
      if (_pause.hasMatch(word)) score += 2.4;
      if (_joins.contains(next)) score += 1.2;
      if (_leads.contains(next)) score += .6;
      if (_clings.contains(word.toLowerCase())) score -= 1.4;
      if (_leads.contains(word.toLowerCase())) score -= .8;
      score += min(1.6, gap(i) / 260);
      if (max(left, right) > most && long < most * 1.9) score -= 3;
      if (score > top) {
        top = score;
        best = i;
      }
    }
    cut(a, best);
    cut(best + 1, b);
  }

  var a = 0;
  for (var i = 0; i < w.length; i++) {
    final end = i + 1 >= w.length || w[i + 1].para != w[i].para;
    if (!end) {
      final t = text(i), quiet = gap(i);
      final stops = _stop.hasMatch(t) && !_short.contains(t.toLowerCase()) && !RegExp(r'^\p{Lu}\.$', unicode: true).hasMatch(t) && !RegExp(r'^\p{Ll}', unicode: true).hasMatch(text(i + 1));
      // Very short sentences share a line, "No. Never."
      if (!(stops && (letters(a, i) > 12 || quiet > 500)) && quiet < 900) continue;
    }
    cut(a, i);
    a = i + 1;
  }
  return out;
}

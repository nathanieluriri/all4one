import 'dart:math';

class ReflowLine {
  const ReflowLine(this.text, this.left, this.top, this.right, this.bottom, [this.from = 0]);
  final String text;

  /// Where its first letter is in the text of the page.
  final int from;

  /// In points, counted from the top left of the page.
  final double left, top, right, bottom;
  double get height => bottom - top;
}

class ReflowBlock {
  ReflowBlock(this.text, this.size, this.at);
  String text;

  /// For every letter, where it is in the text of the page. -1 for a space put in
  /// between two lines.
  final List<int> at;

  /// Size of the letters compared with the rest of the page.
  final double size;
}

double _middle(Iterable<double> v) {
  final l = v.toList()..sort();
  return l.isEmpty ? 0 : l[l.length ~/ 2];
}

final _ends = RegExp(r'[.!?:;][”"’)\]]*$');

/// Joins the lines of a printed page back into paragraphs, so they can be set
/// again at any size.
List<ReflowBlock> reflow(List<ReflowLine> all, double pageHeight) {
  final lines = [
    for (final l in all)
      if (l.text.trim().isNotEmpty && !((l.bottom < pageHeight * .08 || l.top > pageHeight * .92) && RegExp(r'^\W*(page\s*)?(\d{1,4}|[ivxlc]{1,7})\W*$', caseSensitive: false).hasMatch(l.text.trim()))) l,
  ];
  if (lines.isEmpty) return const [];
  final size = max(1.0, _middle(lines.map((l) => l.height)));
  final gaps = [for (var i = 1; i < lines.length; i++) if (lines[i].top > lines[i - 1].top && lines[i].top - lines[i - 1].top < size * 3.4) lines[i].top - lines[i - 1].top];
  final pitch = gaps.isEmpty ? size * 1.3 : _middle(gaps);
  final out = <ReflowBlock>[];
  for (final (i, l) in lines.indexed) {
    final text = l.text.trim(), big = l.height / size, lead = l.from + l.text.length - l.text.trimLeft().length;
    final spots = [for (var k = 0; k < text.length; k++) lead + k];
    final last = i == 0 ? null : lines[i - 1];
    var fresh = last == null || out.isEmpty;
    if (!fresh) {
      final step = l.top - last.top, before = last.height / size;
      // The widest line nearby shows where the column ends.
      final near = [for (var k = max(0, i - 4); k < min(lines.length, i + 5); k++) if ((lines[k].left - last.left).abs() < size * 4) lines[k].right];
      final edge = near.isEmpty ? last.right : near.reduce(max), width = edge - last.left;
      final short = last.right < edge - max(size * 2, width * .12);
      fresh = step.abs() > pitch * 1.45 && step > 0 ||
          (big - before).abs() > .18 ||
          (l.left - last.left > size * .7 && l.left - last.left < size * 5 && _ends.hasMatch(last.text.trim())) ||
          short && (_ends.hasMatch(last.text.trim()) || big > 1.15) ||
          RegExp(r'^([•▪‣·*–]|\(?\d{1,2}[.)]|\(?[a-z][.)])\s').hasMatch(text);
      if (step < 0 && !short && !_ends.hasMatch(last.text.trim())) fresh = false;
    }
    if (fresh) {
      out.add(ReflowBlock(text, big, spots));
      continue;
    }
    final b = out.last;
    if (RegExp(r'[\p{L}][-\u00AD]$', unicode: true).hasMatch(b.text) && RegExp(r'^\p{Ll}', unicode: true).hasMatch(text)) {
      b.text = b.text.substring(0, b.text.length - 1) + text;
      b.at.removeLast();
    } else {
      b.text = '${b.text} $text';
      b.at.add(-1);
    }
    b.at.addAll(spots);
  }
  return out;
}

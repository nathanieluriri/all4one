import 'dart:math';

/// The box of a letter in points, counted from the top left of the page.
typedef Glyph = (double left, double top, double right, double bottom);

class ReflowLine {
  const ReflowLine(this.text, this.left, this.top, this.right, this.bottom, {this.from = 0, double? size, this.pace = 0, this.steps = const []}) : _size = size;
  final String text;

  /// Where its first letter is in the text of the page.
  final int from;
  final double left, top, right, bottom;
  double get height => bottom - top;

  /// About the size of the font.
  double get size => _size ?? height;
  final double? _size;

  /// How far apart the letters are when they all take the same room, as in code.
  final double pace;
  bool get even => pace > 0;

  /// How far it is from each letter to the next in the same word.
  final List<double> steps;
  bool keeps(double pace) => steps.isEmpty || steps.where((s) => (s - pace).abs() < pace * .22).length >= steps.length * .6;
}

enum Looks { text, heading, code, row }

class ReflowBlock {
  ReflowBlock(this.text, this.size, this.at, [this.looks = Looks.text]);
  String text;
  Looks looks;

  /// For every letter, where it is in the text of the page. -1 for a space put in
  /// between two lines.
  final List<int> at;

  /// Size of the letters compared with the rest of the file.
  final double size;

  /// Whether it ends in the middle of a word.
  bool broken = false;
  bool get heading => looks == Looks.heading;
}

double _middle(Iterable<double> v) {
  final l = v.toList()..sort();
  return l.isEmpty ? 0 : l[l.length ~/ 2];
}

/// PDFium puts this where a word is broken at the end of a line.
const _broken = '\u0002';
final _letter = RegExp(r'\p{L}', unicode: true), _sign = RegExp(r'[\p{L}\p{N}_]', unicode: true);

/// The printed lines of a page.
List<ReflowLine> linesOf(String t, Glyph? Function(int) box) {
  final out = <ReflowLine>[];
  final found = <(String, int, Glyph, double low, double high, List<double>, bool even, double pace)>[];
  var from = 0;
  for (var i = 0; i <= t.length; i++) {
    final split = i < t.length && t[i] == _broken;
    if (i < t.length && t[i] != '\n' && !split) continue;
    final to = split ? i + 1 : i;
    if (t.substring(from, to).trim().isNotEmpty) {
      double l = double.infinity, r = 0, top = double.infinity, b = 0;
      final low = <double>[], high = <double>[], steps = <double>[], thin = <double>[];
      double? last;
      for (var k = from; k < to; k++) {
        final x = t[k].trim().isEmpty ? null : box(k);
        if (x == null || x.$3 <= x.$1) {
          last = null;
          continue;
        }
        l = min(l, x.$1);
        top = min(top, x.$2);
        r = max(r, x.$3);
        b = max(b, x.$4);
        final mid = (x.$1 + x.$3) / 2, h = x.$4 - x.$2;
        if (!_sign.hasMatch(t[k])) {
          last = null;
          continue;
        }
        if (last != null) {
          steps.add(mid - last);
          if ('iljtfI1'.contains(t[k]) || 'iljtfI1'.contains(t[k - 1])) thin.add(mid - last);
        }
        last = mid;
        if ('aceomnrsuvwxz'.contains(t[k])) low.add(h);
        if ('bdhkl'.contains(t[k]) || t[k].toUpperCase() == t[k] && _letter.hasMatch(t[k])) high.add(h);
      }
      if (r > 0) {
        // Code gives thin letters as much room as wide ones.
        final pace = _middle(steps), off = thin.isEmpty ? .10 : .2;
        final even = steps.length >= 3 && steps.where((s) => (s - pace).abs() < pace * off).length >= steps.length * .88 && (thin.isEmpty || _middle(thin) > pace * .9);
        found.add((t.substring(from, to), from, (l, top, r, b), _middle(low), _middle(high), steps, even, pace));
      }
    }
    from = i + 1;
  }
  // Some fonts report the box of each letter, others the same height for all.
  bool same(double low, double high) => low > high * .9;
  final both = [for (final f in found) if (!f.$7 && f.$4 > 0 && f.$5 > 0) same(f.$4, f.$5)], flat = both.where((x) => x).length * 2 > both.length;
  for (final (text, from, (l, top, r, b), low, high, steps, even, pace) in found) {
    final box = even || low > 0 && high > 0 ? low > 0 && high > 0 && same(low, high) : flat;
    var size = box ? max(low, high) / .9 : high > 0 ? high / .70 : low > 0 ? low / .50 : (b - top) / .72;
    if (out.lastOrNull case final last? when text.trim().length < 13 && !even && b - top < last.height * 1.06 && b - top > last.height * .5 && size < last.size * 2 && top - last.top < last.size * 2 && top > last.top) {
      // A few letters don't tell much, so they are taken for the end of the line above.
      size = last.size;
    }
    out.add(ReflowLine(text, l, top, r, b, from: from, size: size, pace: even && pace > size * .5 && pace < size * .72 ? pace : 0, steps: steps));
  }
  // A line between two alike, as far from both as they are from the next, was
  // only measured wrong.
  for (var i = 1; i + 1 < out.length; i++) {
    final a = out[i - 1], l = out[i], b = out[i + 1], up = l.top - a.top, down = b.top - l.top;
    if (l.even || a.even || b.even || (a.size - b.size).abs() > a.size * .04 || l.size > a.size * .96 || l.size < a.size * .6 || up <= 0 || (up - down).abs() > up * .06) continue;
    out[i] = ReflowLine(l.text, l.left, l.top, l.right, l.bottom, from: l.from, size: a.size, steps: l.steps);
  }
  return out;
}

/// The usual size of the letters on some pages.
double bodyOf(Iterable<ReflowLine> lines) {
  final all = [for (final l in lines) if (!l.even) (l.size, _letter.allMatches(l.text).length)]..sort((a, b) => a.$1.compareTo(b.$1));
  var left = all.fold(0, (a, x) => a + x.$2) / 2;
  for (final (size, n) in all) {
    left -= n;
    if (left <= 0) return size;
  }
  return lines.isEmpty ? 10 : _middle(lines.map((l) => l.size));
}

final _ends = RegExp(r'[.!?:;][”"’)\]]*$');
final _starts = RegExp(r'^["“‘(]?[\p{Lu}\p{N}]', unicode: true);
final _quote = RegExp('^["“‘«„]');
final _item = RegExp(r'^([•▪‣·*–]|\(?\d{1,2}[.)]|\(?[a-z][.)])\s');

/// A line of a list of contents: a name, dots, a page.
final _row = RegExp(r'^(.*?\S)\s*((?:[.·…]\s?){4,}|\s{2,}\.{2,})\s*(\S{1,8})$');

/// Joins the lines of a printed page back into paragraphs, so they can be set
/// again at any size. [body] is the usual size of the letters in the file.
List<ReflowBlock> reflow(List<ReflowLine> all, double pageHeight, {double? body}) {
  final lines = [
    for (final l in all)
      if (l.text.trim().isNotEmpty && !((l.bottom < pageHeight * .08 || l.top > pageHeight * .92) && RegExp(r'^\W*(page\s*)?(\d{1,4}|[ivxlc]{1,7})\W*$', caseSensitive: false).hasMatch(l.text.trim()))) l,
  ];
  if (lines.isEmpty) return const [];
  final size = max(1.0, body ?? bodyOf(lines));
  final gaps = [for (var i = 1; i < lines.length; i++) if (lines[i].top > lines[i - 1].top + 1 && lines[i].top - lines[i - 1].top < size * 3.4) lines[i].top - lines[i - 1].top];
  final pitch = gaps.isEmpty ? size * 1.3 : _middle(gaps);
  final out = <ReflowBlock>[];
  var edgeOfCode = 0.0, pace = 0.0;
  for (final (i, l) in lines.indexed) {
    final text = l.text.trim(), big = l.size / size, lead = l.from + l.text.length - l.text.trimLeft().length;
    final spots = [for (var k = 0; k < text.length; k++) lead + k];
    final last = i == 0 ? null : lines[i - 1];
    if (_row.firstMatch(text) case final m?) {
      final name = m[1]!, page = m[3]!;
      out.add(ReflowBlock('$name  $page', 1, [...spots.take(name.length), -1, -1, ...spots.skip(text.length - page.length)], Looks.row));
      continue;
    }
    final step = last == null ? 0.0 : l.top - last.top;
    // Short bits of code, like a closing brace, say little about their font.
    // A row that is all code can still belong to the sentence above it.
    final inline = l.even && last != null && !last.even && out.isNotEmpty && out.last.looks == Looks.text && step > 0 && step < pitch * 1.25 && (l.left - last.left).abs() < size && last.right > lines.map((x) => x.right).reduce(max) - size * 3 && !_ends.hasMatch(last.text.trim());
    final code = !inline && l.even && big < 1.3 || out.isNotEmpty && out.last.looks == Looks.code && step > 0 && step < pitch * 2.2 && l.left >= edgeOfCode - 2 && l.keeps(pace);
    if (l.even && !inline) pace = l.pace;
    if (code) {
      if (out.isNotEmpty && out.last.looks == Looks.code && step > 0 && step < pitch * 2.2) {
        final b = out.last, deep = pace > 0 ? ((l.left - edgeOfCode) / pace).round().clamp(0, 40) : 0, lines = step > pitch * 1.6 ? '\n\n' : '\n';
        b.text += '$lines${' ' * deep}$text';
        b.at
          ..addAll(List.filled(lines.length + deep, -1))
          ..addAll(spots);
      } else {
        edgeOfCode = l.left;
        out.add(ReflowBlock(text, 1, spots, Looks.code));
      }
      continue;
    }
    var fresh = last == null || out.isEmpty || out.last.looks == Looks.code || out.last.looks == Looks.row;
    if (!fresh) {
      final before = last.size / size;
      // The widest line nearby shows where the column ends.
      final near = [for (var k = max(0, i - 4); k < min(lines.length, i + 5); k++) if ((lines[k].left - last.left).abs() < size * 4) lines[k].right];
      final edge = near.isEmpty ? last.right : near.reduce(max), width = edge - last.left;
      final margin = [for (var k = max(0, i - 8); k < min(lines.length, i + 9); k++) if ((lines[k].left - last.left).abs() < size * 5) lines[k].left].reduce(min);
      final short = last.right < edge - max(size * 2, width * .12), over = _ends.hasMatch(last.text.trim());
      fresh = step.abs() > pitch * 1.45 && step > 0 ||
          (big - before).abs() > .16 ||
          (l.left - last.left > size * .7 && l.left - last.left < size * 5 && over) ||
          short && over && big < 1.16 ||
          over && l.left - margin > size * .7 && (short || _quote.hasMatch(text)) ||
          big >= 1.16 && step > l.size * 1.75 ||
          big < 1.16 && last.right - last.left < width * .6 && _starts.hasMatch(text) ||
          _item.hasMatch(text) && (over || short || step > pitch * 1.15 || !_starts.hasMatch(text));
      if (step < 0 && !short && !over) fresh = false;
      if (last.text.endsWith(_broken)) fresh = false;
    }
    if (fresh) {
      out.add(ReflowBlock(text, big, spots, big > 1.16 ? Looks.heading : Looks.text));
      continue;
    }
    final b = out.last;
    if (b.text.endsWith(_broken) || RegExp(r'[\p{L}][-\u00AD]$', unicode: true).hasMatch(b.text) && RegExp(r'^\p{Ll}', unicode: true).hasMatch(text)) {
      b.text = b.text.substring(0, b.text.length - 1) + text;
      b.at.removeLast();
    } else {
      b.text = '${b.text} $text';
      b.at.add(-1);
    }
    b.at.addAll(spots);
  }
  for (final b in out) {
    if (b.text.endsWith(_broken)) {
      b.text = b.text.substring(0, b.text.length - 1);
      b.at.removeLast();
      b.broken = true;
    }
    if (b.looks == Looks.code) b.text = b.text.replaceAll(RegExp('[“”„]'), '"').replaceAll(RegExp('[‘’]'), "'").replaceAll(_broken, '-');
    // Whole paragraphs in larger print are still paragraphs.
    if (b.heading && b.text.length > (b.size > 1.6 ? 220 : 110)) b.looks = Looks.text;
  }
  return out;
}

/// Breaks long rows of code at [columns]. What is left goes further in, so it
/// can't be taken for a row of its own.
ReflowBlock wrapCode(ReflowBlock b, int columns) {
  final text = StringBuffer(), at = <int>[];
  var from = 0;
  for (final row in b.text.split('\n')) {
    if (from > 0) {
      text.write('\n');
      at.add(-1);
    }
    final deep = min(row.length - row.trimLeft().length, columns ~/ 3), next = min(deep + 4, columns ~/ 2);
    var a = 0, room = columns;
    while (row.length - a > room) {
      final space = row.lastIndexOf(' ', a + room), z = space > a + max(deep, room ~/ 3) ? space + 1 : a + room;
      text.write('${row.substring(a, z)}\n${' ' * next}');
      at
        ..addAll(b.at.getRange(from + a, from + z))
        ..addAll(List.filled(next + 1, -1));
      a = z;
      room = columns - next;
    }
    text.write(row.substring(a));
    at.addAll(b.at.getRange(from + a, from + row.length));
    from += row.length + 1;
  }
  return ReflowBlock('$text', b.size, at, b.looks)..broken = b.broken;
}

import 'dart:math';
import 'dart:ui';

import 'package:pdfrx/pdfrx.dart';

import '../data/library.dart';
import '../data/models.dart';
import '../formats/book.dart';
import 'document.dart';
import 'reflow.dart';

/// The words of one printed page.
class PdfSheet {
  PdfSheet(this.text, this.lines, this.width, this.height);
  final PdfPageText text;
  final List<ReflowLine> lines;
  final double width, height;

  static Future<PdfSheet> read(PdfPage page) async {
    final t = await page.loadStructuredText();
    final lines = linesOf(t.fullText, (i) {
      if (i >= t.charRects.length) return null;
      final x = t.charRects[i];
      return (x.left, page.height - x.top, x.right, page.height - x.bottom);
    });
    return PdfSheet(t, lines, page.width, page.height);
  }

  /// The box of a letter in parts of the page, counted from the top left.
  Rect? box(int i) {
    if (i < 0 || i >= text.charRects.length) return null;
    final r = text.charRects[i];
    return r.right <= r.left ? null : Rect.fromLTRB(r.left / width, 1 - r.top / height, r.right / width, 1 - r.bottom / height);
  }

  /// Titles and names that stand at the edge of page after page.
  Set<String> get edges => {for (final l in lines) if (_edge(l)) _key(l)}..remove('');
  bool _edge(ReflowLine l) => l.bottom < height * .11 || l.top > height * .89;
  static String _key(ReflowLine l) => l.text.toLowerCase().replaceAll(RegExp(r'[^\p{L}]', unicode: true), '');
  List<ReflowLine> without(Set<String> running) => [
        for (final l in lines)
          if (!_edge(l) || !running.contains(_key(l))) l,
      ];
}

/// The paragraphs of page [p], without what is printed at the edge of each page.
/// The pages around it show what that is, and how big the letters usually are.
Future<List<ReflowBlock>> blocksOf(int p, int count, Future<PdfSheet> Function(int) sheet) async {
  final here = await sheet(p), near = [for (final q in [p - 2, p - 1, p + 1, p + 2]) if (q >= 0 && q < count) await sheet(q)];
  final edges = {for (final n in near) ...n.edges};
  return reflow(here.without(edges), here.height, body: bodyOf([here, ...near].expand((s) => s.lines)));
}

final _over = RegExp(r'''[.!?:…]["'”’»)\]\d]*$''');

/// A PDF as something that can be read out: each page is a section, and a
/// sentence that runs over two pages belongs to the first.
class PdfScript extends Document {
  PdfScript._(super.item, super.lens, super.chapters, this.pdf) : super.bare();
  final PdfDocument pdf;

  /// Pages count the same, whatever their text.
  static const _each = 1800;

  static Future<PdfScript> open(Library lib, Item item) async {
    await pdfrxFlutterInitialize();
    final pdf = await PdfDocument.openFile(lib.path(item));
    final parts = [for (final c in lib.store.chapters(item.id)) Chapter(c.title, c.a, 0, depth: c.depth)];
    if (parts.isEmpty || parts.first.a > 0) parts.insert(0, Chapter(item.title, 0, 0));
    return PdfScript._(item, List.filled(pdf.pages.length, _each), parts, pdf);
  }

  final _sheets = <int, Future<PdfSheet>>{};
  final _blocks = <int, Future<List<ReflowBlock>>>{};
  final _pages = <int, Future<(SectionDoc, List<List<(int, int)>>)>>{};

  Future<PdfSheet> sheet(int p) => _sheets[p] ??= pdf.pages[p].ensureLoaded().then(PdfSheet.read);

  Future<List<ReflowBlock>> blocks(int p) => _blocks[p] ??= blocksOf(p, sections, sheet);

  /// How much of the first paragraph of page [p] finishes the page before it.
  Future<int> _carried(int p) async {
    if (p <= 0 || p >= sections) return 0;
    final before = await blocks(p - 1), here = await blocks(p);
    if (before.isEmpty || here.isEmpty) return 0;
    final last = before.last, first = here.first;
    if (last.looks != Looks.text || first.looks != Looks.text || last.text.length < 24 || _over.hasMatch(last.text)) return 0;
    final end = RegExp(r'''[.!?…]["'”’»)\]]*(?=\s|$)''').firstMatch(first.text)?.end ?? first.text.length;
    return end > 700 ? 0 : end;
  }

  Future<(SectionDoc, List<List<(int, int)>>)> _page(int p) {
    if (_pages.length > 24) _pages.remove(_pages.keys.first);
    if (_sheets.length > 60) {
      final far = _sheets.keys.where((k) => (k - p).abs() > 8).toList();
      for (final k in far) {
        _sheets.remove(k);
        _blocks.remove(k);
      }
    }
    return _pages[p] ??= () async {
      final out = <Block>[], spots = <List<(int, int)>>[], skip = await _carried(p);
      for (final (i, b) in (await blocks(p)).indexed) {
        final from = i == 0 ? skip : 0, lead = b.text.length - from - b.text.substring(from).trimLeft().length;
        final text = b.text.substring(from + lead);
        if (text.isEmpty) continue;
        out.add(Block(b.heading ? BlockKind.heading : BlockKind.text)..text = text);
        spots.add([for (final k in b.at.skip(from + lead)) (p, k)]);
      }
      final more = await _carried(p + 1);
      if (more > 0 && out.isNotEmpty) {
        final next = (await blocks(p + 1)).first, last = out.last;
        if ((await blocks(p)).last.broken) {
          // The word goes on without a break.
        } else if (RegExp(r'\p{L}[-\u00AD]$', unicode: true).hasMatch(last.text)) {
          last.text = last.text.substring(0, last.text.length - 1);
          spots.last.removeLast();
        } else {
          last.text += ' ';
          spots.last.add((p, -1));
        }
        last.text += next.text.substring(0, more);
        spots.last.addAll([for (final k in next.at.take(more)) (p + 1, k)]);
      }
      return (SectionDoc(out), spots);
    }();
  }

  @override
  Future<SectionDoc> doc(int s) async => (await _page(s)).$1;

  /// Whether there is anything to read out on or after page [p]. Scanned pages
  /// are pictures and hold no text.
  Future<bool> speaks(int p) async {
    final step = max(1, (sections - p) ~/ 12);
    for (var i = p; i < sections; i += i < p + 6 ? 1 : step) {
      if ((await sheet(i)).lines.length > 1) return true;
    }
    return false;
  }

  /// Which letters of the printed pages a stretch of text is made of.
  Future<List<(int page, int from, int to)>> letters(int s, int from, int to) async {
    final (d, spots) = await _page(s);
    final out = <int, (int, int)>{};
    for (final (i, b) in d.blocks.indexed) {
      for (var o = max(from, b.start); o < min(to, b.end); o++) {
        final (p, k) = spots[i][o - b.start];
        if (k < 0) continue;
        final had = out[p];
        out[p] = had == null ? (k, k) : (min(had.$1, k), max(had.$2, k));
      }
    }
    return [for (final e in out.entries) (e.key, e.value.$1, e.value.$2 + 1)];
  }

  /// A box for every printed line of a stretch of text.
  Future<List<(int page, Rect box)>> boxes(int s, int from, int to) async {
    final out = <(int, Rect)>[];
    for (final (p, a, b) in await letters(s, from, to)) {
      final page = await sheet(p);
      for (final l in page.lines) {
        Rect? line;
        for (var k = max(a, l.from); k < min(b, l.from + l.text.length); k++) {
          final r = page.box(k);
          if (r != null) line = line?.expandToInclude(r) ?? r;
        }
        // All words on a line get the height of the line.
        if (line != null) out.add((p, Rect.fromLTRB(line.left, l.top / page.height, line.right, l.bottom / page.height)));
      }
    }
    return out;
  }

  /// The left and right edge of the column of text that [box] is in.
  Future<(double, double)> column(int p, Rect box) async {
    final page = await sheet(p), left = <double>[], right = <double>[];
    for (final l in page.lines) {
      final a = l.left / page.width, z = l.right / page.width;
      if (min(z, box.right) - max(a, box.left) < min(z - a, box.width) * .5) continue;
      left.add(a);
      right.add(z);
    }
    if (left.isEmpty) return (box.left, box.right);
    // Titles that run over two columns don't count.
    final wide = [for (var i = 0; i < left.length; i++) right[i] - left[i]]..sort(), most = wide[wide.length * 3 ~/ 4] * 1.5;
    var a = box.left, z = box.right;
    for (var i = 0; i < left.length; i++) {
      if (right[i] - left[i] > most) continue;
      a = min(a, left[i]);
      z = max(z, right[i]);
    }
    return (a, z);
  }

  /// The place in the text of the letter nearest to [at] on page [p].
  Future<(int, int)?> spotAt(int p, Offset at, {bool below = false}) async {
    final page = await sheet(p);
    var best = double.infinity;
    var hit = -1;
    for (final l in page.lines) {
      for (var k = l.from; k < l.from + l.text.length; k++) {
        final r = page.box(k);
        if (r == null) continue;
        if (below && r.top < at.dy) continue;
        final dx = max(0.0, max(r.left - at.dx, at.dx - r.right)), dy = max(0.0, max(r.top - at.dy, at.dy - r.bottom)) * 2;
        final far = below ? r.top * 100 + r.left : dx + dy;
        if (far < best) {
          best = far;
          hit = k;
        }
      }
    }
    if (hit < 0 || !below && best > .08) return null;
    for (final s in [p, if (p > 0) p - 1]) {
      final (d, spots) = await _page(s);
      for (final (i, b) in d.blocks.indexed) {
        for (var k = 0; k < spots[i].length; k++) {
          if (spots[i][k] == (p, hit)) return (s, b.start + k);
        }
      }
    }
    return null;
  }

  @override
  int global(int s, int o) => super.global(s, o.clamp(0, _each - 1));
  @override
  Map<String, dynamic> placeAt(int s, int o) => {'page': s, 'o': o};
  @override
  int unitAt(int s, int o) => s;
  @override
  double readAt(int s, int o) => s / max(1, sections - 1);
  @override
  (int, int) spotOf(Map<String, dynamic>? place) => (place?['page'] as int? ?? 0, place?['o'] as int? ?? 0);
  @override
  Future<void> close() => pdf.dispose();
}

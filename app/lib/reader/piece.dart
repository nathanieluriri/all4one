import 'dart:math';

import 'package:flutter/widgets.dart';

import '../formats/book.dart';
import 'layout.dart';

/// A stretch of text inside one section.
class Run {
  const Run(this.section, this.from, this.to);
  final int section, from, to;
  @override
  bool operator ==(Object o) => o is Run && o.section == section && o.from == from && o.to == to;
  @override
  int get hashCode => Object.hash(section, from, to);
}

class PageMarks extends ChangeNotifier {
  List<(Run, Color)> highlights = const [];

  /// The highlights that have a note.
  List<Run> notes = const [];
  Run? selection, flash, sentence, word;
  Color selectionColor = const Color(0x55A98BFF);
  Color flashColor = const Color(0x66E8C547);
  Color band = const Color(0xFF20170A), wordBox = const Color(0xFF3A2604), wordText = const Color(0xFFFFC15C);
  double textSize = 18;
  Color paper = const Color(0xFF0B0A0F);
  void changed() => notifyListeners();
}

/// Something that moves over the words, such as the reading buddy. It has a layer
/// of its own, so the page isn't drawn again for every step.
abstract class Companion implements Listenable {
  void paint(Canvas canvas, PieceState piece);
}

/// Finds the piece of text under a point, whatever the page looks like.
class Pieces {
  final _all = <PieceState>{};

  (PieceState, Offset)? at(Offset global) {
    for (final p in _all) {
      final box = p._box;
      if (box == null || !box.hasSize || !p.onStage) continue;
      final local = box.globalToLocal(global);
      if ((Offset.zero & box.size).contains(local)) return (p, local);
    }
    return null;
  }

  Iterable<PieceState> of(int section) => _all.where((p) => p.widget.section == section && p.onStage && (p._box?.hasSize ?? false));

  /// Boxes of a run on the screen, in global coordinates.
  List<Rect> boxes(Run r) => [
        for (final p in of(r.section))
          for (final b in p.boxes(r.from, r.to)) b.shift(p._box!.localToGlobal(Offset.zero)),
      ];
}

class Piece extends StatefulWidget {
  const Piece({super.key, required this.section, required this.layout, required this.slices, required this.marks, required this.pieces, required this.look, this.over, this.height});
  final int section;
  final SectionLayout layout;
  final List<Slice> slices;
  final PageMarks marks;
  final Pieces pieces;
  final PageLook look;
  final Companion? over;
  final double? height;

  @override
  State<Piece> createState() => PieceState();
}

class PieceState extends State<Piece> {
  RenderBox? get _box => mounted ? context.findRenderObject() as RenderBox? : null;

  /// How far the edges of the screen are from the left of the text.
  (double left, double right) get side {
    final x = _box?.localToGlobal(Offset.zero).dx ?? 0;
    return (x, MediaQuery.sizeOf(context).width - x);
  }

  bool get onStage {
    var on = true;
    context.visitAncestorElements((e) {
      if (e.widget case final Offstage o when o.offstage) on = false;
      return on;
    });
    return on;
  }

  @override
  void initState() {
    super.initState();
    widget.pieces._all.add(this);
  }

  @override
  void dispose() {
    widget.pieces._all.remove(this);
    super.dispose();
  }

  SectionLayout get s => widget.layout;

  Slice? _sliceAt(double y) {
    Slice? hit;
    for (final x in widget.slices) {
      if (x.y <= y || hit == null) hit = x;
    }
    return hit;
  }

  /// The place in the section nearest to a point.
  int offsetAt(Offset p) {
    final x = _sliceAt(p.dy);
    if (x == null) return 0;
    final l = s.laid[x.index];
    if (l.tp == null) return l.block.start;
    final o = l.tp!.getPositionForOffset(Offset(p.dx - l.x, (p.dy - x.y).clamp(0, s.heightOf(x) - 1) + s.topOf(x))).offset - l.shift;
    return l.block.start + o.clamp(0, l.block.text.length);
  }

  bool onText(Offset p) {
    final x = _sliceAt(p.dy);
    if (x == null) return false;
    final l = s.laid[x.index];
    if (l.tp == null || p.dy > x.y + s.heightOf(x) + 6) return false;
    final o = offsetAt(p) - l.block.start;
    return boxes(l.block.start + max(0, o - 1), l.block.start + min(l.block.text.length, o + 1)).any((b) => b.inflate(8).contains(p));
  }

  Run wordAt(Offset p) {
    final o = offsetAt(p), l = s.doc.blockAt(o)!;
    if (l.text.isEmpty) return Run(widget.section, o, o);
    var a = (o - l.start).clamp(0, l.text.length - 1), b = a;
    bool letter(int i) => RegExp(r"[\p{L}\p{N}\p{M}'’-]", unicode: true).hasMatch(l.text[i]);
    if (!letter(a)) {
      for (var d = 1; d < 40; d++) {
        final near = [a - d, a + d].where((i) => i >= 0 && i < l.text.length && letter(i)).firstOrNull;
        if (near == null) continue;
        a = b = near;
        break;
      }
    }
    while (a > 0 && letter(a - 1)) {
      a--;
    }
    while (b < l.text.length && letter(b)) {
      b++;
    }
    while (a < b && "'’-".contains(l.text[a])) {
      a++;
    }
    while (b > a && "'’-".contains(l.text[b - 1])) {
      b--;
    }
    return Run(widget.section, l.start + a, l.start + max(b, a + 1));
  }

  String? linkAt(Offset p) {
    final o = offsetAt(p), b = s.doc.blockAt(o);
    if (b == null) return null;
    for (final x in b.spans) {
      if (x.href == null || x.end < o - b.start || x.start > o - b.start) continue;
      if (boxes(b.start + x.start, b.start + x.end).any((r) => r.inflate(6).contains(p))) return x.href;
    }
    return null;
  }

  Block? pictureAt(Offset p) {
    final x = _sliceAt(p.dy);
    if (x == null) return null;
    final l = s.laid[x.index];
    return l.picture != null && Rect.fromLTWH(l.x + l.pictureX, x.y, l.pictureSize.width, l.pictureSize.height).contains(p) ? l.block : null;
  }

  /// Whether there is nothing on it but a picture.
  bool get bare => widget.slices.every((x) => s.laid[x.index].tp == null || s.laid[x.index].block.text.trim().isEmpty);

  /// Boxes of the words between two offsets, in this piece's coordinates.
  List<Rect> boxes(int from, int to) {
    final out = <Rect>[];
    for (final x in widget.slices) {
      final l = s.laid[x.index], b = l.block;
      if (l.tp == null) continue;
      final a = max(from - b.start, l.lines[x.from].start), z = min(to - b.start, l.lines[x.to].end);
      if (z <= a) continue;
      final top = s.topOf(x);
      for (final r in l.boxes(a, z)) {
        if (r.width > .1) out.add(r.shift(Offset(l.x, x.y - top)));
      }
    }
    return out;
  }

  double? baselineAt(int offset) {
    for (final x in widget.slices) {
      final l = s.laid[x.index], o = offset - l.block.start;
      if (l.tp == null || o < l.lines[x.from].start || o > l.lines[x.to].end || o < 0 || o > l.block.text.length) continue;
      final line = l.lines[l.lineAt(o)];
      return x.y - s.topOf(x) + line.baseline;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final text = [
      for (final x in widget.slices)
        if (s.laid[x.index].tp != null) s.laid[x.index].block.text.substring(s.laid[x.index].lines[x.from].start, s.laid[x.index].lines[x.to].end),
    ].join('\n');
    return Semantics(
      label: text,
      readOnly: true,
      child: CustomPaint(
        size: Size(s.width, widget.height ?? double.infinity),
        painter: _PiecePainter(this, widget.marks),
        child: widget.over == null ? null : RepaintBoundary(child: CustomPaint(size: Size(s.width, widget.height ?? double.infinity), painter: _CompanionPainter(this, widget.over!))),
      ),
    );
  }
}

class _PiecePainter extends CustomPainter {
  _PiecePainter(this.p, Listenable repaint)
      : layout = p.widget.layout,
        slices = p.widget.slices,
        super(repaint: repaint);
  final PieceState p;
  final SectionLayout layout;
  final List<Slice> slices;

  void _runs(Canvas c, Run? r, Color color, {double pad = 0, double? tall, double round = 3}) {
    if (r == null || r.section != p.widget.section) return;
    final paint = Paint()..color = color;
    for (final b in p.boxes(r.from, r.to)) {
      final h = tall ?? b.height;
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: b.center, width: b.width + pad * 2, height: h), Radius.circular(round)), paint);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final m = p.widget.marks, k = p.widget.look;
    final tall = m.textSize * 1.44;
    for (final (r, color) in m.highlights) {
      _runs(canvas, r, color, tall: min(tall * 1.05, m.textSize * k.line));
    }
    for (final r in m.notes) {
      if (r.section != p.widget.section) continue;
      final last = p.boxes(max(r.from, r.to - 1), r.to).lastOrNull;
      if (last != null) paintNoteSign(canvas, last.centerRight.translate(0, -tall * .42), m.textSize * .62);
    }
    _runs(canvas, m.flash, m.flashColor, pad: 2, tall: tall);
    _runs(canvas, m.selection, m.selectionColor);
    _runs(canvas, m.sentence, m.band, pad: 4, tall: tall, round: 4);
    _runs(canvas, m.word, m.wordBox, pad: 2.5, tall: tall, round: 4);

    for (final x in slices) {
      final l = layout.laid[x.index];
      if (l.block.kind == BlockKind.rule) {
        final y = x.y + l.height / 2;
        canvas.drawLine(Offset(size.width * .4, y), Offset(size.width * .6, y), Paint()..color = k.quiet.withValues(alpha: .6));
        continue;
      }
      if (l.picture case final img?) {
        canvas.drawImageRect(img, Offset.zero & Size(img.width.toDouble(), img.height.toDouble()),
            Offset(l.x + l.pictureX, x.y) & l.pictureSize, Paint()..filterQuality = FilterQuality.medium);
        continue;
      }
      final tp = l.tp;
      if (tp == null) continue;
      final top = layout.topOf(x), h = layout.heightOf(x), whole = x.from == 0 && x.to == l.lines.length - 1;
      final at = Offset(l.x, x.y - top);
      if (!whole) {
        canvas
          ..save()
          ..clipRect(Rect.fromLTWH(-40, x.y, size.width + 80, h));
      }
      tp.paint(canvas, at);
      if (x.from == 0) l.marker?.paint(canvas, Offset(l.x - l.marker!.width - m.textSize * .5, x.y));
      for (final (t, o) in l.raised) {
        t.paint(canvas, at + o);
      }
      final w = m.word;
      if (w != null && w.section == p.widget.section && w.from < l.block.end && w.to > l.block.start) {
        for (final b in p.boxes(max(w.from, l.block.start), min(w.to, l.block.end))) {
          canvas.saveLayer(b.inflate(1), Paint()..colorFilter = ColorFilter.mode(m.wordText, BlendMode.srcIn));
          tp.paint(canvas, at);
          canvas.restore();
        }
      }
      if (!whole) canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_PiecePainter old) => old.layout != layout || old.slices != slices || old.p.widget.look != p.widget.look;
}

class _CompanionPainter extends CustomPainter {
  _CompanionPainter(this.p, this.over) : super(repaint: over);
  final PieceState p;
  final Companion over;

  @override
  void paint(Canvas canvas, Size size) => over.paint(canvas, p);

  @override
  bool shouldRepaint(_CompanionPainter old) => old.over != over;
}

/// A little sheet of paper at the end of words that have a note.
void paintNoteSign(Canvas c, Offset at, double size) {
  final r = Rect.fromLTWH(at.dx - size * .1, at.dy - size * .55, size, size), fold = size * .38;
  final sheet = Path()
    ..moveTo(r.left, r.top)
    ..lineTo(r.right, r.top)
    ..lineTo(r.right, r.bottom - fold)
    ..lineTo(r.right - fold, r.bottom)
    ..lineTo(r.left, r.bottom)
    ..close();
  final line = Paint()
    ..color = const Color(0xFF4A3200)
    ..strokeWidth = size * .09;
  c
    ..drawPath(sheet, Paint()..color = const Color(0xFFFFC95C))
    ..drawPath(Path()
      ..moveTo(r.right - fold, r.bottom)
      ..lineTo(r.right - fold, r.bottom - fold)
      ..lineTo(r.right, r.bottom - fold)
      ..close(), Paint()..color = const Color(0xFFE09A1E))
    ..drawLine(r.topLeft + Offset(size * .22, size * .32), r.topLeft + Offset(size * .78, size * .32), line)
    ..drawLine(r.topLeft + Offset(size * .22, size * .56), r.topLeft + Offset(size * .6, size * .56), line);
}

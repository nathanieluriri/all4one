import 'package:flutter/widgets.dart';

import '../buddy/buddy.dart';
import '../reader/piece.dart';
import '../theme/tokens.dart';

/// Walks the buddy over the words of a page while they are read out.
class Guide extends ChangeNotifier implements Underlay {
  Walker? _walker;
  PieceState? _piece;
  A4Colors colors = A4Colors.night;
  bool _was = false;

  @override
  Rect? get cut => _walker?.shown ?? false ? _walker!.bounds : null;

  void hide() {
    if (_walker?.shown ?? false) {
      _walker!.hide();
      notifyListeners();
    }
    _piece = null;
  }

  /// [done] is how much of the word has been said.
  void follow(double dt, PieceState piece, Run word, double done, {required Species species, required double scale, required bool still}) {
    final boxes = piece.boxes(word.from, word.to);
    final base = piece.baselineAt(word.from);
    if (boxes.isEmpty || base == null) return hide();
    final em = piece.widget.marks.textSize, line = piece.widget.look.line * em;
    final fresh = _walker?.species != species || _piece != piece || !(_walker?.shown ?? false);
    if (_walker?.species != species) _walker = Walker(species);
    _piece = piece;
    final w = _walker!..scale = em / 24 * scale;
    w.ink = (x, {required above}) {
      if (above) {
        final o = piece.offsetAt(Offset(x, base - line - em * .2));
        final top = piece.baselineAt(o);
        if (top == null || top > base - em) return base - line * 1.2;
        return top + (_at(piece, o, x, 'gjpqy,;Q()') ? .21 : .01) * em;
      }
      final o = piece.offsetAt(Offset(x, base - em * .3));
      return base - (_tall(piece, o, x) ? .74 : .52) * em;
    };
    final target = Offset(still ? boxes.first.left : boxes.first.left + boxes.first.width * done, base - (line + .72 * em) / 2 - .07 * em);
    fresh || still ? w.place(target) : w.step(dt, target);
    if (!still || fresh || _was != still) notifyListeners();
    _was = still;
  }

  static String? _char(PieceState p, int offset, double x) {
    final b = p.widget.layout.doc.blockAt(offset);
    if (b == null || b.text.isEmpty) return null;
    for (final i in [offset - b.start, offset - b.start - 1]) {
      if (i < 0 || i >= b.text.length) continue;
      if (p.boxes(b.start + i, b.start + i + 1).any((r) => r.left - 1 <= x && r.right + 1 >= x)) return b.text[i];
    }
    return null;
  }

  static bool _at(PieceState p, int o, double x, String set) => switch (_char(p, o, x)) { final c? => set.contains(c), _ => false };
  static bool _tall(PieceState p, int o, double x) =>
      switch (_char(p, o, x)) { final c? => 'bdfhkltij\'"“”‘’0123456789'.contains(c) || c != c.toLowerCase(), _ => false };

  @override
  void paint(Canvas canvas, PieceState piece) {
    final w = _walker;
    if (w == null || !w.shown || piece != _piece) return;
    canvas
      ..save()
      ..translate(w.at.dx, w.at.dy)
      ..scale(w.scale);
    paintBuddy(canvas, w.pose, colors);
    canvas.restore();
  }

  static double sizeOf(String name) => switch (name) { 'medium' => 1.2, 'large' => 1.4, _ => 1.0 };
}

import 'dart:math';

import 'package:flutter/widgets.dart';

import '../buddy/buddy.dart';
import '../reader/piece.dart';

/// Walks the buddy over the words of a page while they are read out.
class Guide extends ChangeNotifier implements Companion {
  Walker? _walker;
  PieceState? _piece;

  bool get resting => _walker?.resting ?? true;

  void hide() {
    if (_walker?.shown ?? false) {
      _walker!.hide();
      notifyListeners();
    }
    _piece = null;
  }

  /// [done] is how much of the word has been said.
  void follow(double dt, PieceState piece, Run word, double done, {required Species species, required double scale, required bool still, required bool awake, bool sleepy = false}) {
    final boxes = piece.boxes(word.from, word.to);
    final base = piece.baselineAt(word.from);
    if (boxes.isEmpty || base == null) return hide();
    final em = piece.widget.marks.textSize;
    final fresh = _walker?.species != species || _piece != piece || !(_walker?.shown ?? false);
    if (_walker?.species != species) _walker = Walker(species, listens: true);
    _piece = piece;
    final w = _walker!
      ..sleepy = sleepy
      ..size = standing(em) * scale;
    // It stands on the word, over the line above, which was read already.
    final x = boxes.first.left + boxes.first.width * (still ? .5 : done), side = piece.side;
    final target = Offset(max(w.half - side.$1 + 4, min(side.$2 - w.half - 4, x)), base - em * .74 - w.sole);
    if (still) {
      w.place(target);
    } else if (fresh) {
      w.appear(target);
    }
    w.step(dt, target, awake: awake, pull: 17);
    notifyListeners();
  }

  @override
  void paint(Canvas canvas, PieceState piece) {
    if (piece == _piece) _walker?.paint(canvas, day: piece.widget.marks.paper.computeLuminance() > .4);
  }

  /// How big a buddy is next to letters of size [em].
  static double standing(double em) => (em * 1.85).clamp(30.0, 60.0);
  static double sizeOf(String name) => switch (name) { 'small' => .82, 'large' => 1.3, _ => 1.0 };
}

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
  void follow(double dt, PieceState piece, Run word, double done, {required Species species, required double scale, required bool still, required bool awake}) {
    final boxes = piece.boxes(word.from, word.to);
    final base = piece.baselineAt(word.from);
    if (boxes.isEmpty || base == null) return hide();
    final em = piece.widget.marks.textSize;
    final fresh = _walker?.species != species || _piece != piece || !(_walker?.shown ?? false);
    if (_walker?.species != species) _walker = Walker(species);
    _piece = piece;
    final w = _walker!..size = standing(em) * scale;
    // The feet touch the top of the small letters.
    final target = Offset(still ? boxes.first.left : boxes.first.left + boxes.first.width * done, base - em * .56);
    if (fresh || still) w.place(target);
    w.step(dt, target, awake: awake);
    notifyListeners();
  }

  @override
  void paint(Canvas canvas, PieceState piece) {
    if (piece == _piece) _walker?.paint(canvas);
  }

  /// How big a buddy is next to letters of size [em].
  static double standing(double em) => (em * 2.05).clamp(34.0, 64.0);
  static double sizeOf(String name) => switch (name) { 'small' => .82, 'large' => 1.3, _ => 1.0 };
}

import 'dart:math';

import '../kit.dart';

/// Things that are touched all day shout only now and then: true when the last word is some reactions ago.
/// The clock only runs while something plays, so four seconds of it are three or four reactions.
bool freshWord() {
  final now = stage.now;
  final (of, at) = _said;
  if (identical(of, stage.random) && now >= at && now - at < 4) return false;
  _said = (stage.random, now);
  return true;
}

// Whose clock it was: a film that begins again has another one.
(Random?, double) _said = (null, 0);

/// Where things lie that stand side by side, and also what is between two of them.
class Slots {
  final _keys = <GlobalKey>[];
  GlobalKey operator [](int i) {
    while (_keys.length <= i) {
      _keys.add(GlobalKey());
    }
    return _keys[i];
  }

  /// The box of number [i] seen from [root], or null while it is not laid out.
  Rect? of(int i, RenderObject? root) {
    final b = _keys.elementAtOrNull(i)?.currentContext?.findRenderObject();
    if (b is! RenderBox || root is! RenderBox || !b.attached || !b.hasSize || !root.attached) return null;
    return MatrixUtils.transformRect(b.getTransformTo(root), Offset.zero & b.size);
  }

  /// The box at [p] of [n], which may lie between two or a little past the ends.
  Rect? at(double p, int n, RenderObject? root) {
    if (n == 0) return null;
    final i = n < 2 ? 0 : p.floor().clamp(0, n - 2), a = of(i, root), b = of(n < 2 ? 0 : i + 1, root);
    return a == null || b == null ? null : Rect.lerp(a, b, p - i);
  }
}

/// A tick laid down with a full brush: thin where it starts, heavy in the bend, and dry at the end. [k] says how much of it
/// is there, and it fills [box].
void brushTick(Canvas c, Rect box, double k, Color color, {double from = 0}) {
  if (k - from < .04) return;
  const n = 18;
  Offset at(double u) {
    const bend = .36;
    final (x, y) = u < bend ? (lerp(.02, .36, u / bend), lerp(.5, .92, pow(u / bend, .8).toDouble())) : (lerp(.36, 1.04, (u - bend) / (1 - bend)), .92 - .96 * pow((u - bend) / (1 - bend), .86));
    return Offset(box.left + x * box.width, box.top + y * box.height);
  }

  final w = box.width * .125;
  double thick(double u) => w * (u < .36 ? lerp(.62, 1.12, u / .36) : lerp(1.12, .5, pow((u - .36) / .64, 1.5).toDouble()));
  final line = [for (var i = 0; i <= n; i++) at(lerp(from, k, i / n))];
  c
    ..drawPath(ribbon(line, (i) => thick(lerp(from, k, i / n))), flat(color))
    ..drawCircle(line.first, thick(from), flat(color))
    ..drawCircle(line.last, thick(k), flat(color));
}

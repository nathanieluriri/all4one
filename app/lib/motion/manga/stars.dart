import 'dart:math';

import 'package:flutter/services.dart';

import '../../data/lang.dart';
import '../kit.dart';

/// A star with a radius of about one, as both ratings draw it.
final starShape = poly(const [
  Offset(0, -1), Offset(.31, -.36), Offset(1, -.265), Offset(.5, .225), Offset(.62, .915), //
  Offset(0, .585), Offset(-.62, .915), Offset(-.5, .225), Offset(-1, -.265), Offset(-.31, -.36),
]);

/// One of the five: how big it is just now, how it leans, and how far it was knocked aside.
class StarPose {
  final size = Spring(1, 560, 12), lean = Spring(0, 260, 9), push = Spring(0, 380, 11);
  bool lit = false;

  /// Seconds left of its impact frame.
  double flash = 0;
  bool get rests => flash <= 0 && size.rests && lean.rests && push.rests;

  void step(double dt) {
    flash = max(0, flash - dt);
    for (final s in [size, lean, push]) {
      s.step(dt);
    }
  }

  void pop([double from = .35]) {
    size.x = from;
    lean.x = -rnd(16, 28);
  }

  /// [held] says that a finger or a mouse would light it.
  void paint(Canvas c, Offset at, double r, A4Colors a, FxColors p, FxRole role, {bool held = false, double line = 3}) {
    final s = max(0.0, size.x) * r, ink = mangaInk(a, p);
    if (s < .5) return;
    c
      ..save()
      ..translate(at.dx + push.x, at.dy)
      ..rotate(lean.x * pi / 180)
      ..scale(s)
      ..drawPath(starShape, pen(ink, line / r * 2));
    if (flash > 0) {
      c.drawPath(starShape, flat(a.dark ? p.fill : p.ink));
    } else if (lit) {
      c
        ..drawPath(starShape, flat(a.dark ? p.deep : p.line))
        ..clipPath(starShape)
        ..drawPath(starShape.shift(const Offset(-.13, -.17)), flat(role.main(a)))
        ..drawPath(poly(const [Offset(-.62, -.2), Offset(-.27, -.25), Offset(-.05, -.7), Offset(-.14, -.2), Offset(-.5, -.12)]), flat(p.fill));
    } else {
      c.drawPath(starShape, flat(held ? role.box(a) : (a.dark ? a.surface2 : a.surface)));
    }
    c.restore();
  }
}

/// The part of five stars that listens: taps, a finger that slides along them, the arrow keys and screen readers. It
/// draws nothing. The lit star given again clears them all.
class StarRow extends StatefulWidget {
  const StarRow(this.data, {super.key, required this.onPick, this.onHold});
  final RateData data;

  /// Which one, and how fast the finger went, in points a second.
  final void Function(int stars, double speed) onPick;

  /// Which one a finger or a mouse is on, 0 for none.
  final ValueChanged<int>? onHold;
  static const cell = 44.0;
  @override
  State<StarRow> createState() => _StarRowState();
}

class _StarRowState extends State<StarRow> {
  int _slid = 0;
  double _last = 0;
  Duration _at = Duration.zero;
  void _hold(int n) => widget.onHold?.call(n);
  void _key(int by) {
    final n = (widget.data.stars + by).clamp(0, 5);
    if (n != widget.data.stars) widget.onPick(n, 0);
  }

  void _slide(Offset at, Duration? when) {
    final n = at.dx < -10 ? 0 : (at.dx / StarRow.cell).floor().clamp(0, 4) + 1, dt = when == null ? 0.0 : (when - _at).inMicroseconds / 1e6, speed = dt <= 0 ? 0.0 : (at.dx - _last).abs() / dt;
    _last = at.dx;
    _at = when ?? _at;
    if (n == _slid) return;
    _slid = n;
    _hold(n);
    if (n != widget.data.stars) widget.onPick(n, speed);
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data, on = d.onPick != null;
    Widget row = Row(mainAxisSize: MainAxisSize.min, children: [
      for (var n = 1; n <= 5; n++)
        MouseRegion(
          onEnter: on ? (_) => _hold(n) : null,
          onExit: on ? (_) => _hold(0) : null,
          child: Touch(
            label: t('motion.starsOf', {'n': n}), selected: d.stars == n, radius: 20, //
            onTap: on ? () => widget.onPick(n == d.stars ? 0 : n, 0) : null,
            onDown: (_) => _hold(n), onUp: (_) => _hold(0), onCancel: () => _hold(0),
            child: const SizedBox.square(dimension: StarRow.cell),
          ),
        ),
    ]);
    if (on) {
      row = CallbackShortcuts(
        bindings: {
          for (final k in const [LogicalKeyboardKey.arrowRight, LogicalKeyboardKey.arrowUp]) SingleActivator(k): () => _key(1),
          for (final k in const [LogicalKeyboardKey.arrowLeft, LogicalKeyboardKey.arrowDown]) SingleActivator(k): () => _key(-1),
        },
        child: GestureDetector(
          onHorizontalDragStart: (e) {
            _slid = d.stars;
            _last = e.localPosition.dx;
            _slide(e.localPosition, e.sourceTimeStamp);
          },
          onHorizontalDragUpdate: (e) => _slide(e.localPosition, e.sourceTimeStamp),
          onHorizontalDragEnd: (_) => _hold(0),
          onHorizontalDragCancel: () => _hold(0),
          child: row,
        ),
      );
    }
    return Semantics(container: true, explicitChildNodes: true, label: d.label ?? t('motion.stars'), value: t('motion.ofFive', {'n': d.stars}), child: row);
  }
}

import 'dart:math';

import '../../data/lang.dart';
import '../kit.dart';
import '../manga/small.dart' show freshWord;
import 'paint.dart';

final cartoonButton = Control(
  Style.cartoon,
  'button',
  words: ['bop'],
  skins: [Skin<ButtonData>(CartoonButton.new)],
  film: Film(
    (toy) => ButtonData(t('motion.film.surprise'), () => toy.count++, look: switch (toy.role) { FxRole.listen => Look.listen, FxRole.danger => Look.danger, _ => Look.filled }),
    acts: tap(.05, hold: .3),
    shots: const [0, .1, .16, .22, .34, .4, .46, .56, .9, 1.5, 2.6, 3.62, 3.7, 4.4],
    size: const Size(300, 280),
    width: 240,
  ),
);

/// A fellow under a dome who sits on the button. Pressing him brings a gloved fist down on his head, and it stays there
/// for as long as he is held. Let go, he springs up taller than he was, dazed, with birds round his bandage, until he
/// shakes it off. Before that he sees the fist coming.
class CartoonButton extends StatefulWidget {
  const CartoonButton(this.data, {super.key});
  final ButtonData data;
  @override
  State<CartoonButton> createState() => _CartoonButtonState();
}

/// Where he sits: [u] is one unit of the original's page, whose floor is at [_floor] and whose middle is [x].
class _Seat {
  const _Seat(this.u, this.x, this.floor, {this.small = false});
  final double u, x, floor;
  final bool small;
}

class _CartoonButtonState extends State<CartoonButton> with FxControl, Painted {
  static const _wide = 150.0, _idle = _wide * 345 / 400, _flatWide = _wide * 1.07, _flatHigh = _flatWide * 188 / 400, _daze = 62.0, _over = 96.0;

  // Each arm is a spring: 0 rests on the floor, 1 is flung up. They are tuned a little differently, so they never move
  // as a pair.
  final _arms = [Spring(0, 210, 11), Spring(0, 170, 9.5)], _plate = Spring(0, 620, 17);
  final _gaze = Gaze();

  /// Drawings since the finger came down and since it was let go. [_hits] is how often he was hit before he recovered.
  double _a = 99, _b = _over, _late = 0;
  bool _held = false, _said = true;
  int _hits = 0, _side = -1;
  double _seed = 0;
  _Seat _seat = const _Seat(.56, 0, 0);

  ButtonData get d => widget.data;
  @override
  FxRole get role => d.look.role;
  @override
  ArtBook get book => ArtBook.cartoon;
  @override
  List<String> get pictures => const ['bop-0', 'bop-1', 'bop-2', 'bird-0', 'bird-1', 'spark', 'palm', 'fist'];

  bool get _hit => _a >= 2 && _b < 1;
  bool get _dazed => !_hit && _b >= 1 && _b < _daze;

  void _down(Offset at) {
    _gaze.watch(Offset(_seat.x, _seat.floor - _idle * _seat.u * .6), Offset(_seat.x, -60));
    _held = true;
    _said = false;
    _hits = _b < _daze ? _hits + 1 : 1;
    _side = _hits.isOdd ? -1 : 1;
    _seed = rnd(1000);
    _a = lively ? 0 : 99;
    _b = -99;
    wake();
  }

  /// The fist stays down long enough to be seen, however short the tap was.
  void _up(Offset _) {
    if (!_held) _down(Offset.zero);
    _held = false;
    _late = max(0, 5 - _a);
    _b = lively ? -_late : _over;
    if (!lively) _said = true;
    wake();
  }

  /// The finger slid off: nothing was pressed, so nothing hurt much.
  void _cancel() {
    _held = false;
    if (_a < 2) {
      _a = 99;
      _said = true;
      _b = _over;
    } else {
      _b = _daze - 14;
    }
    _gaze.rest();
    wake();
  }

  void _hover(Offset? at) {
    if (!lively || _dazed || _held) return;
    at == null ? _gaze.rest() : _gaze.watch(Offset(_seat.x, _seat.floor - _idle * _seat.u * .65), at);
    wake();
  }

  void _bop() {
    _said = true;
    final power = strike(), s = _seat;
    _plate.x = .9;
    Haptic.beat();
    if (power == 0) return;
    final head = Offset(s.x, s.floor - _flatHigh * s.u);
    shout(head);
    if (freshWord() || power > 1) front.sfx('bop', s.small ? Offset(s.x + 40, -22) : Offset(s.x - _side * 96, s.floor - 104), or: Offset(s.x + 70, box!.height + 30), size: s.small ? 62 : 116, rot: -_side * .06 + rnd(-.05, .05), life: .62);
  }

  @override
  bool move(double dt) {
    final was = _b;
    if (_a < 99) _a = min(99, _a + dt * fps);
    if (!_held && _b < _over) _b = min(_over, _b + dt * fps);
    if (!lively) {
      _b = _over;
      _a = 99;
      _said = true;
    }
    if (!_said && _a >= 2) _bop();
    if (was < _daze && _b >= _daze && lively) {
      // He shakes his head and is himself again.
      _gaze
        ..rest()
        ..blink(.12);
      front.ticks(Offset(_seat.x, _seat.floor - _idle * _seat.u * 1.02), dir: -pi / 2, n: 5, r: 6, len: 10, fan: .5);
    }
    if (was < _daze + 16 && _b >= _daze + 16) _gaze.blink();
    for (final s in _arms) {
      s
        ..to = _hit ? 1 : 0
        ..step(dt);
    }
    _plate
      ..to = _hit ? .55 : 0
      ..step(dt);
    _gaze.step(dt);
    return _a < 99 || (!_held && _b < _over) || !_plate.rests || !_gaze.rests || _arms.any((s) => !s.rests);
  }

  void _paint(Canvas c, Size size, A4Colors theme) {
    final s = _seat, art = this.art;
    if (art == null) return;
    c
      ..save()
      ..translate(s.x, s.floor + _plate.x * 3)
      ..scale(s.u);
    Toon.draw(c, art, dark: theme.dark, edge: min(3.4, 1.7 / s.u), draw: _draw);
    c.restore();
  }

  /// His own page: the floor is at 0 and his middle at 0.
  void _draw(Toon t) {
    final a = _a, b = _b, hit = _hit, dazed = _dazed, top = 8 - _flatHigh, still = b >= _over && a >= 99;
    final time = (b < 0 ? a : b) / fps, calm = still ? 0.0 : 1 - span(b, _daze + 10, _over), k = still ? 0.0 : ringing(b - 1), bob = still || hit ? 0.0 : beat(time) * calm, off = d.onTap == null;
    // What is left of the daze when it wears off.
    final shake = b >= _daze && !still ? sin((b - _daze) * 1.5) * exp(-(b - _daze) / 5) : 0.0;

    // His own arms: hands flat on the button and patting it, flung up when he is hit, loose and swaying in his daze.
    final hands = <void Function()>[];
    if (!off) {
      for (final (i, s) in _arms.indexed) {
        final side = i == 0 ? -1.0 : 1.0, p = s.x, pat = still || hit || dazed ? 0.0 : pow(beat(time, i * .5), 3) * calm, sway = dazed ? sin(time * 2.6 + i * 2) : 0.0;
        final hx = lerp(98, 114, p) - (dazed ? 6 : 0) + sway * 5, hy = min(-3.0, lerp(-5, -64, p) - pat * 5), bend = (s.v * 2.2).clamp(-16.0, 16.0) + sway * 6 + (dazed ? 8 : 0);
        final turn = -side * (lerp(.55, -.45, p.clamp(-.2, 1.3)) - pat * .25 + (dazed ? .35 + sway * .12 : 0)), way = t.reach(side * 44, -11, side * hx, hy, sag: -side * (9 + bend), w: 30, turn: turn);
        hands.add(() => t.hand('palm', side * hx, hy, way, w: 30, inward: -side));
      }
    }
    if (hit) {
      final give = a < 5 ? 1 - .12 * (5 - a) / 3 : 1.0;
      t.place('bop-1', 0, 0, _flatWide, sy: give, sx: 2 - give);
    } else {
      final sy = (dazed ? 517 / 536 : 1) * (1 + .3 * k + .035 * bob * (dazed ? .3 : 1)), sx = 1 - .13 * k - .012 * bob, rot = dazed ? sin(time * 3.1) * .035 : shake * .09, x = shake * 5, name = dazed ? 'bop-2' : 'bop-0';
      t.place(name, x, 0, _wide, sx: sx, sy: sy, rot: rot);
      if (!dazed) t.eyes(name, x, 0, _wide, off ? _asleep : _gaze, sx: sx, sy: sy, rot: rot);
    }
    for (final h in hands) {
      h();
    }

    // Birds come round his head, more of them the more often he was hit. They arrive a size too big and leave by shrinking.
    if (dazed) {
      final q = b - 1, left = _daze - b, size = left < 4 ? left / 4 : const [.3, .8, 1.2, 1.0][min(3, q ~/ 2)], n = min(5, 2 + _hits), f = (time * fps).floor(), turn = hash(_seed) < .5 ? 1.0 : -1.0;
      final flock = [for (var i = 0; i < n; i++) (i, cos(time * 5.2 * turn + i * tau / n + _seed), sin(time * 5.2 * turn + i * tau / n + _seed))]..sort((u, v) => u.$3.compareTo(v.$3));
      for (final (i, x, y) in flock) {
        final back = y * turn < 0;
        t.place((f ~/ 3 + i).isOdd ? 'bird-1' : 'bird-0', 2 + x * 52, -_idle * (1 + .3 * k) - 20 + y * 10, (30 + y * 4) * size, flip: !back, rot: x * .25 * (back ? 1 : -1));
      }
    }

    // The fist: two drawings to arrive, it rests while he is held, and leaves the way it came.
    if (a < 99 && b < 4) {
      // All of that long arm: it comes from over the edge of the screen.
      final far = -max(250.0, (_seat.floor + (spot?.dy ?? 0)) / _seat.u + 30);
      final y = a < 2 ? lerp(-260, top - 40, a / 2) : (b < 0 ? top - 40 + (a < 4 ? 3 : 0) : top - 40 - (b + 1) * 62);
      t.arm('fist', _side * (84 - (far + 250) * .3), far, 6.0 * -_side, y, sag: _side * -26 * far / -250, w: 62, to: pi / 2, inward: _side.toDouble());
    }
    if (a >= 2 && a < 12) t.burst('spark', 0, top + 14, (a - 2) / 9, 4 + _hits.clamp(1, 4), r0: 50, r1: 112, size: 26, a0: -pi * .94, a1: -pi * .06, seed: _seed);
    if (a >= 2 && a < 7) t.ticks(0, top + 20, 9, 84 + a * 2, 98 + a * 3, a0: -pi * .98, a1: -pi * .02, seed: _seed + a ~/ 2);
  }

  static final _asleep = Gaze()
    ..blink(9)
    ..step(1);

  @override
  Widget build(BuildContext context) {
    final c = context.c, on = d.onTap != null;
    final (fill, ink) = d.paint(c);
    final solid = fill ?? (c.dark ? c.surface3 : c.surface);
    final grown = MediaQuery.textScalerOf(context).scale(14) / 14;
    return LayoutBuilder(builder: (context, room) {
      final plate = 44.0, small = room.maxHeight < 84 + 44 * grown || room.maxWidth < 150, head = small ? 0.0 : 86.0;
      final face = Padding(
        padding: EdgeInsets.fromLTRB(small ? 62 : 22, small ? 0 : 9, small ? 20 : 22, small ? 0 : 9),
        child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
          if (d.icon != null && !small) ...[A4Icon(d.icon!, size: 18, color: ink), const SizedBox(width: 8)],
          Flexible(child: Text(d.label, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: T.labelL.copyWith(color: ink, fontWeight: FontWeight.w700))),
        ]),
      );
      return MouseRegion(
        onHover: (e) => _hover(e.localPosition),
        onExit: (_) => _hover(null),
        child: Touch(
          label: d.label,
          radius: plate / 2,
          onTap: d.onTap,
          onDown: _down,
          onUp: _up,
          onCancel: _cancel,
          child: CustomPaint(
            painter: FxPainter((canvas, size) {
              _seat = small ? _Seat(.26, 31, size.height - 8, small: true) : _Seat(.64, size.width / 2, head + 6);
              _bar(canvas, Rect.fromLTRB(0, head, size.width, size.height), solid, c, on);
              _paint(canvas, size, c);
            }, frame),
            child: Padding(
              padding: EdgeInsets.only(top: head),
              child: ListenableBuilder(
                listenable: frame,
                builder: (context, child) => Transform.translate(offset: Offset(0, _plate.x * 3), child: child),
                child: ConstrainedBox(constraints: BoxConstraints(minHeight: plate, minWidth: min(room.maxWidth, d.expand && room.hasBoundedWidth ? room.maxWidth : (small ? 0 : 168))), child: Center(widthFactor: d.expand ? null : 1, heightFactor: 1, child: face)),
              ),
            ),
          ),
        ),
      );
    });
  }

  /// The button he sits on. It gives way with him.
  void _bar(Canvas c, Rect r, Color fill, A4Colors theme, bool on) {
    final give = _plate.x * 3, box = RRect.fromRectAndRadius(Rect.fromLTRB(r.left + 1.5 - give * .8, r.top + 1.5 + give, r.right - 1.5 + give * .8, r.bottom - 1.5), Radius.circular(r.height / 2));
    if (theme.dark) c.drawRRect(box, pen(Art.cream, 5.6));
    c
      ..drawRRect(box, flat(fill))
      ..drawRRect(box, pen(toonInk, 2.4));
  }
}

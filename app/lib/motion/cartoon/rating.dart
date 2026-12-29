import 'dart:math';

import 'package:flutter/services.dart';

import '../../data/lang.dart';
import '../kit.dart';
import 'paint.dart';

final cartoonRating = Control(
  Style.cartoon,
  'rating',
  words: ['pon'],
  skins: [Skin<RateData>(CartoonRating.new)],
  film: Film(
    (toy) => RateData(toy.index, (n) => toy.index = n, label: t('motion.stars'), role: toy.role),
    start: (toy) => toy.index = 1,
    pose: (toy) => toy.index = 3,
    acts: [...tap(.05, x: .9, hold: .1), ...tap(2.4, x: .3, hold: .08)],
    shots: const [0, .14, .2, .28, .38, .5, .62, .72, .9, 1.3, 2.3, 2.54, 2.62, 3.4],
    size: const Size(300, 230),
  ),
);

/// Five stars in a chorus line. Those that were given laugh, throw their fists up and kick in time; the rest are asleep.
/// They wake one after another, and when all five are up the whole line jumps. A finger can also slide along them.
class CartoonRating extends StatefulWidget {
  const CartoonRating(this.data, {super.key});
  final RateData data;
  @override
  State<CartoonRating> createState() => _CartoonRatingState();
}

class _CartoonRatingState extends State<CartoonRating> with FxControl, Painted {
  // The original's page from the fists down to the floor; a star is 56 wide.
  static const _top = 74.0, _floor = 192.0, _high = 122.0, _star = 56.0, _tall = _star * 144 / 150, _mid = 124.0, _cell = 46.0, _over = 72.0;
  final _stir = [for (var i = 0; i < 5; i++) Spring(0, 480, 17)];
  late int _n = widget.data.stars, _was = _n;
  int _held = 0, _slid = 0;
  double _k = _over, _seed = 0, _big = 1, _u = _cell / 51;
  bool _said = true, _all = true;

  RateData get d => widget.data;
  @override
  FxRole get role => d.role;
  @override
  ArtBook get book => ArtBook.cartoon;
  @override
  List<String> get pictures => const ['star-0', 'star-1', 'spark', 'fist', 'shoe'];

  @override
  void didUpdateWidget(CartoonRating old) {
    super.didUpdateWidget(old);
    if (d.stars != _n) _turn(d.stars);
  }

  void _turn(int n) {
    _was = _n;
    _n = n;
    _seed = rnd(1000);
    _k = lively ? 0 : _over;
    _big = lively ? strike() : 1;
    _said = !lively || n <= _was;
    _all = !lively || n < 5 || n <= _was;
    if (n < _was) Haptic.tick();
    wake();
  }

  void _pick(int n) {
    if (n != _n) _turn(n);
    d.onPick!(n);
  }

  void _hold(int n) {
    if (n == _held) return;
    _held = n;
    for (final (i, s) in _stir.indexed) {
      s.to = i < n && i >= _n || i == n - 1 ? 1 : 0;
    }
    wake();
  }

  void _slide(double x) {
    final n = x < -10 ? 0 : (x / _cell).floor().clamp(0, 4) + 1;
    if (n == _slid) return;
    _slid = n;
    _hold(n);
    if (n != _n) _pick(n);
  }

  /// Drawings since star [i] woke, if it was woken by the last pick.
  double _age(int i) => _k - (i >= _was ? (i - _was) * 3 : 0);

  void _pop() {
    Haptic.beat();
    final x = (_n - .5) * _cell;
    shout(Offset(x, 20));
    front.sfx('pon', Offset(x.clamp(50, _cell * 5 - 50), -26), or: Offset(x, box!.height + 26), size: 84, rot: .06 + rnd(-.05, .05), life: .55);
  }

  @override
  bool move(double dt) {
    if (!lively) _k = _over;
    _k = min(_over, _k + dt * fps);
    if (!_said && _age(_n - 1) >= 0) {
      _said = true;
      _pop();
    }
    if (!_all && _k >= _leap) {
      _all = true;
      Haptic.beat();
      front.kira(Offset(_cell * rnd(1, 4), -4), r: 12, life: .5);
      after(.12, () => front.kira(Offset(_cell * rnd(.2, 4.8), -14), r: 8, life: .5));
    }
    for (final s in _stir) {
      s.step(dt);
    }
    return _k < _over || _stir.any((s) => !s.rests);
  }

  /// When five are up, all of them leap together.
  double get _leap => (5 - _was) * 3 + 9;

  /// They were painted yellow, and a yellow star is one that was given. So the sleepers lose most of their colour.
  static final _pale = Paint()
    ..filterQuality = FilterQuality.medium
    ..colorFilter = () {
      List<double> row(int own, double tint) => [for (final (i, l) in const [.3, .59, .11].indexed) l * .74 * tint + (i == own ? .26 : 0), 0, 0];
      return ColorFilter.matrix([...row(0, .96), ...row(1, .95), ...row(2, 1.06), 0, 0, 0, 1, 0]);
    }();

  void _asleep(Toon t, double x, int i, double time, bool still, double sink) {
    final stir = _stir[i].x, breath = still ? 0.0 : sin(time * 1.8 + i) * .02, foot = _mid + 32 + _tall / 2;
    final w = _star * .92, sx = 1 - breath + .1 * sink + .1 * stir, sy = 1 + breath - .16 * sink - .15 * stir, rot = (i.isOdd ? 1 : -1) * .06;
    if (t.under) {
      t.place('star-1', x, foot, w, sx: sx, sy: sy, rot: rot);
    } else {
      final h = w / t.art.drawing('star-1').aspect;
      t.c
        ..save()
        ..translate(x, foot)
        ..rotate(rot)
        ..scale(sx, sy);
      t.art.draw(t.c, 'star-1', Rect.fromLTWH(-w / 2, -h, w, h), paint: _pale);
      t.c.restore();
    }
    t.snore(x + 13, foot - 50, time + i * .74, n: 2, size: 10, far: 20, still: still);
  }

  void _draw(Toon t, double across) {
    final k = _k, still = k >= _over, calm = still ? 0.0 : 1 - span(k, 50, _over), time = k / fps, leap = _n == 5 && _was < 5 && !still ? k - _leap : -1.0;
    double x(int i) => (i + .5) * across;
    // First the strokes round those who wake, so that they never lie on a neighbour's face.
    if (!still) {
      for (var i = _was; i < _n; i++) {
        final age = _age(i);
        if (age >= 0 && age < 8) t.ticks(x(i), _mid, 8, 32 + age, 36 + (3 + age * 2) * _big, lw: 2.2, seed: _seed + i * 7 + age ~/ 2);
      }
      if (leap >= 0) t.burst('spark', across * 2.5, _mid - 6, leap / 12, 9, r0: 40, r1: 150, size: 22, a0: -pi * 1.02, a1: pi * .02, seed: _seed);
    }
    for (var i = 0; i < 5; i++) {
      final lit = i < _n, fresh = lit && i >= _was && !still, age = _age(i);
      if (!lit || fresh && age < 0) {
        _asleep(t, x(i), i, time, still, !lit && i < _was && !still ? max(0, ringing(k, 8, 1.2, 2.4)) : 0);
        continue;
      }
      final jump = leap >= 0 && leap < 9 ? sin(pi * leap / 9) * 16 : 0.0, land = leap >= 9 ? ringing(leap - 9, 10) : 0.0;
      final bob = beat(time, i * .5) * calm * (leap >= 0 && leap < 14 ? 0 : 1), pop = fresh ? ringing(age, 12) * min(1.15, _big) : 0.0, kick = leap >= 0 && leap < 14 ? 0.0 : sin(time * pi * 2.1 + i * pi) * calm, y = _mid - bob * 6 - jump + land * 4;
      final s = 1 + .34 * pop, hip = y + _tall * .17, stir = _stir[i].x, sx = s * (1 - .03 * bob + .07 * stir + .08 * land), sy = s * (1 + .04 * bob - .1 * stir - .1 * land + jump * .004);
      for (final way in const [-1.0, 1.0]) {
        final q = max(0.0, kick * -way), foot = _floor - 8 - q * 16 - jump * 1.1;
        t.leg(x(i) + way * 8, hip, x(i) + way * (11 + q * 12 + jump * .3), foot, sag: way * 3, w: 22, dir: way, rot: q * .6);
      }
      for (final way in const [-1.0, 1.0]) {
        t.arm('fist', x(i) + way * _star * .22, y - 3, x(i) + way * _star * .44, y - _tall * .42 - bob * 3 - jump * .3 + land * 5, sag: way * 4, w: 17);
      }
      t.place('star-0', x(i), y + _tall / 2, _star, sx: sx, sy: sy);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.c, on = d.onPick != null;
    return LayoutBuilder(builder: (context, room) {
      _u = min(_cell / 51, room.maxHeight / _high);
      final u = _u;
      Widget row = Row(mainAxisSize: MainAxisSize.min, children: [
        for (var n = 1; n <= 5; n++)
          MouseRegion(
            onEnter: on ? (_) => _hold(n) : null,
            onExit: on ? (_) => _hold(0) : null,
            child: Touch(
              label: t('motion.starsOf', {'n': n}), selected: d.stars == n, radius: 20, //
              onTap: on ? () => _pick(n == d.stars ? 0 : n) : null,
              onDown: (_) => _hold(n), onUp: (_) => _hold(0), onCancel: () => _hold(0),
              child: SizedBox(width: _cell, height: _high * u),
            ),
          ),
      ]);
      if (on) {
        row = CallbackShortcuts(
          bindings: {
            for (final (by, keys) in const [(1, [LogicalKeyboardKey.arrowRight, LogicalKeyboardKey.arrowUp]), (-1, [LogicalKeyboardKey.arrowLeft, LogicalKeyboardKey.arrowDown])])
              for (final key in keys)
                SingleActivator(key): () {
                  final n = (d.stars + by).clamp(0, 5);
                  if (n != d.stars) _pick(n);
                },
          },
          child: GestureDetector(
            onHorizontalDragStart: (e) {
              _slid = d.stars;
              _slide(e.localPosition.dx);
            },
            onHorizontalDragUpdate: (e) => _slide(e.localPosition.dx),
            onHorizontalDragEnd: (_) => _hold(0),
            onHorizontalDragCancel: () => _hold(0),
            child: row,
          ),
        );
      }
      return Semantics(
        container: true,
        explicitChildNodes: true,
        label: d.label ?? t('motion.stars'),
        value: t('motion.ofFive', {'n': d.stars}),
        // On something narrower than five fingers it gets smaller as a whole.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: CustomPaint(
            painter: FxPainter((c, size) {
              final art = this.art;
              if (art == null) return;
              c
                ..save()
                ..scale(u)
                ..translate(0, -_top);
              Toon.draw(c, art, dark: theme.dark, edge: min(3.4, 1.7 / u), draw: (t) => _draw(t, _cell / u));
              c.restore();
            }, frame),
            child: row,
          ),
        ),
      );
    });
  }
}

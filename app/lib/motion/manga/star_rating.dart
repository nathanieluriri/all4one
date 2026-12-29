import 'dart:math';

import '../../data/lang.dart';
import '../kit.dart';
import 'stars.dart';

final mangaStarRating = Control(
  Style.manga,
  'star-rating',
  words: ['shakin', 'kiraan'],
  skins: [Skin<RateData>(MangaStarRating.new)],
  film: Film(
    (toy) => RateData(toy.index, (n) => toy.index = n, label: t('motion.stars'), role: toy.role),
    acts: [...tap(.05, x: .88, hold: .15), ...tap(2.2, x: .5, hold: .07)],
    pose: (toy) => toy.index = 4,
    shots: const [0, .16, .22, .28, .36, .44, .5, .6, .85, 1.2, 2.32, 2.45],
    size: const Size(330, 220),
  ),
);

/// A pill with five stars. Under a finger they load up and wind sweeps below them; the pick is cut in with a Z, and
/// five stars end in a gleam shaped like a cross.
class MangaStarRating extends StatefulWidget {
  const MangaStarRating(this.data, {super.key});
  final RateData data;
  @override
  State<MangaStarRating> createState() => _MangaStarRatingState();
}

class _MangaStarRatingState extends State<MangaStarRating> with FxControl {
  static const _cell = StarRow.cell, _pad = 8.0, _high = 50.0, _wide = _cell * 5 + _pad * 2;
  final _stars = [for (var i = 0; i < 5; i++) StarPose()];
  final _squash = Spring(1, 500, 15), _pop = Spring(1, 360, 13), _lean = Spring(0, 260, 10);
  late int _shown = widget.data.stars;
  int _held = 0, _run = 0;

  @override
  FxRole get role => widget.data.role;

  @override
  void initState() {
    super.initState();
    _light(_shown);
  }

  @override
  void didUpdateWidget(MangaStarRating old) {
    super.didUpdateWidget(old);
    if (widget.data.stars == _shown) return;
    _run++;
    _light(_shown = widget.data.stars);
  }

  void _light(int n) {
    for (final (i, s) in _stars.indexed) {
      s.lit = i < n;
    }
  }

  @override
  bool move(double dt) {
    for (final s in [_squash, _pop, _lean]) {
      s.step(dt);
    }
    for (final (i, s) in _stars.indexed) {
      s.size.to = i < _held && !s.lit ? 1.08 : 1;
      s.step(dt);
    }
    return !(_squash.rests && _pop.rests && _lean.rests && _stars.every((s) => s.rests));
  }

  Offset _at(int i) => Offset(_pad + (i + .5) * _cell, _high / 2);
  static const _mid = Offset(_wide / 2, _high / 2);

  void _hold(int n) {
    if (n == _held) return;
    _held = n;
    if (n > 0) {
      _stars[n - 1].size.x = 1.22;
      if (lively && n > _shown) _wind(n);
    }
    wake();
  }

  /// A curved gust below the pill, as far as the star that is being offered.
  void _wind(int n) {
    final p = colors, x = _mid.dx, y = _mid.dy, hw = _wide * .56, reach = .4 + .12 * n;
    rear.add(.26, (c, k, t) {
      final head = out(clamp01(k / .34)), tail = inn(clamp01((k - .3) / .7));
      if (head - tail < .04) return;
      final deep = 1 - tail * .7, to = x - hw * 1.05 + hw * 2.1 * reach * head;
      final gust = Path()
        ..moveTo(x - hw * 1.05, y + 4)
        ..cubicTo(x - hw * .92, y + 4 + 50 * deep, to - hw * .5, y + 4 + 52 * deep, to, y + 2)
        ..cubicTo(to - hw * .6, y + 4 + 36 * deep, x - hw * .72, y + 4 + 34 * deep, x - hw * 1.05, y + 4)
        ..close();
      c
        ..drawPath(gust, flat(p.shade))
        ..drawPath(gust, pen(p.ink, 1.8 * deep));
    }, loud: true);
  }

  void _pick(int n, double speed) {
    final was = _shown, run = ++_run, power = lively ? strike() : 0.0;
    _shown = n;
    widget.data.onPick!(n);
    _held = 0;
    _light(n);
    wake();
    if (power == 0) return;
    if (n < was) return _drop(n, was);
    Haptic.beat();
    _squash.x = .8;
    _pop.x = 1.12;
    _lean.x = rnd(2, 3.5) * (_run.isOdd ? 1 : -1) * power;
    for (var i = 0; i < n; i++) {
      _stars[i]
        ..size.x = 1.32
        ..lean.x = rnd(-14, 14)
        ..flash = i >= was ? .05 : 0;
    }
    // The cut goes over what was picked, and no further.
    final from = _at(0).dx - 22, to = _at(n - 1).dx + 22, mid = Offset((from + to) / 2, _mid.dy), full = n == 5, f = front.sized(1 + min(.2, speed / 6000));
    f
      ..zSlash(mid, w: max(96, to - from + 24), h: 62, life: .26)
      ..sfx('shakin', Offset(mid.dx, -36), or: Offset(mid.dx, _high + 36), size: full ? 122 : 104, rot: -.09, life: full ? .24 : .75);
    shout(mid, true);
    after(.2, () => run == _run ? _stamp(n) : null);
  }

  /// The second beat: the stars are pressed in, and the last one gleams.
  void _stamp(int n) {
    final tip = _at(n - 1);
    _squash.x = .86;
    _pop.x = n == 5 ? 1.14 : 1.05;
    for (var i = 0; i < n; i++) {
      final far = n - 1 - i;
      _stars[i]
        ..size.x = far == 0 ? 1.4 : 1.12
        ..push.x = -7 / (far + 1);
    }
    wake();
    if (n < 5) {
      front.kira(tip + const Offset(13, -17), r: 24, life: .45);
    } else {
      Haptic.beat();
      shout(tip);
      front
        ..starNova(tip + const Offset(4, 0), r: 92, life: .42)
        ..puff(const Offset(4, _high + 8), size: 16, n: 4, v: const Offset(-34, 10), life: .55)
        ..puff(const Offset(_wide + 2, _high + 6), size: 10, n: 3, v: const Offset(24, 10), life: .5)
        ..shards(const Offset(_wide * .3, _high + 2), n: 4, speed: 170, size: 6, dir: 2, arc: 1.8, grav: 160, life: .5)
        ..shards(const Offset(_wide * .68, _high + 2), n: 4, speed: 170, size: 6, dir: 1.2, arc: 1.8, grav: 160, life: .55)
        ..sfx('kiraan', const Offset(_wide / 2 - 14, -38), or: const Offset(_wide / 2 - 14, _high + 40), size: 136, rot: -.08, life: .8);
      rear
        ..puff(const Offset(6, -6), size: 11, n: 3, v: const Offset(-20, -10), life: .5)
        ..puff(const Offset(_wide - 2, -8), size: 16, n: 4, v: const Offset(28, -16), life: .6);
    }
    after(.32, () => front.kira(const Offset(_wide - 4, -8), r: 14, life: .8));
    after(.38, () => front.kira(const Offset(_wide + 11, 5), r: 8.5, life: .65));
  }

  /// Stars that are taken back fall out of the pill.
  void _drop(int n, int was) {
    Haptic.tick();
    _squash.x = .9;
    for (var i = n; i < was; i++) {
      _stars[i]
        ..size.x = 1.2
        ..lean.x = rnd(-20, 20);
      final at = _at(i), p = colors, spin = rnd(-5, 5), vx = rnd(-26, 26), wait = (was - 1 - i) * .03, fill = role.main(context.c);
      front.add(.5 + wait, (c, _, t) {
        final u = t - wait, k = clamp01(u / .5), s = 13.5 * fall(k, .35);
        if (u < 0 || s < .5) return;
        c
          ..translate(at.dx + vx * u, at.dy - 60 * u + 420 * u * u)
          ..rotate(spin * onTwos(u))
          ..scale(s)
          ..drawPath(starShape, pen(p.ink, 4.4 / s))
          ..drawPath(starShape, flat(fill));
      });
      front.puff(at + const Offset(0, 24), size: 5.5, n: 3, v: Offset(vx, 12), life: .45);
    }
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, p = colors;
    return staged(ListenableBuilder(
      listenable: frame,
      builder: (context, child) => Transform(
        transform: Matrix4.rotationZ(_lean.x * pi / 180)..scaleByDouble((1 + (1 - _squash.x) * .2) * _pop.x, _squash.x * _pop.x, 1, 1),
        alignment: Alignment.center,
        transformHitTests: false,
        child: child,
      ),
      child: Container(
        height: _high,
        padding: const EdgeInsets.symmetric(horizontal: _pad - 2),
        decoration: mangaCard(c, p, radius: _high / 2, shadow: const Offset(3.5, 4.5)),
        child: CustomPaint(
          painter: FxPainter((canvas, size) {
            for (final (i, s) in _stars.indexed) {
              s.paint(canvas, Offset((i + .5) * _cell, size.height / 2), 13.5, c, p, role, held: i < _held, line: 2.4);
            }
          }, frame),
          child: Center(widthFactor: 1, child: StarRow(widget.data, onPick: _pick, onHold: _hold)),
        ),
      ),
    ));
  }
}

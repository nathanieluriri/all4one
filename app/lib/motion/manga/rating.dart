import 'dart:math';

import '../../data/lang.dart';
import '../kit.dart';
import 'stars.dart';

final mangaRating = Control(
  Style.manga,
  'rating',
  words: ['pon'],
  skins: [Skin<RateData>(MangaRating.new)],
  film: Film(
    (toy) => RateData(toy.index, (n) => toy.index = n, label: t('motion.stars'), role: toy.role),
    acts: [...tap(.05, x: .9, hold: .07), ...tap(2, x: .5, hold: .07)],
    pose: (toy) => toy.index = 3,
    shots: const [0, .16, .24, .3, .36, .44, .56, .8, 1.2, 2.12, 2.2, 2.5],
    size: const Size(310, 210),
  ),
);

/// Five stars that light up one after the other. The last one pops in a fan of wedges; the fifth blows up behind
/// itself and knocks the others aside. Fewer stars go out from the right, each with a little dust.
class MangaRating extends StatefulWidget {
  const MangaRating(this.data, {super.key});
  final RateData data;
  @override
  State<MangaRating> createState() => _MangaRatingState();
}

class _MangaRatingState extends State<MangaRating> with FxControl {
  static const _cell = StarRow.cell;
  final _stars = [for (var i = 0; i < 5; i++) StarPose()];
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
  void didUpdateWidget(MangaRating old) {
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
    for (final (i, s) in _stars.indexed) {
      s.size.to = i < _held ? (i == _held - 1 ? .8 : .92) : 1;
      s.step(dt);
    }
    return _stars.any((s) => !s.rests);
  }

  void _hold(int n) {
    _held = n;
    wake();
  }

  void _pick(int n, double speed) {
    final was = _shown, run = ++_run, power = lively ? strike() : 0.0;
    _shown = n;
    widget.data.onPick!(n);
    if (power == 0) {
      _light(n);
      return wake();
    }
    Haptic.tick();
    _light(min(was, n) + (n > was ? 1 : 0));
    // A quick finger throws more.
    final double by = 1 + min(.25, speed / 6000);
    for (var i = min(was, n); i < max(was, n); i++) {
      final up = n > was;
      after(up ? (i - was) * .048 : (was - 1 - i) * .035, () {
        if (run != _run) return;
        up ? _on(i, i == n - 1, n, by) : _off(i);
      });
    }
    wake();
  }

  Offset _at(int i) => Offset((i + .5) * _cell, _cell / 2);

  void _on(int i, bool last, int n, double by) {
    final at = _at(i), full = n == 5;
    _stars[i]
      ..lit = true
      ..flash = last ? .07 : .034
      ..pop(last ? .3 : .42);
    wake();
    front
      ..puff(at + const Offset(-13, 17), size: 4.5, n: 2, v: Offset(-rnd(14, 24), rnd(-4, 6)), life: .42)
      ..puff(at + const Offset(12, 18), size: rnd(3, 4.5), n: 2, v: Offset(rnd(12, 20), rnd(-4, 6)), life: .36);
    if (!last) return Haptic.tick();
    Haptic.beat();
    final f = front.sized(by), fan = tau / 9;
    f
      ..ticks(at, dir: -pi / 2 + rnd(-.12, .12), n: 9, r: 21, len: full ? 28 : 18, fan: fan, life: .55)
      ..sfx('pon', at + const Offset(18, -58), or: at + const Offset(18, 58), size: full ? 122 : 94, rot: .08, life: .9, look: WordLook.hollow);
    if (full) {
      shout(at);
      rear.sized(by).burst(at, r: 56, spikes: 13 + stage.random.nextInt(4), life: .44);
      f
        ..shards(at, n: 9, size: 6.5, speed: 220, arc: tau, life: .8)
        ..puff(at + const Offset(-30, 22), size: 8, n: 4, v: const Offset(-30, 10), life: .6)
        ..puff(at + const Offset(28, 20), size: 10, n: 4, v: const Offset(34, 6), life: .7);
    }
    for (var j = 0; j < 5; j++) {
      if (j == i) continue;
      final far = (j - i).abs(), kick = (full ? 11 : 4.5) / far * (j < i ? -1 : 1);
      _stars[j]
        ..push.x += kick
        ..lean.x += kick * 2.4;
    }
    after(.3, () => front.kira(at + const Offset(-20, -28), r: full ? 11 : 8));
    if (full) after(.42, () => front.kira(at + const Offset(24, -18), r: 7, life: .5));
  }

  void _off(int i) {
    _stars[i]
      ..lit = false
      ..size.x = 1.25
      ..lean.x = rnd(10, 18);
    wake();
    Haptic.tick();
    front
      ..puff(_at(i) + const Offset(0, 8), size: 6, n: 3, v: Offset(rnd(-8, 8), 14), life: .5)
      ..shards(_at(i), n: 2, size: 4, speed: 70, dir: pi / 2, arc: 1.6, life: .45);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, p = colors;
    return staged(CustomPaint(
      painter: FxPainter((canvas, _) {
        for (final (i, s) in _stars.indexed) {
          s.paint(canvas, _at(i), 14.5, c, p, role, held: i < _held);
        }
      }, frame),
      child: StarRow(widget.data, onPick: _pick, onHold: _hold),
    ));
  }
}

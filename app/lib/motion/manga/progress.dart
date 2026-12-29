import 'dart:math';

import '../../data/lang.dart';
import '../kit.dart';

final mangaProgress = Control(
  Style.manga,
  'progress',
  words: ['gogo', 'don'],
  skins: [Skin<ProgressData>(MangaProgress.new)],
  film: Film(
    (toy) => ProgressData(toy.value, label: t('motion.film.speech'), done: t('motion.film.ready'), height: 30, role: toy.role == FxRole.read ? FxRole.read : toy.role),
    acts: run(0, 6, 0, 1),
    pose: (toy) => toy.value = .62,
    shots: const [.6, 1.6, 2.8, 4.2, 5.6, 6.35, 6.5, 6.7, 7, 7.6],
    size: const Size(290, 270),
    width: 220,
    air: 50,
  ),
);

/// The cloud that rides on the leading edge of a bar.
class StormCloud {
  static const _shape = [
    (0.0, -.95, 1.0), (.78, -.55, .74), (-.72, -.78, .72), (.36, -1.7, .7), (-.4, -1.62, .62), (1.1, -1.32, .52), //
    (-1.18, -.28, .52), (.62, .3, .5), (-.86, .5, .52), (-1.5, .82, .38), (-2.05, 1.0, .24), (.16, .72, .4),
  ];
  final _lobes = [for (final (i, (x, y, r)) in _shape.indexed) (x: x + rnd(-.07, .07), y: y + rnd(-.07, .07), r: r * rnd(.93, 1.07), i: i, ph: rnd(tau), w: rnd(1.4, 2.6))];
  final _size = Spring(0, 90, 13), _lag = Spring(0, 120, 16);
  double _t = 0;
  bool get rests => _size.rests && _size.to == 0;

  /// [size] is that of its biggest lobe, and [pull] is how far a surge of the bar drags its top back.
  void step(double dt, double size, double pull) {
    _t += dt;
    _size
      ..to = size
      ..step(dt);
    _lag
      ..to = pull
      ..step(dt);
  }

  void paint(Canvas c, Offset at, FxColors p) {
    final s = _size.x;
    if (s < .6) return;
    blob(c, [
      for (final l in _lobes)
        (
          at + Offset(l.x + cos(_t * l.w * .7 + l.ph) * .1 - _lag.x * .8 * max(0, -l.y), l.y + sin(_t * l.w * .7 + l.ph) * .1) * s,
          // The lobes swell one after the other, so the whole seems to roll forward.
          l.r * s * (1 + .16 * sin(_t * l.w + l.ph)) * (.82 + .22 * sin(_t * 2.6 - l.i * .9)),
        ),
    ], p, lw: s < 9 ? 1.1 : 1.6, lx: 1, arcs: s > 6, deep: 1.7);
  }
}

class _Pebble {
  _Pebble(this.u);
  final double u, size = rnd(3.4, 5.6), ph = rnd(tau), turn = rnd(-.5, .5);
  final lift = Spring(0, 70, 7);
  late final path = poly([for (final (x, y) in const [(-1.0, .4), (-.5, -.8), (.5, -1.0), (1.0, .1), (.3, .9)]) Offset(x * rnd(.8, 1.2), y * rnd(.8, 1.2)) * size]);
}

/// A bar with a storm cloud on its leading edge. The box is only as high as the bar: the cloud stands out above it. From
/// a [ProgressData.height] of 24 there is room for the ground below it, with stones that lift off, and for the tag.
class MangaProgress extends StatefulWidget {
  const MangaProgress(this.data, {super.key});
  final ProgressData data;
  @override
  State<MangaProgress> createState() => _MangaProgressState();
}

class _MangaProgressState extends State<MangaProgress> with FxControl {
  final _cloud = StormCloud();
  final _pebbles = [for (final u in const [.14, .31, .5, .69, .87]) _Pebble(u)];
  final _tag = Spring(1, 500, 13), _rest = Spring(0, 160, 14), _tick = Spring(0, 260, 13);
  late double _p = widget.data.value ?? 0;
  late bool _over = _p >= 1;
  // It rumbles on the way, not for having got somewhere before anybody looked.
  late bool _said = _p >= .3;
  double _speed = 0, _torn = 0, _t = 0, _idle = 0;

  ProgressData get d => widget.data;
  @override
  FxRole get role => d.failed ? FxRole.danger : d.role;
  bool get _roomy => d.height >= 24;

  /// Sizes beside those of the original, whose bar is 38 high.
  double get _u => (d.height / 38 * 1.1).clamp(.4, 1.0);
  double get _big => (10 + 25 * sqrt(_p)) * _u;

  @override
  void initState() {
    super.initState();
    if (_over) _rest.x = _rest.to = _tick.x = _tick.to = 1;
    WidgetsBinding.instance.addPostFrameCallback((_) => wake());
  }

  @override
  void didUpdateWidget(MangaProgress old) {
    super.didUpdateWidget(old);
    final v = d.value ?? 0;
    if (v < _p) {
      _p = v;
      _said = _over = false;
    }
    if (v != old.data.value || d.failed != old.data.failed) {
      _idle = 0;
      wake();
    }
  }

  static const _in = 2.0;
  double _edge(double w) => _in + (w - _in * 2) * _p;

  @override
  bool move(double dt) {
    final was = _p, w = box?.width ?? 0, before = (_p * 100).floor(), goal = d.value ?? 0;
    _t += dt;
    if (!lively) {
      _p = goal;
      _over = _p >= 1;
    }
    // A jump of the value is still ridden: at least 12 and at most 90 per cent a second.
    if (_p < goal) _p = min(goal, _p + dt * ((goal - _p) * 3).clamp(.12, .9));
    _idle = _p == was ? _idle + dt : 0;
    if (dt > 0) _speed = lerp(_speed, (_p - was) / dt, min(1, dt * 8));
    if (!_over && _p >= 1) _finish(w);
    if (!_over && w > 0) _ride(dt, w);
    // When nothing has come for a while the cloud sits down, and the clock may stop.
    final away = _over || _p < .015 || _idle > 4 || d.failed || !lively;
    _cloud.step(dt, away ? 0 : _big, _speed);
    for (final q in _pebbles) {
      q.lift
        ..to = !away && _roomy && _edge(w) > w * q.u - 16 ? 1 : 0
        ..step(dt);
    }
    _rest.to = _tick.to = _over ? 1 : 0;
    _rest.step(dt);
    _tick.step(dt);
    final now = (_p * 100).floor();
    if (now != before && now % 5 == 0 && !_over) _tag.x = 1.1;
    _tag.step(dt);
    return _p < goal || !away || !_cloud.rests || !_tag.rests || !_rest.rests || !_tick.rests || _pebbles.any((q) => !q.lift.rests);
  }

  /// Wisps torn off the back of the cloud, the lines of its speed, and one long rumble on the way.
  void _ride(double dt, double w) {
    final s = _big, tip = Offset(_edge(w), 0), f = front.sized(_u);
    if (_p > .06 && _speed > .02) {
      for (_torn += dt * (4 + _speed * 60) * stage.strength.count; _torn > 1; _torn--) {
        if (rnd(1) < .5) {
          f.puff(tip + Offset(-s * rnd(.9, 1.6), -s * rnd(.1, .9)), size: rnd(3, 5.5) + _p * 3, n: 2, v: Offset(-rnd(40, 90), rnd(-12, 4)) * _u, life: rnd(.4, .7));
        } else {
          f.lines(tip + Offset(-s * 1.4, -s * rnd(.2, 1.3)), n: 1, len: 30 + min(1, _speed) * 160, spread: 3);
        }
        if (rnd(1) < .16) f.ticks(tip + Offset(s * 1.1, -s * 1.5), dir: -.7, r: 4, len: 8, life: .35);
      }
    }
    if (_said || _p < .3 || _p > .9 || _idle > .5) return;
    _said = true;
    if (!_roomy) return;
    front
      ..sfx('gogo', Offset(w / 2 - 34, -66 * _u), size: 150 * _u, rot: -.1, life: 2.9)
      ..ticks(Offset(w / 2 + 52, -84 * _u), dir: -.5, n: 2, r: 4, len: 10, life: .6)
      ..ticks(Offset(8, -40 * _u), dir: pi + .3, n: 2, r: 4, len: 10, life: .6);
  }

  void _finish(double w) {
    _over = true;
    _tag.x = 1.5;
    if (strike() == 0) return;
    Haptic.beat();
    final u = _u, end = Offset(w, d.height / 2), f = front.sized(u);
    shout(end);
    rear.sized(u)
      ..burst(end - Offset(74 * u, 0), r: 92, spikes: 15, life: .5)
      ..burst(end - Offset(60 * u, 0), r: 40, life: .3);
    f.shards(end - Offset(60 * u, 0), n: 11, speed: 270, size: 7, life: .9, arc: tau);
    for (var i = 0; i < 7; i++) {
      final way = polar(i / 7 * tau + rnd(.5), 1);
      f.puff(end + Offset(way.dx * 70 - 70, way.dy * 34) * u, size: rnd(8, 13), n: 4, v: Offset(way.dx * 46, way.dy * 30 - 8) * u, life: rnd(.6, 1));
    }
    if (_roomy) front.sfx('don', Offset(w / 2 - 26 * u, -62 * u), size: 170 * max(.6, u), life: 1.05);
  }

  void _paintBar(Canvas c, Size size) {
    final a = context.c, p = colors, r = Radius.circular(size.height / 2), bar = RRect.fromRectAndRadius(Offset.zero & size, r), line = _roomy ? 2.5 : 1.5, inside = bar.deflate(line / 2);
    behind(c);
    c
      ..drawRRect(bar, flat(a.dark ? a.surface3 : a.surface))
      ..save()
      ..clipRRect(inside)
      ..drawRect(Rect.fromLTRB(0, 0, _p > 0 ? _edge(size.width) : 0, size.height), flat(role.main(a)));
    if (size.height >= 16) {
      final g = size.height / 38;
      c
        ..translate(26 * g, 9 * g)
        ..skew(-.53, 0);
      for (final gloss in [Rect.fromLTWH(0, 0, 9 * g, 11 * g), Rect.fromLTWH(15 * g, 0, 6 * g, 11 * g)]) {
        if (_edge(size.width) > 26 * g + gloss.right) c.drawRRect(RRect.fromRectAndRadius(gloss, const Radius.circular(2)), flat(p.fill));
      }
    }
    c
      ..restore()
      ..drawRRect(inside, pen(mangaInk(a, p), line));
  }

  /// The ground under the bar with its pebbles, the check, and the cloud over everything.
  void _paintRide(Canvas c, Size size) {
    final p = colors, w = size.width, night = context.c.dark;
    if (_roomy) {
      final gy = size.height + 22, reach = clamp01(_p * 1.25 + (_over ? 1 : 0)), end = lerp(10, w - 10, reach), earth = pen(night ? p.deep : p.line, 1.4);
      if (reach > .02) {
        final ground = Path()
          ..moveTo(10, gy)
          ..lineTo(end, gy);
        for (var x = 26.0; x < end - 6; x += 37) {
          ground
            ..moveTo(x, gy)
            ..lineTo(x + 3, gy - 4)
            ..moveTo(x + 5, gy)
            ..lineTo(x + 6.5, gy - 2.5);
        }
        c.drawPath(ground, earth);
      }
      for (final q in _pebbles) {
        final up = q.lift.x;
        if (reach < q.u - .04 && up < .01) continue;
        final at = Offset(w * q.u, gy - q.size * .7 - up * (6 + q.size * 1.2) + sin(_t * 3 + q.ph) * 2 * up);
        c
          ..save()
          ..translate(at.dx, at.dy)
          ..rotate(q.turn + up * sin(_t * 2 + q.ph) * .5);
        cel(c, q.path, p, lw: 1.1, light: Offset(-q.size * .35, -q.size * .5));
        c.restore();
        if (up > .15 && up < .9 && q.lift.v > .6) {
          for (final a in const [-1.9, -1.57, -1.24]) {
            c.drawLine(at + polar(a, q.size + 5), at + polar(a, q.size + 11), pen(p.accent, 2.4));
          }
        }
      }
      final r = _rest.x;
      if (r > .02) {
        for (final (x, d) in [(34.0, -1.0), (w - 40, 1.0)]) {
          blob(c, [
            for (final (i, (cx, cy, q)) in [(0.0, 9.0, 8.0), (8 * d, 6.0, 6.0), (-6 * d, 5.0, 5.5), (2 * d, 15.0, 5.5)].indexed) (Offset(x + cx, gy - cy * r), q * r * (1 + sin(_t * 3 + i) * .06)),
          ], p, lw: 1.3, lx: 1, arcs: true);
          c
            ..drawLine(Offset(x + d * 18, gy - 6), Offset(x + d * 25, gy - 6), earth)
            ..drawLine(Offset(x + d * 19, gy - 1.5), Offset(x + d * 23, gy - 1.5), earth);
        }
      }
    }
    _cloud.paint(c, Offset(_edge(w) + 3 * _u, size.height / 2 - 3 * _u), p);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, done = d.done;
    final bar = CustomPaint(
      painter: FxPainter(_paintBar, frame),
      foregroundPainter: FxPainter(_paintRide, frame),
      child: SizedBox(width: double.infinity, height: d.height),
    );
    return Semantics(
      label: d.label,
      value: '${((d.value ?? 0) * 100).floor()}%',
      child: RepaintBoundary(
        child: !_roomy
            ? bar
            : Column(mainAxisSize: MainAxisSize.min, children: [
                bar,
                const SizedBox(height: 40),
                ExcludeSemantics(
                  child: ListenableBuilder(
                    listenable: frame,
                    builder: (context, _) => Transform(
                      transform: Matrix4.skewX(-.21)..scaleByDouble(_tag.x, _tag.x, 1, 1),
                      alignment: Alignment.center,
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(10, 2, 10, 3),
                        decoration: mangaCard(c, colors, radius: 0, shadow: const Offset(3.5, 3.5)).copyWith(boxShadow: [BoxShadow(color: role.main(c), offset: const Offset(3.5, 3.5))]),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Text(_over && done != null ? done : '${(_p * 100).floor()}%', style: T.titleM.copyWith(color: mangaInk(c, colors), fontWeight: FontWeight.w700, fontFeatures: const [FontFeature.tabularFigures()])),
                          if (_tick.x > .02) ...[const SizedBox(width: 6), Transform.scale(scale: _tick.x, child: CustomPaint(size: const Size(16, 14), painter: _Check(role.main(c))))],
                        ]),
                      ),
                    ),
                  ),
                ),
              ]),
      ),
    );
  }
}

class _Check extends CustomPainter {
  _Check(this.color);
  final Color color;
  @override
  void paint(Canvas c, Size s) => c.drawPath(
      Path()
        ..moveTo(1, s.height * .55)
        ..lineTo(s.width * .38, s.height - 1)
        ..lineTo(s.width - 1, 1),
      pen(color, 3.4));
  @override
  bool shouldRepaint(_Check old) => old.color != color;
}

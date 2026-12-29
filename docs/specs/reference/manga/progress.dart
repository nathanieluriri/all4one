import 'dart:math';

import 'package:flutter/widgets.dart';

import '../theme/tokens.dart';
import 'fx.dart';

/// The cloud that rides on the leading edge of a bar.
class StormCloud {
  static const _shape = [
    (0.0, -.95, 1.0), (.78, -.55, .74), (-.72, -.78, .72), (.36, -1.7, .7), (-.4, -1.62, .62), (1.1, -1.32, .52), //
    (-1.18, -.28, .52), (.62, .3, .5), (-.86, .5, .52), (-1.5, .82, .38), (-2.05, 1.0, .24), (.16, .72, .4),
  ];
  final _lobes = [for (final (i, (x, y, r)) in _shape.indexed) (x: x, y: y, r: r, i: i, ph: rnd(tau), w: rnd(1.4, 2.6))];
  final _size = Spring(0, 90, 13), _lag = Spring(0, 120, 16);
  double _t = 0;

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
    ], p, lw: 1.6, lx: 1, arcs: true, deep: 1.7);
  }
}

class _Pebble {
  _Pebble(this.u);
  final double u, size = rnd(3.4, 5.6), ph = rnd(tau), turn = rnd(-.5, .5);
  final lift = Spring(0, 70, 7);
  late final path = Path()
    ..addPolygon([
      for (final (x, y) in const [(-1.0, .4), (-.5, -.8), (.5, -1.0), (1.0, .1), (.3, .9)]) Offset(x * rnd(.8, 1.2), y * rnd(.8, 1.2)) * size,
    ], true);
}

/// A loading bar with a storm cloud on its leading edge. Leave 70 above it for the cloud.
class FxProgress extends StatefulWidget {
  const FxProgress(this.value, {super.key, this.role = FxRole.listen, this.done = 'Ready', this.onDone});
  final double value;
  final FxRole role;
  final String done;
  final VoidCallback? onDone;
  @override
  State<FxProgress> createState() => _FxProgressState();
}

class _FxProgressState extends State<FxProgress> with FxControl {
  static const _high = 38.0;
  final _cloud = StormCloud();
  final _pebbles = [for (final u in const [.14, .31, .5, .69, .87]) _Pebble(u)];
  final _tag = Spring(1, 500, 13), _rest = Spring(0, 160, 14);
  double _p = 0, _speed = 0, _torn = 0, _t = 0;
  bool _said = false, _over = false;

  @override
  FxRole get role => widget.role;

  @override
  void initState() {
    super.initState();
    Word('gogo');
    Word('don');
    stage.wake();
  }

  @override
  void didUpdateWidget(FxProgress old) {
    super.didUpdateWidget(old);
    if (widget.value < _p) {
      _p = widget.value;
      _said = _over = false;
    }
    if (widget.value != old.value) stage.wake();
  }

  double get _edge => 4 + (context.size!.width - 8) * _p;

  @override
  bool move(double dt) {
    final was = _p, w = context.size!.width, before = (_p * 100).floor();
    _t += dt;
    // A jump of the value is still ridden: at least 12 and at most 90 per cent a second.
    if (_p < widget.value) _p = min(widget.value, _p + dt * ((widget.value - _p) * 3).clamp(.12, .9));
    _speed = lerp(_speed, (_p - was) / dt, min(1, dt * 8));
    if (!_over && _p >= 1) _finish(w);
    if (!_over) _ride(dt, w);
    _cloud.step(dt, _over || _p < .015 ? 0 : 10 + 25 * sqrt(_p), _speed);
    for (final q in _pebbles) {
      q.lift
        ..to = !_over && _edge > w * q.u - 16 ? 1 : 0
        ..step(dt);
    }
    _rest
      ..to = _over ? 1 : 0
      ..step(dt);
    final now = (_p * 100).floor();
    if (now != before && now % 5 == 0 && !_over) _tag.x = 1.1;
    _tag.step(dt);
    return _p > 0 && !_over || !_tag.still || !_rest.still;
  }

  /// Wisps torn off the back of the cloud, the lines of its speed, and one long rumble on the way.
  void _ride(double dt, double w) {
    final o = stage.spot(context, Alignment.topLeft), s = 10 + 25 * sqrt(_p), tip = o + Offset(_edge, 0);
    if (_p > .06 && _speed > .02) {
      for (_torn += dt * (4 + _speed * 60); _torn > 1; _torn--) {
        if (rnd(1) < .5) {
          front.puff(tip + Offset(-s * rnd(.9, 1.6), -s * rnd(.1, .9)), size: rnd(3, 5.5) + _p * 3, n: 2, v: Offset(-rnd(40, 90), rnd(-12, 4)), life: rnd(.4, .7));
        } else {
          front.lines(tip + Offset(-s * 1.4, -s * rnd(.2, 1.3)), n: 1, len: 30 + _speed * 160, spread: 3);
        }
        if (rnd(1) < .16) front.ticks(tip + Offset(s * 1.1, -s * 1.5), dir: -.7, r: 4, len: 8, life: .35);
      }
    }
    if (_said || _p < .3) return;
    _said = true;
    front
      ..sfx('gogo', o + Offset(w / 2 - 34, -66), size: 150, rot: -.1, life: 2.9)
      ..ticks(o + Offset(w / 2 + 52, -84), dir: -.5, n: 2, r: 4, len: 10, life: .6)
      ..ticks(o + const Offset(8, -40), dir: pi + .3, n: 2, r: 4, len: 10, life: .6);
  }

  void _finish(double w) {
    final o = stage.spot(context, Alignment.topLeft) + Offset(w, _high / 2);
    _over = true;
    _tag.x = 1.5;
    rear
      ..burst(Offset(w - 74, _high / 2), r: 92, spikes: 15, life: .5)
      ..burst(Offset(w - 60, _high / 2), r: 40, life: .3);
    front.shards(o - const Offset(60, 0), n: 11, speed: 270, size: 7, life: .9, arc: tau);
    for (var i = 0; i < 7; i++) {
      final a = i / 7 * tau + rnd(.5), way = Offset(cos(a), sin(a));
      front.puff(o + Offset(way.dx * 70 - 70, way.dy * 34), size: rnd(8, 13), n: 4, v: Offset(way.dx * 46, way.dy * 30 - 8), life: rnd(.6, 1));
    }
    front.sfx('don', o + Offset(-w / 2 - 26, -62 - _high / 2), size: 170, life: 1.05);
    widget.onDone?.call();
  }

  void _paintBar(Canvas c, Size size) {
    final ink = context.c.dark ? context.c.text : colors.ink, card = context.c.dark ? context.c.surface3 : context.c.surface;
    final bar = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.height / 2));
    behind.paint(c, size);
    c
      ..drawRRect(bar, flat(ink))
      ..drawRRect(bar.deflate(4), flat(card))
      ..save()
      ..clipRRect(bar.deflate(4))
      ..drawRect(Rect.fromLTRB(4, 0, _edge, size.height), flat(role.main(context.c)))
      ..translate(26, 9)
      ..skew(-.53, 0);
    for (final gloss in const [Rect.fromLTWH(0, 0, 9, 11), Rect.fromLTWH(15, 0, 6, 11)]) {
      if (_edge > 26 + gloss.right) c.drawRRect(RRect.fromRectAndRadius(gloss, const Radius.circular(2)), flat(colors.fill));
    }
    c.restore();
  }

  /// The ground under the bar with its pebbles, and the cloud over everything.
  void _paintRide(Canvas c, Size size) {
    final p = colors, w = size.width, gy = size.height + 30, reach = clamp01(_p * 1.25 + (_over ? 1 : 0)), end = lerp(10, w - 10, reach);
    final earth = context.c.dark ? p.deep : p.line;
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
      c.drawPath(ground, pen(earth, 1.4));
    }
    for (final q in _pebbles) {
      final up = q.lift.x;
      if (reach < q.u - .04 && up < .01) continue;
      final at = Offset(w * q.u, gy - q.size * .7 - up * (7 + q.size * 1.5) + sin(_t * 3 + q.ph) * 2 * up);
      c
        ..save()
        ..translate(at.dx, at.dy)
        ..rotate(q.turn + up * sin(_t * 2 + q.ph) * .5);
      cel(c, q.path, p, lw: 1.1, light: Offset(-q.size * .35, -q.size * .5));
      c.restore();
      if (up > .15 && up < .9 && q.lift.v > .6) {
        for (final a in const [-1.9, -1.57, -1.24]) {
          c.drawLine(at + Offset.fromDirection(a, q.size + 5), at + Offset.fromDirection(a, q.size + 11), pen(p.accent, 2.4));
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
          ..drawLine(Offset(x + d * 18, gy - 6), Offset(x + d * 25, gy - 6), pen(earth, 1.4))
          ..drawLine(Offset(x + d * 19, gy - 1.5), Offset(x + d * 23, gy - 1.5), pen(earth, 1.4));
      }
    }
    _cloud.paint(c, Offset(_edge + 3, size.height / 2 - 3), p);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, ink = c.dark ? c.text : colors.ink;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      CustomPaint(
        painter: FxPainter(_paintBar, Listenable.merge([frame, behind])),
        foregroundPainter: FxPainter(_paintRide, frame),
        child: const SizedBox(width: double.infinity, height: _high),
      ),
      const SizedBox(height: 60),
      ListenableBuilder(
        listenable: frame,
        builder: (context, _) => Transform(
          transform: Matrix4.skewX(-.21)..scaleByDouble(_tag.x, _tag.x, 1, 1),
          alignment: Alignment.center,
          child: Container(
            padding: const EdgeInsets.fromLTRB(13, 3, 13, 4),
            decoration: BoxDecoration(
              color: c.dark ? c.surface3 : c.surface,
              border: Border.all(color: ink, width: 2.5),
              boxShadow: [BoxShadow(color: role.main(c), offset: const Offset(5, 5))],
            ),
            child: Text(
              _over ? widget.done : '${(_p * 100).floor()}%',
              style: TextStyle(fontFamily: 'Reddit Sans', fontSize: 21, height: 1.15, fontWeight: FontWeight.w700, letterSpacing: -.2, color: ink),
            ),
          ),
        ),
      ),
    ]);
  }
}

import 'dart:math';

import 'package:flutter/widgets.dart';

import '../theme/tokens.dart';
import 'fx.dart';

/// Makes any child react like a drawn impact. The finger squashes it, and letting go sets it off.
class FxButton extends StatefulWidget {
  const FxButton({super.key, required this.onTap, required this.child, this.role = FxRole.read, this.word = 'don'});
  final VoidCallback onTap;
  final Widget child;
  final FxRole role;
  final String word;
  @override
  State<FxButton> createState() => _FxButtonState();
}

class _FxButtonState extends State<FxButton> with FxControl {
  final _squash = Spring(1, 520, 15), _pop = Spring(1, 300, 12), _tilt = Spring(0, 260, 10);
  bool _struck = false;
  int _hits = 0;

  @override
  FxRole get role => widget.role;

  @override
  void initState() {
    super.initState();
    Word(widget.word);
  }

  @override
  bool move(double dt) {
    for (final s in [_squash, _pop, _tilt]) {
      s.step(dt);
    }
    return !(_squash.still && _pop.still && _tilt.still);
  }

  Matrix4 get _pose => Matrix4.rotationZ(_tilt.x * pi / 180)..scaleByDouble((1 + (1 - _squash.x) * .24) * _pop.x, _squash.x * _pop.x, 1, 1);

  void _press() {
    final at = stage.spot(context), half = context.size! / 2;
    _squash.to = .5;
    front
      ..ticks(at - Offset(0, half.height + 6), dir: -pi / 2, r: 4, len: 14, fan: .5)
      ..wob(at - Offset(half.width + 6, 0), dir: -1, r: 10, life: .3)
      ..wob(at + Offset(half.width + 6, 0), r: 10, life: .3)
      ..lines(at + Offset(0, half.height + 10), n: 3, dir: 0, len: 16, spread: .1, life: .25);
    stage.wake();
  }

  void _strike() {
    final at = stage.spot(context), half = context.size! / 2, hit = ++_hits;
    _squash
      ..x = min(_squash.x, .6)
      ..to = 1;
    _pop.x = 1.24;
    _tilt.x = -5;
    setState(() => _struck = true);
    stage.later(.07, () => mounted ? setState(() => _struck = false) : null);
    rear.burst(half.bottomRight(Offset.zero), r: 98, spikes: 17, life: .48);
    front.shards(at, n: 11, speed: 260, size: 9, life: .95, arc: tau, grav: 300);
    for (final way in const [Offset(-1, -.5), Offset(1, -1), Offset(-1, .9), Offset(1, 1)]) {
      front.puff(at + Offset(way.dx * (half.width + 6), way.dy * 26), size: rnd(12, 16), v: Offset(way.dx * 46, way.dy * 30 - 6), life: rnd(.75, 1.05));
    }
    front
      ..sfx(widget.word, at + const Offset(10, -84), size: 176, life: 1.05)
      ..ticks(at + const Offset(-96, -70), dir: -2.4, n: 2, r: 4, len: 22, life: .45)
      ..ticks(at + const Offset(110, -60), dir: -.7, n: 2, r: 4, len: 22, life: .45);
    stage.later(.2, () => mounted && hit == _hits ? _recoil(at, half) : null);
  }

  /// The second beat: it springs up tall, rings of smoke leave it and the last chips fall.
  void _recoil(Offset at, Size half) {
    _squash.x = 1.22;
    front
      ..wob(at - Offset(half.width + 8, 0), dir: -1)
      ..wob(at + Offset(half.width + 8, 0));
    for (final x in const [-30.0, 34.0]) {
      front.shards(at + Offset(x, 30), n: 2, speed: 20, size: 6, dir: pi / 2, arc: 1, grav: 380);
    }
    front.donut(at + const Offset(6, -44), r: 30, v: const Offset(22, -52), life: 1.25);
    stage
      ..later(.09, () => front.donut(at + const Offset(54, -50), r: 18, v: const Offset(34, -40), life: 1.1))
      ..later(.17, () => front.donut(at + const Offset(86, -46), r: 10, v: const Offset(40, -30), life: .95));
  }

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: GestureDetector(
          onTapDown: (_) => _press(),
          onTapCancel: () => _squash.to = 1,
          onTap: () {
            _strike();
            widget.onTap();
          },
          child: CustomPaint(
            painter: FxPainter(behind.paint, behind),
            // Only this inner part is squashed: the area that takes the finger keeps its size.
            child: ListenableBuilder(
              listenable: frame,
              builder: (_, child) => Transform(transform: _pose, alignment: Alignment.center, child: child),
              child: ImageFiltered(enabled: _struck, imageFilter: impact(colors), child: widget.child),
            ),
          ),
        ),
      );
}

/// The look of the original's controls: a thick line and a hard shadow.
class FxCard extends StatelessWidget {
  const FxCard(this.label, {super.key, this.role = FxRole.read});
  final String label;
  final FxRole role;

  @override
  Widget build(BuildContext context) {
    final c = context.c, p = role.colors(c);
    return Container(
      padding: const EdgeInsets.fromLTRB(30, 13, 30, 14),
      decoration: BoxDecoration(
        color: c.dark ? c.surface3 : c.surface,
        border: Border.all(color: c.dark ? c.text : p.ink, width: 3.2),
        borderRadius: BorderRadius.circular(15),
        boxShadow: [BoxShadow(color: c.dark ? p.deep : p.shade, offset: const Offset(6, 7))],
      ),
      child: Text(
        label,
        style: TextStyle(fontFamily: 'Reddit Sans', fontSize: 20, height: 1.1, fontWeight: FontWeight.w700, fontStyle: FontStyle.italic, letterSpacing: -.2, color: c.dark ? c.text : p.ink),
      ),
    );
  }
}

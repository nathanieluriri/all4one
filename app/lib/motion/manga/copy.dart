import 'dart:math';

import '../../data/lang.dart';
import '../kit.dart';

final mangaCopy = Control(
  Style.manga,
  'copy',
  words: ['kasha'],
  skins: [Skin<ButtonData>(MangaCopy.new)],
  film: Film(
    (toy) => ButtonData(t('motion.film.copy'), () => toy.count++, done: t('motion.film.copied'), look: switch (toy.role) { FxRole.listen => Look.listen, FxRole.danger => Look.danger, _ => Look.filled }),
    acts: tap(.05),
    shots: const [0, .1, .19, .23, .27, .32, .38, .5, .7, .95, 1.3, 2.8],
    size: const Size(300, 260),
  ),
);

/// Takes a picture of what is copied: brackets aim at the button under the finger, a flash turns light and dark round,
/// a slip with "Copied" jumps up and drops into the pill.
class MangaCopy extends StatefulWidget {
  const MangaCopy(this.data, {super.key});
  final ButtonData data;
  @override
  State<MangaCopy> createState() => _MangaCopyState();
}

class _MangaCopyState extends State<MangaCopy> with FxControl {
  double get _btn => _framed ? 34 : 24;
  final _squash = Spring(1, 520, 15), _pop = Spring(1, 360, 13), _press = Spring(1, 540, 14), _aim = Spring(1.38, 600, 24), _tick = Spring(0, 420, 15), _swap = Spring(0, 480, 24);
  bool _aiming = false, _negative = false, _done = false;
  int _shots = 0;

  ButtonData get d => widget.data;
  @override
  FxRole get role => d.look.role;
  bool get _framed => d.look != Look.text && d.look != Look.danger;

  @override
  bool move(double dt) {
    final all = [_squash, _pop, _press, _aim, _tick, _swap];
    for (final s in all) {
      s.step(dt);
    }
    return !all.every((s) => s.rests);
  }

  Offset get _at => Offset(context.size!.width - _btn / 2 - (_framed ? 8 : 6), context.size!.height / 2);

  void _down(Offset _) {
    if (lively) {
      _aiming = true;
      _aim
        ..x = 1.38
        ..to = .98;
    }
    _press.to = .86;
    _squash.to = .94;
    wake();
    front
      ..wob(_at - const Offset(30, 0), dir: -1, r: 9, life: .26)
      ..wob(_at + const Offset(30, 0), r: 9, life: .26);
  }

  void _cancel() {
    _aiming = false;
    _press.to = _squash.to = 1;
    wake();
  }

  void _up(Offset _) {
    Haptic.beat();
    final shot = ++_shots, power = strike();
    _aiming = false;
    _press.to = _squash.to = 1;
    setState(() => _done = true);
    _tick.to = 1;
    _swap.to = power == 0 || stage.quiet || d.done == null ? 1 : 0;
    wake();
    after(2.4, () {
      if (shot != _shots) return;
      setState(() => _done = false);
      _tick.to = _swap.to = 0;
      wake();
    });
    if (power == 0) return;
    final mid = context.size!.center(Offset.zero), by = min(1.0, power), u = _framed ? 1.0 : .62;
    _squash.x = .78;
    _pop.x = 1 + .13 * by;
    _press.x = 1.2;
    _tick.x = 0;
    if (stage.strength.loud) {
      setState(() => _negative = true);
      // Without a frame the label would stand on the flash itself, so the dark pill stays as long as that does.
      after(_framed ? .1 : .24, () => setState(() => _negative = false));
    }
    shout(mid);
    rear.sized(u).impactFlash(mid, r: 122, life: .24);
    front.sized(u).sfx('kasha', mid + const Offset(-64, -72), or: mid + const Offset(-64, 72), size: 126, rot: -.1, life: .34);
    after(.09, () => shot == _shots ? _drop(mid, u) : null);
  }

  /// The second beat: splinters fly off the button, and the slip jumps out.
  void _drop(Offset mid, double u) {
    final q = _at, f = front.sized(u);
    _squash.x = 1.13;
    f
      ..yutaponCubes(q + const Offset(-18, -26), n: 4, speed: 210, size: 13, life: .5, grav: 330, spread: 20, dir: -1.2, arc: 1.3, focal: 185)
      ..yutaponCubes(q + const Offset(6, 26), n: 4, speed: 170, size: 13, life: .46, grav: 300, spread: 24, dir: 1.3, arc: 1.3, focal: 185)
      ..shards(q + const Offset(14, -18), n: 4, speed: 200, size: 5.4, dir: -.6, arc: 1.2, grav: 260, life: .42)
      ..shards(q + const Offset(-10, 24), n: 3, speed: 170, size: 5.4, dir: 2.2, arc: 1.2, grav: 230, life: .4)
      ..ticks(q + const Offset(16, 0), dir: 0, r: 12, len: 14, fan: .5, life: .34);
    final shot = _shots;
    if (_swap.to == 0) {
      _slip(Offset(q.dx - 22, -8));
      after(.4, () {
        if (shot != _shots) return;
        _swap.to = 1;
        _squash.x = .93;
        wake();
        front.puff(Offset(26, context.size!.height), size: 5, n: 3, v: const Offset(-18, 2), life: .4);
      });
    }
    after(.36, () {
      if (shot != _shots) return;
      final right = context.size!.width;
      front.kira(Offset(right - 2, -8), r: 17, life: .85);
      after(.055, () => front.kira(Offset(right + 14, 9), r: 10, life: .68));
    });
  }

  /// A small card with a tail that says it, before the pill does.
  void _slip(Offset foot) {
    final c = context.c, p = colors, text = TextPainter(textDirection: TextDirection.ltr, textScaler: MediaQuery.textScalerOf(context), text: TextSpan(text: d.done, style: T.labelL.copyWith(color: mangaInk(c, p), fontWeight: FontWeight.w700)))..layout(maxWidth: 160);
    final w = text.width + 22, h = text.height + 11, card = Path()..addRRect(RRect.fromLTRBR(-w * .7, -h - 8, w * .3, -8, const Radius.circular(9)));
    final all = Path.combine(PathOperation.union, card, poly([const Offset(-7, -10), const Offset(7, -10), const Offset(2, 1)]));
    final fill = c.dark ? c.surface3 : c.surface, line = pen(mangaInk(c, p), 2.2), under = flat(c.dark ? p.deep : p.shade), lean = rnd(-.07, .02);
    front.add(.5, (canvas, k, t) {
      final up = Word.pop.x(t), gone = inn(span(k, .72, 1)), s = max(0.0, up) * (1 - gone);
      if (s < .04) return;
      canvas
        ..translate(foot.dx - 30 * gone, foot.dy + 26 * gone + 10 * (1 - min(1, up)))
        ..rotate(lean)
        ..scale(s)
        ..drawPath(all.shift(const Offset(3, 3)), under)
        ..drawPath(all, flat(fill))
        ..drawPath(all, line);
      text.paint(canvas, Offset(-w * .7 + 11, -h - 8 + 5.5));
    });
  }

  @override
  Widget build(BuildContext context) {
    final on = d.onTap != null;
    return MergeSemantics(
      child: Semantics(
        liveRegion: _done,
        child: Touch(
          label: _done && d.done != null ? d.done! : d.label,
          radius: 26,
          onTap: d.onTap,
          onDown: _down,
          onCancel: _cancel,
          onUp: _up,
          child: staged(ListenableBuilder(
            listenable: frame,
            builder: (context, child) => Transform(
              transform: Matrix4.diagonal3Values((1 + (1 - _squash.x) * .22) * _pop.x, _squash.x * _pop.x, 1),
              alignment: Alignment.center,
              child: child,
            ),
            child: _face(context, on),
          )),
        ),
      ),
    );
  }

  Widget _face(BuildContext context, bool on) {
    final c = context.c, p = colors, light = c.dark ? p.fill : p.ink, dark = c.dark ? p.ink : p.fill, neg = _negative;
    final line = on ? mangaInk(c, p) : c.text3, ink = neg ? dark : (on ? (d.look == Look.danger ? c.error : line) : c.text3), loud = d.look.loud && on;
    Widget say(String s) => FittedBox(fit: BoxFit.scaleDown, child: Text(s, maxLines: 1, style: T.labelL.copyWith(color: ink, fontWeight: _framed ? FontWeight.w700 : null)));
    final words = d.done == null
        ? say(d.label)
        : ListenableBuilder(
            listenable: frame,
            builder: (context, _) {
              final k = clamp01(_swap.x);
              // Both are laid out all the time, so the pill never changes its width.
              Widget half(String s, double by, double from) => Transform.translate(offset: Offset(0, from * (1 - by)), child: Transform.scale(scaleY: by, child: Visibility(visible: by > .04, maintainSize: true, maintainAnimation: true, maintainState: true, child: say(s))));
              return Stack(alignment: Alignment.centerLeft, children: [half(d.label, clamp01(1 - k * 2), -9), half(d.done!, clamp01(k * 2 - 1), 9)]);
            },
          );
    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: EdgeInsets.fromLTRB(_framed ? 18 : 6, 5, _framed ? 8 : 6, 5),
      decoration: _framed
          ? mangaCard(c, p, radius: 25, line: 2.4, shadow: const Offset(3.5, 4.5), fill: neg ? light : null, edge: line, flat: !loud || neg)
          : (neg ? BoxDecoration(color: light, borderRadius: BorderRadius.circular(25)) : null),
      child: Row(mainAxisSize: d.expand ? MainAxisSize.max : MainAxisSize.min, mainAxisAlignment: _framed ? MainAxisAlignment.spaceBetween : MainAxisAlignment.center, children: [
        Flexible(child: words),
        SizedBox(width: _framed ? 14 : 5),
        SizedBox.square(dimension: _btn, child: CustomPaint(painter: _Shutter(this, neg ? dark : (loud ? role.main(c) : (on ? role.box(c) : c.surface3)), neg ? light : (loud ? role.onMain(c) : (on ? role.onBox(c) : c.text3)), c.dark ? p.accent : p.deep))),
      ]),
    );
  }
}

/// The button in the pill: two sheets that turn into a tick, and the brackets that aim at it.
class _Shutter extends CustomPainter {
  _Shutter(this.s, this.fill, this.ink, this.hot) : super(repaint: s.frame);
  final _MangaCopyState s;
  final Color fill, ink, hot;

  @override
  void paint(Canvas c, Size size) {
    c
      ..translate(size.width / 2, size.height / 2)
      ..scale(size.width / 34);
    if (s._aiming) {
      final path = Path(), r = 26 * s._aim.x;
      for (final (x, y) in const [(1.0, 1.0), (1.0, -1.0), (-1.0, 1.0), (-1.0, -1.0)]) {
        path
          ..moveTo(x * r, y * (r - 10))
          ..lineTo(x * r, y * r)
          ..lineTo(x * (r - 10), y * r);
      }
      c.drawPath(path, pen(hot, 3.8, round: false));
    }
    c
      ..scale(s._press.x)
      ..drawRRect(RRect.fromRectAndRadius(const Rect.fromLTRB(-17, -17, 17, 17), const Radius.circular(11)), flat(fill));
    final k = s._tick.x, back = clamp01(1 - k * 2.2), line = pen(ink, 2.3);
    if (back > .02) {
      c
        ..save()
        ..scale(back)
        ..drawRRect(RRect.fromLTRBR(-2.5, -3.5, 8, 8.5, const Radius.circular(2.4)), line)
        ..drawPath(
            Path()
              ..moveTo(-5.5, 4)
              ..lineTo(-6, 4)
              ..quadraticBezierTo(-8.4, 4, -8.4, 1.6)
              ..lineTo(-8.4, -6)
              ..quadraticBezierTo(-8.4, -8.6, -6, -8.6)
              ..lineTo(1.6, -8.6)
              ..quadraticBezierTo(4, -8.6, 4, -6.4),
            line)
        ..restore();
    }
    final t = span(k, .35, 1);
    if (t <= 0) return;
    c.scale(max(1, k) * 1.02);
    // Brushed: down the short stroke first, then up the long one.
    const a = Offset(-8, .6), b = Offset(-2.6, 6), e = Offset(8.4, -6.4);
    final path = Path()..moveTo(a.dx, a.dy);
    final m = Offset.lerp(a, b, span(t, 0, .35))!;
    path.lineTo(m.dx, m.dy);
    if (t > .35) path.lineTo(lerp(b.dx, e.dx, span(t, .35, 1)), lerp(b.dy, e.dy, span(t, .35, 1)));
    c.drawPath(path, pen(ink, 4));
  }

  @override
  bool shouldRepaint(_Shutter old) => old.fill != fill || old.ink != ink;
}

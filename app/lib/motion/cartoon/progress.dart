import 'dart:math';

import '../../data/lang.dart';
import '../kit.dart';
import 'paint.dart';

final cartoonProgress = Control(
  Style.cartoon,
  'progress',
  words: ['phew'],
  skins: [Skin<ProgressData>(CartoonProgress.new)],
  film: Film(
    (toy) => ProgressData(toy.value, label: t('motion.film.speech'), note: toy.value < 1 ? t('motion.film.twoToGo') : null, done: t('motion.film.ready'), height: 30, role: toy.role),
    acts: run(0, 3.4, 0, 1),
    pose: (toy) => toy.value = .62,
    shots: const [0, .5, 1, 1.8, 2.6, 3.2, 3.5, 3.58, 3.68, 3.8, 4.1, 4.7, 5, 6],
    size: const Size(300, 260),
    width: 240,
  ),
);

/// A thermometer on his side who climbs to the top by sheer will. He props himself up on his hands, strains and sweats,
/// more the nearer he comes; at the end he hops, throws his fists up and wipes his brow. When nothing has moved for a
/// while he takes a rest. In a thin bar only he himself is there, a little larger than the bar.
class CartoonProgress extends StatefulWidget {
  const CartoonProgress(this.data, {super.key});
  final ProgressData data;
  @override
  State<CartoonProgress> createState() => _CartoonProgressState();
}

class _CartoonProgressState extends State<CartoonProgress> with FxControl, Painted {
  // The original's page: the drawing is 240 wide with its middle at [_cy], and the floor is 78 below that.
  static const _wide = 240.0, _high = _wide * 184 / 600, _floor = 78.0, _over = 72.0;
  late double _p = _roomy ? 0 : _goal;
  late double _k = _goal >= 1 && !_roomy ? _over : -1;
  double _t = 0, _idle = 0, _speed = 0, _seed = 0;
  final _face = Spring(0, 420, 16);

  ProgressData get d => widget.data;
  double get _goal => d.value ?? .5;
  @override
  FxRole get role => d.failed ? FxRole.danger : d.role;
  @override
  ArtBook get book => ArtBook.cartoon;
  @override
  List<String> get pictures => _roomy ? const ['thermo-0', 'thermo-1', 'drop', 'puff', 'glove', 'fist'] : const ['thermo-0', 'thermo-1', 'drop', 'puff'];
  bool get _roomy => d.height >= 24;
  bool get _done => _k >= 0;
  bool get _strains => !_done && (d.value == null || _p > 0) && _idle < 2.6 && lively || d.failed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => wake());
  }

  @override
  void didUpdateWidget(CartoonProgress old) {
    super.didUpdateWidget(old);
    if (_goal < 1 && _done) {
      _k = -1;
      _p = min(_p, _goal);
    }
    if (_goal < _p - .02 && d.value != null) _p = _goal;
    if (d.value == old.data.value && d.failed == old.data.failed && d.height == old.data.height) return;
    _idle = 0;
    wake();
  }

  @override
  bool move(double dt) {
    final was = _p;
    _t += dt;
    if (d.value == null) {
      // Nobody knows how far it is: he pushes, and slips back.
      _p = lively ? .46 + .2 * sin(_t * 2.4) + .05 * sin(_t * 7.1) : .5;
      _idle = 0;
    } else {
      _p = lively ? lerp(_p, _goal, 1 - exp(-dt * 9)) : _goal;
      if ((_goal - _p).abs() < .004) _p = _goal;
      _idle = _p == was ? _idle + dt : 0;
    }
    if (dt > 0) _speed = lerp(_speed, (_p - was).abs() / dt, min(1, dt * 8));
    if (_p >= 1 && !_done) {
      _k = lively ? 0 : _over;
      _seed = rnd(1000);
      if (lively) _phew();
    }
    if (_done) _k = lively ? min(_over, _k + dt * fps) : _over;
    _face.step(dt);
    if (!lively) _idle = 9;
    return d.value == null && lively || _p != _goal && d.value != null || (_done ? _k < _over : _idle < 3.2) || !_face.rests;
  }

  void _phew() {
    if (strike() == 0) return;
    Haptic.beat();
    final s = box!, u = _unit(s.width);
    shout(Offset(37 * u, 0));
    if (_roomy) front.sfx('phew', Offset(max(182 * u, s.width * .62), -24 * u), or: Offset(s.width * .5, s.height + 24), size: 118 * min(1, u), rot: -.05 + rnd(-.04, .04), life: .8);
  }

  /// Points to a unit of the original's page.
  double _unit(double wide) => (_roomy ? min(d.height * 2.3, wide * .33) : max(22.0, d.height * 2.9)) / _high;

  /// He is as long as the bar: his head and the end of the tube keep their shape, and what lies between them is longer.
  void _tube(Toon t, String name, double long) {
    const head = .34, end = .9;
    final c = t.c, stretch = (long - _wide * (1 - end + head)) / (_wide * (end - head)), edge = t.edge;
    void slice(double from, double to, double x0, double s) {
      final x1 = x0 + _wide * (to - from) * s;
      c
        ..save()
        ..clipRect(Rect.fromLTRB(from == 0 ? x0 - edge - 1 : x0, -_high, to == 1 ? x1 + edge + 1 : x1, _high), doAntiAlias: false)
        ..translate(x0 - _wide * from * s, 0)
        ..scale(s, 1);
      t.place(name, 0, 0, _wide, ax: 0);
      c.restore();
    }

    if (stretch < 1.02 && stretch > .98) return t.place(name, 0, 0, _wide, ax: 0);
    slice(0, head, 0, 1);
    slice(head, end, _wide * head, stretch);
    slice(end, 1, long - _wide * (1 - end), 1);
  }

  void _draw(Toon t, double long, A4Colors theme) {
    final done = _done, k = _k, still = done ? k >= _over : _idle >= 3.2, strain = _strains && !d.failed, f = (_t * fps).floorToDouble(), roomy = _roomy;
    final near = .6 + .8 * _p + min(1, _speed) * .6, shake = strain ? (hash(f * 1.7) - .5) * 2.2 * near : 0.0, bob = still || (done && k > 50) ? 0.0 : beat(_t, .1);
    final jump = done && !still ? max(0.0, ringing(k, 12, .9, 4)) * (roomy ? 11 : 6) : 0.0, y = -jump - (strain || done ? bob * (done ? 3 : 1) * (roomy ? 1 : .4) : 0);
    final drawing = t.art.drawing('thermo-0'), spot = drawing.spot('tube'), headAt = drawing.point('head'), hx = _wide * headAt.dx, hy = (headAt.dy - .5) * _high;

    if (roomy) {
      final up = done ? clamp01(k / 4) : 0.0, wave = done && !still ? sin(k * .5) * 2 * (1 - k / _over) : 0.0;
      // The second beat of being done: one hand across the brow.
      final wipe = done ? span(k, 24, 28) * (1 - span(k, 42, 46)) : 0.0, over = lerp(26, -18, easeInOut(span(k, 28, 41)));
      t.arm(up > .5 ? 'fist' : 'glove', hx - 12 + shake, hy + 12 + y, lerp(hx - 32, hx - 48, up), lerp(_floor - 10, hy - 52 + y - wave, up), sag: lerp(-5, -14, up), w: 28, turn: lerp(.3, .2, up), inward: 1);
      if (wipe == 0) t.arm(up > .5 ? 'fist' : 'glove', hx + 12 + shake, hy + 12 + y, lerp(hx + 30, hx + 50, up), lerp(_floor - 10, hy - 54 + y + wave, up), sag: lerp(5, 14, up), w: 28, turn: lerp(-.3, -.2, up), inward: -1);
      if (wipe > 0) t.line(Path()..moveTo(hx + 22, hy + 8 + y)..quadraticBezierTo(hx + 62, hy - 14 + y, lerp(hx + 50, hx + over, wipe) + 12, lerp(hy - 54, hy - 28, wipe) + y), 7);
      _body(t, long, theme, shake, y, strain, spot);
      if (wipe > 0) t.hand('glove', lerp(hx + 50, hx + over, wipe) + 12, lerp(hy - 54, hy - 28, wipe) + y, lerp(-pi / 2, -pi * .92, wipe), w: 28, inward: -1);
    } else {
      _body(t, long, theme, shake, y, strain, spot);
    }
    if (strain && !still && _p > .04) t.burst('drop', hx, hy - (roomy ? 0 : 22), f % 16 / 16, 1 + (_p * 3).ceil(), r0: 22, r1: roomy ? 38 : 32, size: roomy ? 15 : 13, a0: roomy ? -3.1 : -2.7, a1: roomy ? -.2 : -.45, seed: (f / 16).floorToDouble(), spin: .2, drop: 22);
    if (done && !still) t.burst('puff', hx, hy - (roomy ? 40 : 30), k / 12, 2, r0: 8, r1: roomy ? 44 : 30, size: roomy ? 28 : 24, a0: -2.2, a1: -.9, seed: _seed, spin: .2);
  }

  void _body(Toon t, double long, A4Colors theme, double shake, double y, bool strain, Rect spot) {
    final c = t.c, give = _face.x;
    c
      ..save()
      ..translate(shake, y)
      ..scale(1, 1 + give * .05);
    _tube(t, strain || d.failed ? 'thermo-0' : 'thermo-1', long);
    final x0 = _wide * spot.left, x1 = long - _wide * (1 - spot.right), y0 = (spot.top - .5) * _high, h = spot.height * _high, x = lerp(x0, x1, _p), r = Radius.circular(h / 2);
    if (_p > 0) {
      t.over(() {
        c
          ..save()
          ..clipRRect(RRect.fromLTRBAndCorners(x0 - 2, y0, x1, y0 + h, topRight: r, bottomRight: r))
          ..drawRect(Rect.fromLTRB(x0 - 4, y0 - 2, x, y0 + h + 2), flat(role.main(theme)))
          ..drawRect(Rect.fromLTRB(x0 - 4, y0 + h * .13, x - 2, y0 + h * .27), flat(const Color(0x57FFFFFF)));
        final marks = Path();
        for (var i = 1; i < 10; i++) {
          final at = lerp(x0, x1, i / 10);
          if (at < x - 2) {
            marks
              ..moveTo(at, y0)
              ..lineTo(at, y0 + h);
          }
        }
        c.drawPath(marks, pen(toonInk.withValues(alpha: .45), _roomy ? 1.4 : 2));
        if (_p < 1) c.drawLine(Offset(x, y0 - 1), Offset(x, y0 + h + 1), pen(toonInk, _roomy ? 2.4 : 4));
        c.restore();
      });
    }
    c.restore();
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.c, part = d.value, percent = part == null ? null : '${(part * 100).floor()}%', done = (part ?? 0) >= 1 && d.done != null;
    Widget picture(Widget child) => CustomPaint(
          foregroundPainter: FxPainter((c, size) {
            final art = this.art, u = _unit(size.width);
            if (art == null) return;
            c
              ..save()
              ..translate(0, _roomy ? _high / 2 * u : d.height / 2)
              ..scale(u);
            Toon.draw(c, art, dark: theme.dark, edge: min(3.4, 1.7 / u), draw: (t) => _draw(t, size.width / u, theme));
            c.restore();
          }, frame),
          child: child,
        );
    return Semantics(
      label: d.label,
      value: percent,
      child: RepaintBoundary(
        child: !_roomy
            ? picture(SizedBox(width: double.infinity, height: d.height))
            : LayoutBuilder(builder: (context, room) {
                final u = _unit(room.maxWidth);
                return picture(ConstrainedBox(
                  constraints: BoxConstraints(minHeight: (_high / 2 + _floor + 14) * u, minWidth: double.infinity),
                  child: Padding(
                    padding: EdgeInsets.only(left: 106 * u, top: (_high / 2 + 26) * u),
                    child: ExcludeSemantics(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                        if (done || percent != null) Text(done ? d.done! : percent!, style: T.titleL.copyWith(color: theme.text, fontWeight: FontWeight.w700, fontFeatures: const [FontFeature.tabularFigures()])),
                        if (d.note != null) Text(d.note!, style: T.bodyS.copyWith(color: theme.text2)),
                      ]),
                    ),
                  ),
                ));
              }),
      ),
    );
  }
}

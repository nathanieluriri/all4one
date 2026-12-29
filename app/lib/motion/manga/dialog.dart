import 'dart:math';

import '../../data/lang.dart';
import '../../ui/widgets.dart' show A4Button;
import '../kit.dart';
import '../routes.dart';
import 'beside.dart';

final Control mangaDialog = Control(
  Style.manga,
  'dialog',
  words: ['hyun', 'zudon', 'shu'],
  leave: .4,
  skins: [Skin<DialogData>(MangaDialog.new)],
  film: Film(
    (_) => 0,
    acts: [...tap(.05, hold: .05), ...tap(1.6, x: 1.32, y: 1.72, hold: .05)],
    shots: const [0, .12, .17, .21, .24, .28, .34, .42, .55, .9, 1.68, 1.74, 1.82, 1.94, 2.06],
    size: const Size(400, 400),
    show: (context, toy) => Opener(t('motion.film.deleteBook'), (context, _) => Navigator.of(context, rootNavigator: true).push(SkinDialogRoute<void>(context: context, skin: mangaDialog, role: toy.role, card: (_) => A4Theme(colors: context.c, child: const _Sample())))),
  ),
);

class _Sample extends StatelessWidget {
  const _Sample();
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 12, 12),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t('motion.film.deleteAsk'), style: T.titleL.copyWith(color: context.c.text)),
          const SizedBox(height: 12),
          Text(t('motion.film.deleteBody'), style: T.bodyM.copyWith(color: context.c.text2)),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: Wrap(children: [
              for (final (s, look) in const [('cancel', Look.text), ('delete', Look.danger)]) A4Button(t('common.$s'), () => Navigator.pop(context), look: look),
            ]),
          ),
        ]),
      );
}

/// A slab that falls from the sky and slams down: the ground cracks, smoke rolls out behind it and stones fly. Its
/// words are on it from the first moment, and nothing flies across them. A blade of light takes it away.
class MangaDialog extends StatelessWidget {
  const MangaDialog(this.data, {super.key});
  final DialogData data;

  @override
  Widget build(BuildContext context) => Padding(
        padding: MediaQuery.viewInsetsOf(context),
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: ConstrainedBox(constraints: BoxConstraints(maxWidth: data.width), child: _Slab(data)),
            ),
          ),
        ),
      );
}

/// How many are up. A menu that opened one shuts quietly behind it.
int slabs = 0;

class _Slab extends StatefulWidget {
  const _Slab(this.data);
  final DialogData data;
  @override
  State<_Slab> createState() => _SlabState();
}

class _SlabState extends State<_Slab> with FxControl {
  static const _drop = .1;

  /// The blade takes the place of the squeezed card in one frame. Without one the card has to go all the way by itself.
  bool _blade = false;
  double get _zip => _blade ? .05 : .17;
  final _fall = Spring(0, 380, 18), _wide = Spring(1, 440, 15), _high = Spring(1, 440, 17), _tip = Spring(0, 320, 14), _turn = Spring(0, 340, 14), _bow = Spring(0, 300, 12);
  final _scroll = ScrollController();
  double _t = 0;
  bool _begun = false, _down = true, _gone = false, _swapped = false;

  DialogData get d => widget.data;
  @override
  FxRole get role => d.role;
  List<Spring> get _all => [_fall, _wide, _high, _tip, _turn, _bow];

  @override
  void initState() {
    super.initState();
    slabs++;
    d.leaving.addListener(_leave);
    if (!lively) return;
    _down = false;
    _pose(-150);
    wake();
  }

  @override
  void dispose() {
    slabs--;
    d.leaving.removeListener(_leave);
    _scroll.dispose();
    super.dispose();
  }

  /// A narrow slab in the air, turned a little to one side.
  void _pose(double y) {
    _fall
      ..x = y
      ..v = 900;
    _wide
      ..x = .62
      ..to = .74;
    _high
      ..x = 1.3
      ..to = 1.18;
    _tip
      ..x = 8
      ..to = 5;
    _turn
      ..x = -28
      ..to = -18;
  }

  @override
  bool move(double dt) {
    if (!lively) {
      _down = true;
      for (final s in [_wide, _high]) {
        s.to = 1;
      }
      for (final s in [_fall, _tip, _turn, _bow]) {
        s.to = 0;
      }
    }
    if (!_begun && box != null && lively) {
      _begun = true;
      _t = 0;
      _whoosh(box!);
    }
    _t += dt;
    for (final s in _all) {
      s.step(dt);
    }
    if (!_down && _t >= _drop) _slam(box!);
    return _gone ? _t < _zip && !_swapped : !_down || _all.any((s) => !s.rests);
  }

  void _whoosh(Size s) {
    final x = s.width / 2;
    rear.smearTrail(Offset(x, -10), Size(s.width * .56, 96), tail: 240, travel: 100, life: .2, vertical: true);
    front.sfx('hyun', Offset(s.width * .1, -52), size: 100, rot: -.14, life: .13);
  }

  void _slam(Size s) {
    _down = true;
    // A tall card gives way by as many points as a low one, not by as much of its height.
    final give = min(.42, 64 / s.height);
    _fall
      ..x = 0
      ..v = 0;
    _wide
      ..x = 1 + give * .4
      ..to = 1;
    _high
      ..x = 1 - give
      ..to = 1;
    _tip
      ..x = 9
      ..to = 0;
    _turn
      ..x = 0
      ..to = 0;
    _bow.x = 26;
    if (strike('open') == 0) return;
    Haptic.beat();
    final x = s.width / 2, low = s.height + 2, big = (s.width / 280).clamp(1.0, 1.3), o = spot ?? Offset.zero;
    rear.sized(big)
      ..groundSlamSmoke(Offset(x, low - 4), halfW: s.width * .46, height: min(s.height * .86 + 26, 210) / big, life: .62, bolts: false)
      ..groundSlamSmoke(Offset(x, low - 16), halfW: s.width * .4, height: min(s.height * .7, 160) / big, life: .5, bolts: false)
      ..ring(Offset(x, low + 6), rx: s.width * .56, ry: 17, life: .4, w: 7);
    for (final way in const [-1.0, 1.0]) {
      final side = x + way * s.width * .5;
      front
        ..yutaponCubes(Offset(x + way * s.width * .34, -12), n: 4, speed: 260, size: 15, life: .6, grav: 250, spread: 26, dir: -pi / 2 + way * .42, arc: .9, focal: 175)
        ..puff(Offset(side - way * 26, low + 14), size: 14, n: 5, v: Offset(way * 54, 8), life: .55)
        ..puff(Offset(x + way * s.width * .2, low + 13), size: 9, n: 4, v: Offset(way * 40, 10), life: .45);
    }
    _crack(x, low + 3, s.width);
    // The word stands on the card, or under it, and stays away where it would cover something to read.
    final above = o.dy - stage.safe.top, below = stage.size.height - stage.safe.bottom - o.dy - s.height;
    if (max(above, below) > 74) front.sfx('zudon', above > 74 ? Offset(x, -min(74.0, above * .6)) : Offset(x, s.height + 58), size: min(170, max(above, below) * 1.7), rot: -.06, life: .8);
    shout(Offset(x, 0));
  }

  /// The ground gives way below the edge it landed on.
  void _crack(double x, double y, double w) {
    final p = colors, by = front.scale, lines = [
      for (final (u, a, l) in const [(-.36, 2.5, 52.0), (-.14, 1.9, 40.0), (.03, 1.45, 58.0), (.2, 1.1, 38.0), (.37, .62, 54.0)])
        [
          for (var i = 0; i <= 4; i++) Offset(x + u * w, y) + polar(a, l * i / 4 * rnd(.92, 1.08)) + polar(a + pi / 2, (i.isOdd ? 1 : -1) * (i == 0 || i == 4 ? 0 : rnd(3, 7))),
        ],
    ];
    front.add(.5, (c, k, t) {
      final grow = out(clamp01(k / .22)), left = fall(k, .4);
      if (left < .06) return;
      for (final line in lines) {
        final tips = [for (final q in line) line.first + (q - line.first) * (grow * by)];
        c.drawPath(ribbon(tips, (i) => 4.4 * (1 - i / 4) * left), flat(p.accent));
      }
    }, loud: true);
  }

  void _leave() {
    if (!d.leaving.value || _gone) return;
    _gone = true;
    _t = 0;
    final s = box;
    if (!lively || s == null || strike('close') == 0) return wake();
    Haptic.tick();
    final mid = s.center(Offset.zero), high = min(150.0, s.height * .7);
    _blade = stage.strength.loud;
    if (!_blade) after(.12, () => front.puff(mid - const Offset(0, 14), size: 15, n: 5, v: const Offset(0, -34), life: .42));
    if (_blade) {
      after(_zip, () {
        _swapped = true;
        front
          ..dialogZipDismiss(Offset(mid.dx, mid.dy + 4), bladeW: 58, bladeH: high, tailH: 150, life: .38)
          ..sfx('shu', Offset(mid.dx + 92, mid.dy - 8), size: 98, rot: -.06, life: .4);
      });
    }
    shout(mid);
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, p = colors;
    return staged(ListenableBuilder(
      listenable: frame,
      builder: (context, child) {
        final at = _gone ? inn(clamp01(_t / _zip)) : 0.0;
        // Squeezed to the width of the blade that takes over.
        final w = _wide.x * lerp(1, _blade ? .16 : .02, at), h = _high.x * lerp(1, _blade ? 1.12 : .5, at);
        return Visibility.maintain(
          visible: !_gone || (lively && !_swapped && (_blade || at < 1)),
          child: Transform(
            transform: Matrix4.identity()
              ..setEntry(3, 2, 1 / 900)
              ..translateByDouble(0, _fall.x - 30 * at, 0, 1)
              ..rotateY(_turn.x * pi / 180)
              ..rotateX(-_tip.x * pi / 180)
              ..scaleByDouble(w, h, 1, 1),
            alignment: Alignment.bottomCenter,
            transformHitTests: false,
            child: child,
          ),
        );
      },
      child: CustomPaint(
        painter: _Chrome(c, p, _bow, _turn, frame),
        child: Padding(
          padding: const EdgeInsets.all(2.5),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: RawScrollbar(
              controller: _scroll,
              thumbColor: c.text3,
              radius: const Radius.circular(3),
              thickness: 4,
              child: SingleChildScrollView(controller: _scroll, child: SizedBox(width: double.infinity, child: d.child)),
            ),
          ),
        ),
      ),
    ));
  }
}

/// The slab itself. Its upper edge sags when it lands, and in the air one sees how thick it is.
class _Chrome extends CustomPainter {
  _Chrome(this.c, this.p, this.bow, this.turn, Listenable moves) : super(repaint: moves);
  final A4Colors c;
  final FxColors p;
  final Spring bow, turn;

  static Path _box(Offset o, Size s, double bow) {
    const r = 18.0;
    final x0 = o.dx, y0 = o.dy, x1 = x0 + s.width, y1 = y0 + s.height, mx = (x0 + x1) / 2, my = (y0 + y1) / 2, out = bow * .55;
    return Path()
      ..moveTo(x0 + r, y0)
      ..quadraticBezierTo(mx, y0 + bow, x1 - r, y0)
      ..quadraticBezierTo(x1, y0, x1, y0 + r)
      ..quadraticBezierTo(x1 + out, my, x1, y1 - r)
      ..quadraticBezierTo(x1, y1, x1 - r, y1)
      ..quadraticBezierTo(mx, y1 + bow * .22, x0 + r, y1)
      ..quadraticBezierTo(x0, y1, x0, y1 - r)
      ..quadraticBezierTo(x0 - out, my, x0, y0 + r)
      ..quadraticBezierTo(x0, y0, x0 + r, y0)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    FxPainter.cost.start();
    final tilted = turn.x.abs() > 5, inside = size, path = _box(Offset.zero, inside, bow.x), side = _box(tilted ? Offset(turn.x < 0 ? 12 : -12, 4) : const Offset(5, 6), inside, bow.x);
    canvas
      ..drawPath(side, flat(c.dark ? p.deep : p.shade))
      ..drawPath(path, flat(c.surface2));
    if (tilted) canvas.drawPath(side, pen(mangaInk(c, p), 2));
    if (tilted) canvas.drawPath(path, flat(c.surface2));
    // Pressed flat, its underside shows.
    if (bow.x > 4) {
      final y = size.height - 3 - bow.x * .5;
      canvas
        ..save()
        ..clipPath(path)
        ..drawPath(
            Path()
              ..moveTo(-12, y)
              ..quadraticBezierTo(size.width / 2, y + 10 + bow.x * .2, size.width + 12, y)
              ..lineTo(size.width + 12, size.height + 16)
              ..lineTo(-12, size.height + 16)
              ..close(),
            flat(p.shade))
        ..restore();
    }
    canvas.drawPath(path, pen(mangaInk(c, p), 3));
    FxPainter.cost.stop();
  }

  @override
  bool? hitTest(Offset position) => true;
  @override
  bool shouldRepaint(_Chrome old) => old.c != c || old.p != p;
}

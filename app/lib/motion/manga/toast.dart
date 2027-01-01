import 'dart:math';

import '../../data/lang.dart';
import '../../ui/widgets.dart' show A4Button;
import '../kit.dart';

final Control mangaToast = Control(
  Style.manga,
  'toast',
  words: ['zuza'],
  leave: .36,
  skins: [Skin<NoteData>(MangaToast.new)],
  film: Film(
    (toy) => NoteData(t('motion.film.saved'), action: t('motion.film.open'), onAction: () => toy.on = false, leaving: toy.leaving, close: () => toy.on = false, role: toy.role),
    acts: [...tap(.05, y: .15, hold: .05), ...tap(2, y: .15, hold: .05)],
    shots: const [.1, .16, .2, .25, .3, .36, .45, .6, .9, 1.4, 2.12, 2.18, 2.26],
    size: const Size(340, 260),
    width: 300,
    show: (context, toy) => Column(mainAxisSize: MainAxisSize.min, children: [
      A4Button(t(toy.on ? 'motion.film.sendOff' : 'motion.film.showNote'), look: Look.text, () => toy.on = !toy.on),
      const SizedBox(height: 12),
      SizedBox(
        height: 72 * max(1, MediaQuery.textScalerOf(context).scale(1)),
        child: Leaving(
          seconds: mangaToast.leave,
          here: toy.on,
          builder: (context, leaving) => Center(child: MangaToast(NoteData(t('motion.film.saved'), action: t('motion.film.open'), onAction: () => toy.on = false, leaving: leaving, close: () => toy.on = false, role: toy.role))),
        ),
      ),
    ]),
  ),
);

/// A note that streaks in from the left as a smear, brakes in a cloud of dust and leans into it, and goes by shrinking
/// into a puff. A flick throws it out to the side.
class MangaToast extends StatefulWidget {
  const MangaToast(this.data, {super.key});
  final NoteData data;
  @override
  State<MangaToast> createState() => _MangaToastState();
}

class _MangaToastState extends State<MangaToast> with FxControl {
  // Where it is on its way: -1 at the edge of the screen, 0 at home.
  final _way = Spring(0, 280, 18), _size = Spring(1, 420, 26), _lean = Spring(0, 240, 11), _drag = Spring(0, 320, 24), _turn = Spring(0, 120, 11);
  bool _flying = false, _gone = false;
  double _far = 280, _next = 0;
  int _thrown = 0;

  NoteData get d => widget.data;
  @override
  FxRole get role => d.role;

  // Every note is a new one of these, but notes in a row must get quieter like presses in a row.
  static final _notes = Said();
  @override
  Said get said => _notes;

  @override
  void initState() {
    super.initState();
    d.leaving.addListener(_leave);
    if (!lively) return;
    _flying = true;
    _way
      ..x = -1
      ..v = 3.6;
    _turn.x = -1;
    _far = max(280, stage.size.width * .5 + 170);
    wake();
  }

  @override
  void didUpdateWidget(MangaToast old) {
    super.didUpdateWidget(old);
    if (old.data.leaving == d.leaving) return;
    old.data.leaving.removeListener(_leave);
    d.leaving.addListener(_leave);
  }

  @override
  void dispose() {
    d.leaving.removeListener(_leave);
    super.dispose();
  }

  // The next note takes its place at once, so this one is knocked out in a puff over its edge.
  @override
  void deactivate() {
    final s = !_gone && lively ? box : null;
    // First, because nothing may be looked up in the tree from here on.
    super.deactivate();
    if (s == null) return;
    for (final u in const [.12, .5, .88]) {
      front.puff(Offset(s.width * u, -5), size: rnd(8, 11), n: 4, v: Offset((u - .5) * 70, -58), life: .42);
    }
  }

  // A note as wide as the screen skids less far, so that its words stay on it.
  double get _slip => min(170, max(0, stage.size.width - (box?.width ?? 0)) + 40);
  double get _x => (_way.x < 0 ? _way.x * _far : _way.x * _slip) + _drag.x;

  @override
  bool move(double dt) {
    for (final s in [_way, _size, _lean, _drag, _turn]) {
      s.step(dt);
    }
    if (!lively) _flying = false;
    if (_flying && box != null) {
      final s = box!;
      for (_next += dt * 60 * stage.strength.count; _next > 1; _next--) {
        front.lines(Offset(_x - 6, s.height * rnd(.12, .88)), n: 1, len: 90, spread: 2, life: .22);
      }
      if (_way.x > -.036) _land(s);
    }
    return !(_way.rests && _size.rests && _lean.rests && _drag.rests && _turn.rests);
  }

  void _land(Size s) {
    _flying = false;
    if (strike() == 0) return;
    Haptic.beat();
    _lean.v = min(70, 9000 / s.width);
    final low = s.height + 3, left = _x;
    front
      ..lines(Offset(left - 4, s.height / 2), n: 9, len: 78, spread: s.height * .4, life: .4)
      ..shards(Offset(left, s.height - 6), n: 5, size: 4.6, dir: pi + .5, arc: 1.6, life: .6)
      ..puff(Offset(s.width + 26, s.height * .8), size: 7.5, n: 3, v: const Offset(26, -12), life: .6)
      ..ticks(Offset(left + s.width * .62, low + 5), dir: .5, n: 2, r: 4, len: 16)
      ..wob(Offset(s.width + 24, s.height * .4))
      ..sfx('zuza', Offset(left + s.width * .5 - 40, -30), or: Offset(left + s.width * .5 - 40, s.height + 34), size: 104, rot: -.1, life: .5, look: WordLook.dotted);
    for (final x in const [-2.0, 30.0, 66.0, 96.0]) {
      front.puff(Offset(left + x, low + 8), size: rnd(8, 13) * (x > 60 ? .7 : 1), n: 4, v: Offset(-rnd(20, 44), rnd(2, 9)), life: rnd(.65, .95));
    }
    // It brakes on its lower edge and leaves two marks on the ground.
    final p = colors, x0 = left;
    front.add(.5, (c, k, t) {
      final w = 2.6 * fall(k, .3), run = 60 * out(clamp01(k / .4));
      if (w < .3) return;
      for (final (dx, dy, l) in const [(10.0, 9.0, 1.0), (24.0, 14.0, .7)]) {
        c.drawLine(Offset(x0 + dx - run * l - 20 * k, low + 6 + dy), Offset(x0 + dx + 34 * l * (1 - k), low + 6 + dy), pen(p.bare, w * l));
      }
    });
    shout(Offset(left + s.width / 2, 0));
  }

  void _leave() {
    if (!d.leaving.value || _gone) return;
    _gone = true;
    _flying = false;
    final s = box;
    if (!lively || s == null) return wake();
    if (_thrown != 0) {
      _drag
        ..to = _thrown * (stage.size.width * .5 + s.width)
        ..v = _thrown * max(_drag.v.abs(), 900.0);
      front
        ..lines(Offset(_drag.x + (_thrown > 0 ? 0 : s.width), s.height / 2), n: 8, dir: _thrown > 0 ? pi : 0, len: 90, spread: s.height * .4, life: .3)
        ..puff(Offset(_drag.x + s.width * (.5 - _thrown * .4), s.height), size: 9, n: 4, v: Offset(-_thrown * 30, -10), life: .4);
      return wake();
    }
    // A short breath in, and then it falls together.
    _size
      ..x = 1.05
      ..v = -6
      ..to = 0;
    _lean.x = rnd(-3, 3);
    final mid = s.center(Offset.zero);
    after(.1, () {
      for (final way in const [-1.0, 1.0]) {
        front.puff(mid + Offset(way * s.width * .16, 0), size: 10, n: 4, v: Offset(way * 46, -12), life: .5);
      }
      front
        ..puff(mid, size: 13, n: 5, v: const Offset(0, -26), life: .55)
        ..kira(mid + Offset(rnd(14, 30), -22), r: 10, life: .5);
    });
    wake();
  }

  void _pull(DragUpdateDetails e) {
    _drag
      ..x += e.delta.dx
      ..to = _drag.x
      ..v = 0;
    wake();
  }

  void _let(DragEndDetails e) {
    final v = e.velocity.pixelsPerSecond.dx;
    if (_drag.x.abs() > 80 || (v.abs() > 500 && v.sign == _drag.x.sign)) {
      _thrown = _drag.x > 0 ? 1 : -1;
      _drag.v = v;
      return d.close();
    }
    _drag.to = 0;
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, p = colors, act = d.action != null;
    final card = Container(
      constraints: const BoxConstraints(minHeight: 52, maxWidth: 560),
      padding: EdgeInsets.only(left: 12, right: act ? 4 : 18),
      decoration: mangaCard(c, p, line: 2.4, shadow: const Offset(3.5, 4)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        CustomPaint(size: const Size.square(28), painter: FxPainter((canvas, size) => _mark(canvas, size, c, p), frame)),
        const SizedBox(width: 12),
        Flexible(child: Padding(padding: const EdgeInsets.symmetric(vertical: 11), child: Text(d.text, style: T.bodyM.copyWith(color: c.text, fontWeight: FontWeight.w600)))),
        if (act) ...[const SizedBox(width: 4), A4Button(d.action!, d.onAction, look: Look.text)],
      ]),
    );
    return Semantics(
      container: true,
      onDismiss: d.close,
      child: GestureDetector(
        onHorizontalDragUpdate: _pull,
        onHorizontalDragEnd: _let,
        child: staged(ListenableBuilder(
          listenable: frame,
          builder: (context, child) {
            final speed = 1 + min(1.5, ((_flying ? _way.v * 280 : _way.v * 40) + _drag.v * .3).abs() * .0017), s = max(0.0, _size.x);
            return Transform(
              transform: Matrix4.translationValues(_x, 0, 0)
                ..rotateZ((_lean.x + _drag.x * .02) * pi / 180)
                ..scaleByDouble(speed * s, s * (_gone && _thrown == 0 ? s : 1) / sqrt(speed), 1, 1),
              alignment: Alignment.center,
              transformHitTests: false,
              child: child,
            );
          },
          child: card,
        )),
      ),
    );
  }

  /// News: a spark on a round badge, that spins as it brakes.
  void _mark(Canvas c, Size size, A4Colors a, FxColors p) => c
    ..drawCircle(size.center(Offset.zero), 13, flat(role.main(a)))
    ..drawCircle(size.center(Offset.zero), 13, pen(mangaInk(a, p), 2))
    ..translate(size.width / 2, size.height / 2)
    ..rotate(_turn.x * pi)
    ..drawPath(spark(9.5, wide: .8), flat(role.onMain(a)));
}

import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

import '../../data/lang.dart';
import '../kit.dart';

final mangaHoldButton = Control(
  Style.manga,
  'hold-button',
  words: ['gigigi', 'zubaan'],
  skins: [Skin<HoldData>(MangaHoldButton.new)],
  film: Film(
    (toy) => HoldData(t('motion.film.holdDelete'), () => toy.count++, icon: A4Icons.trash2, done: t('motion.film.deleted'), role: toy.role),
    acts: tap(.05, hold: 1.5),
    shots: const [0, .2, .4, .62, .85, 1.12, 1.23, 1.27, 1.31, 1.37, 1.46, 1.62, 1.95, 2.3],
    size: const Size(330, 320),
  ),
);

/// Has to be held until it is full. It draws in the air, trembles harder and harder and cracks from both ends; at the
/// end it flies to pieces and a new one stands there. Let go earlier, it only runs empty.
class MangaHoldButton extends StatefulWidget {
  const MangaHoldButton(this.data, {super.key});
  final HoldData data;
  @override
  State<MangaHoldButton> createState() => _MangaHoldButtonState();
}

class _MangaHoldButtonState extends State<MangaHoldButton> with FxControl {
  final _squash = Spring(1, 520, 14), _pop = Spring(1, 340, 12), _tag = Spring(0, 480, 16), _shake = Spring(0, 520, 9), _tick = Spring(0, 420, 15);
  bool _held = false, _alone = false, _done = false, _negative = false, _ring = false, _crit = false;
  double _charge = 0, _t = 0, _air = 0;
  int _turn = 0;
  var _cracks = <List<Offset>>[];

  HoldData get d => widget.data;
  @override
  FxRole get role => d.role;
  bool get _on => d.onDone != null;

  @override
  void didUpdateWidget(MangaHoldButton old) {
    super.didUpdateWidget(old);
    if (d.work == old.data.work) return;
    if (d.work == Work.done) _finished();
    if (d.work == Work.failed) _refuse();
  }

  @override
  bool move(double dt) {
    _t += dt;
    final was = _charge;
    if (_held) {
      _charge = min(1, _charge + stage.passed / max(.2, d.seconds * (_alone ? 2 : 1)));
      if ((was * 8).floor() != (_charge * 8).floor()) Haptic.tick();
      if (lively) _strain(dt, was);
      if (_charge >= 1) _burst();
    } else if (_charge > 0) {
      _charge = max(0, _charge - dt * 3.4);
    }
    _tag.to = _held ? 1 : 0;
    final all = [_squash, _pop, _tag, _shake, _tick];
    for (final s in all) {
      s.step(dt);
    }
    return _held || _charge > 0 || !all.every((s) => s.rests);
  }

  void _start({bool alone = false}) {
    if (!_on || _held) return;
    _turn++;
    _crack();
    if (_done || _alone != alone) {
      setState(() {
        _done = false;
        _alone = alone;
      });
    }
    _held = true;
    _crit = false;
    _air = 0;
    _tick.to = 0;
    _squash.to = .93;
    wake();
    front.ticks(Offset(context.size!.width / 2, -6), dir: -pi / 2, r: 4, len: 12, fan: .5, life: .3);
  }

  void _stop() {
    if (!_held) return;
    _held = false;
    _squash.to = 1;
    if (_alone) setState(() => _alone = false);
    final s = context.size!, x = s.width * _charge;
    wake();
    if (_charge > .15 && strike() > 0) front.puff(Offset(x, s.height * .4), size: 6 + 5 * _charge, n: 4, v: const Offset(-30, -26), life: .55);
  }

  /// A short tap is no answer. The button says so: it starts, shakes its head and runs empty.
  void _refuse() {
    _charge = max(_charge, .14);
    _shake.v = 420;
    wake();
    if (strike() == 0) return;
    final s = context.size!, y = s.height / 2;
    front
      ..wob(Offset(-8, y), dir: -1, r: 12, life: .35)
      ..wob(Offset(s.width + 8, y), r: 12, life: .35);
  }

  /// Air and stones are sucked in, in gusts that come faster.
  void _strain(double dt, double was) {
    final s = context.size!, mid = s.center(Offset.zero);
    bool at(double q) => was < q && _charge >= q;
    if (at(.2)) {
      strike();
      front
        ..suctionLines(mid, rx: s.width * .5, ry: s.height * .5, n: 20, len: 44, life: .3)
        ..sfx('gigigi', mid + Offset(s.width * .1, -s.height / 2 - 66), or: mid + Offset(0, s.height / 2 + 44), size: 124, rot: -.06, life: d.seconds * .5);
      shout(mid);
    }
    if (_charge > .2 && _charge < .94) {
      for (_air += dt * lerp(5, 11, _charge); _air > 1; _air--) {
        final side = stage.random.nextBool() ? 1.0 : -1.0, low = stage.random.nextBool() ? 1.0 : -1.0, from = mid + Offset(side * s.width * rnd(.3, .62), low * (s.height / 2 + rnd(22, 44)));
        front
          ..pebble(from, size: rnd(7, 11), vy: -low * rnd(70, 120), drift: 0, life: .3)
          ..suctionLines(mid, rx: s.width * .5, ry: s.height * .5, n: 7, len: 26 + 22 * _charge, life: .2);
      }
    }
    if (_charge >= .72 && !_crit) {
      _crit = true;
      Haptic.beat();
      _squash
        ..x = .82
        ..to = .88;
      for (final (x, y, a) in const [(-1.0, -1.0, -2.35), (1.0, -1.0, -.78), (-1.0, 1.0, 2.35), (1.0, 1.0, .78)]) {
        front.ticks(mid + Offset(x * s.width * .49, y * s.height * .5), dir: a, n: 3, r: 7, len: 18, life: .28);
      }
    }
  }

  /// New cracks for each time, from both ends towards the middle, in parts of the button.
  void _crack() {
    const all = [
      [(.0, .44), (.13, .37), (.19, .54), (.29, .35), (.35, .46)], [(.13, .37), (.18, .16), (.21, .0)], [(.19, .54), (.17, .76), (.14, 1.0)], //
      [(1.0, .56), (.85, .46), (.77, .61), (.68, .41), (.62, .5)], [(.85, .46), (.81, .2), (.78, .0)], [(.77, .61), (.8, .8), (.83, 1.0)],
    ];
    Offset jog((double, double) q) => Offset(q.$1 + (q.$1 % 1 == 0 ? 0 : rnd(-.022, .022)), q.$2 + (q.$2 % 1 == 0 ? 0 : rnd(-.09, .09)));
    final knots = <(double, double), Offset>{};
    _cracks = [for (final line in all) [for (final q in line) knots[q] ??= jog(q)]];
  }

  void _burst() {
    final s = context.size!, mid = s.center(Offset.zero);
    _held = false;
    d.onDone!();
    if (!mounted) return;
    Haptic.beat();
    final power = strike();
    _charge = 0;
    _squash
      ..x = .68
      ..to = 1;
    if (d.work == Work.idle || d.work == Work.done) _finished();
    wake();
    if (power == 0) return;
    _pop.x = 1.24;
    _tag.x = 0;
    if (stage.strength.loud) {
      setState(() => _negative = true);
      after(.13, () => setState(() => _negative = false));
    }
    shout(mid);
    rear.inkBurst(mid, r: 136, spikes: 15, life: .44, twice: true);
    // Calm throws nothing else, and there the ring must not cross what is done.
    (stage.strength.loud ? front : rear).ring(mid, rx: 116, ry: 36, rot: rnd(-.38, -.26), life: .4, w: 11);
    front
      ..smokePlume(mid, ang: -.78 + rnd(-.1, .1), startR: 48, len: 118, headR: 27, life: .62)
      ..smokePlume(mid, ang: 2.36 + rnd(-.1, .1), startR: 48, len: 118, headR: 27, life: .62)
      ..yutaponCubes(mid, n: 8, speed: 270, size: 15, life: .72, grav: 300, spread: 40, focal: 175)
      ..shards(mid, n: 7, speed: 250, size: 7.5, dir: 0, arc: tau, grav: 220, life: .66);
    _shatter(s);
    front.sfx('zubaan', mid + Offset(2, -s.height / 2 - 60), or: mid + Offset(2, s.height / 2 + 60), size: 168, rot: -.07, life: .72);
  }

  /// The old button itself, in splinters.
  void _shatter(Size s) {
    if (!stage.strength.loud) return;
    final fill = role.main(context.c), p = colors, by = min(1.0, front.scale), n = max(4, (s.width / 38).round());
    List<Offset> edge(double y) => [for (var i = 0; i <= n; i++) Offset((i + (i % n == 0 ? 0 : rnd(-.38, .38))) / n * s.width, y)];
    final top = edge(0), low = edge(s.height);
    for (var i = 0; i < n; i++) {
      final [a, b, c, e] = [top[i], top[i + 1], low[i + 1], low[i]];
      for (final corners in i % 4 == 1 ? [[a, b, c, e]] : (i.isEven ? [[a, b, e], [b, c, e]] : [[a, b, c], [a, c, e]])) {
        final mid = corners.reduce((a, b) => a + b) / corners.length.toDouble(), slab = poly([for (final q in corners) (q - mid) * .95]), side = (mid.dx / s.width - .5) * 2 + rnd(-.2, .2), up = mid.dy < s.height * .6 ? 1.0 : .3;
        final v = Offset(side * rnd(260, 400), -rnd(180, 340) * up) * by, spin = (side < 0 ? -1 : 1) * rnd(4, 11);
        front.add(rnd(.46, .7), (canvas, k, t) {
          final q = fall(k, .3);
          if (q < .05) return;
          canvas
            ..translate(mid.dx + v.dx * t, mid.dy + v.dy * t + 560 * t * t)
            ..rotate(spin * onTwos(t))
            ..scale(q);
          cel(canvas, slab, p, lw: 1.3, light: const Offset(-2, -3.5), fill: fill, shade: p.deep, line: p.ink);
        });
      }
    }
  }

  void _finished() {
    final turn = ++_turn;
    setState(() => _done = true);
    _tick
      ..x = 0
      ..to = 1;
    after(2.4, () {
      if (turn != _turn || d.work == Work.done) return;
      setState(() => _done = false);
      _tick.to = 0;
      wake();
    });
    after(.3, () {
      if (turn != _turn || !lively) return;
      _squash.x = 1.1;
      wake();
      final s = context.size!;
      front
        ..kira(Offset(s.width + 12, -6), r: 19, life: .85)
        ..kira(Offset(s.width - 10, -24), r: 10, life: .7)
        ..kira(Offset(-14, s.height + 10), r: 14, life: .8);
      after(.06, () => front.kira(Offset(10, s.height + 22), r: 8.5, life: .64));
    });
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (!_on || (e.logicalKey != LogicalKeyboardKey.enter && e.logicalKey != LogicalKeyboardKey.space)) return KeyEventResult.ignored;
    if (e is KeyDownEvent) d.seconds == 0 ? _burst() : _start();
    if (e is KeyUpEvent) _stop();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final on = _on, quick = d.seconds == 0;
    void end(Offset at) {
      if (quick && _held && (Offset.zero & context.size!).contains(at)) {
        _burst();
      } else {
        _stop();
      }
    }

    return Semantics(
      container: true,
      button: true,
      enabled: on,
      liveRegion: _done,
      label: _done && d.done != null ? d.done : d.label,
      // Nobody can hold it with a screen reader's double tap, so that starts it, slower, and a second one stops it.
      onTap: on ? () => quick ? _burst() : (_held ? _stop() : _start(alone: true)) : null,
      onLongPress: on ? _burst : null,
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        includeSemantics: false,
        onKeyEvent: _key,
        child: FocusableActionDetector(
          enabled: on,
          mouseCursor: on ? SystemMouseCursors.click : MouseCursor.defer,
          onShowFocusHighlight: (v) => setState(() => _ring = v),
          onFocusChange: (v) => v || _alone ? null : _stop(),
          child: ExcludeSemantics(child: RawGestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            gestures: !on
                ? const {}
                : {
                    // It wins against a list that wants to scroll only once the finger has rested on it for a moment.
                    LongPressGestureRecognizer: GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
                      () => LongPressGestureRecognizer(duration: const Duration(milliseconds: 110)),
                      (g) => g
                        ..onLongPressDown = ((_) => _start())
                        ..onLongPressCancel = (() => _held && _charge < .3 ? _cancelled() : _stop())
                        ..onLongPressMoveUpdate = ((e) => (Offset.zero & context.size!).inflate(44).contains(e.localPosition) ? null : _stop())
                        ..onLongPressEnd = ((e) => end(e.localPosition)),
                    ),
                    TapGestureRecognizer: GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(TapGestureRecognizer.new, (g) => g..onTap = () => quick ? _burst() : _refuse()),
                  },
            child: staged(ListenableBuilder(
              listenable: frame,
              builder: (context, child) {
                final q = _held && lively ? _charge : 0.0, a = _t * 48, wild = q > 0 ? 1.2 + q * 2.6 : 0.0;
                return Transform(
                  transform: Matrix4.translationValues(sin(a) * wild + _shake.x, cos(a * 1.3) * wild * .7, 0)..scaleByDouble((1 + (1 - _squash.x) * .24) * _pop.x, _squash.x * _pop.x, 1, 1),
                  alignment: Alignment.center,
                  child: child,
                );
              },
              child: _face(context, on),
            )),
          )),
        ),
      ),
    );
  }

  void _cancelled() {
    _held = false;
    _squash.to = 1;
    wake();
  }

  Widget _face(BuildContext context, bool on) {
    final c = context.c, p = colors, light = c.dark ? p.fill : p.ink, dark = c.dark ? p.ink : p.fill, line = on ? mangaInk(c, p) : c.text3, r = BorderRadius.circular(16), neg = _negative;
    // The longer of the two keeps the place, so that the box never changes.
    Widget words(Color ink) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 8),
          child: Stack(alignment: Alignment.center, children: [
            for (final (say, done, here) in [(d.label, false, !_done || d.done == null), if (d.done != null) (d.done!, true, _done)])
              Visibility(
                visible: here,
                maintainSize: true,
                maintainAnimation: true,
                maintainState: true,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (done || _done) ...[CustomPaint(size: const Size(20, 16), painter: _Tick(this, role.main(c))), const SizedBox(width: 9)] else if (d.icon != null) ...[A4Icon(d.icon!, size: 20, color: ink), const SizedBox(width: 9)],
                  Flexible(child: Text(say, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: T.titleM.copyWith(color: ink, fontWeight: FontWeight.w700))),
                ]),
              ),
          ]),
        );
    final quiet = on ? (role == FxRole.danger && !_done ? c.error : line) : c.text3;
    return Stack(clipBehavior: Clip.none, children: [
      Container(
        constraints: const BoxConstraints(minWidth: 180, minHeight: 54),
        decoration: mangaCard(c, p, radius: 16, line: 2.4, shadow: const Offset(3.5, 4.5), fill: neg ? light : null, edge: neg ? light : line, flat: !on || neg),
        foregroundDecoration: _ring ? BoxDecoration(borderRadius: r, border: Border.all(color: c.accent, width: 3, strokeAlign: 2.6)) : null,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(13.6),
          child: CustomPaint(
            painter: _Charge(this, role.main(c)),
            foregroundPainter: _Cracks(this, p),
            child: Stack(alignment: Alignment.center, children: [
              words(neg ? dark : quiet),
              Positioned.fill(child: ClipRect(clipper: _Filled(this), child: Center(child: words(role.onMain(c))))),
            ]),
          ),
        ),
      ),
      // How far it is, where the finger does not hide it.
      Positioned(
        left: 0,
        right: 0,
        top: -34,
        child: IgnorePointer(
          child: ListenableBuilder(
            listenable: frame,
            builder: (context, _) => _tag.x < .03
                ? const SizedBox()
                : Align(
                    alignment: Alignment(_charge * 1.7 - .85, 0),
                    child: Transform.scale(
                      scale: _tag.x,
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(7, 1, 7, 2),
                        decoration: mangaCard(c, p, radius: 7, shadow: const Offset(2, 2.5), fill: role.main(c), edge: c.dark ? c.text : p.ink),
                        child: Text('${(_charge * 100).round()}%', textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4), style: T.labelM.copyWith(color: role.onMain(c), fontWeight: FontWeight.w700, letterSpacing: 0, fontFeatures: const [FontFeature.tabularFigures()])),
                      ),
                    ),
                  ),
          ),
        ),
      ),
    ]);
  }
}

class _Filled extends CustomClipper<Rect> {
  _Filled(this.s) : super(reclip: s.frame);
  final _MangaHoldButtonState s;
  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, size.width * s._charge, size.height);
  @override
  bool shouldReclip(_Filled old) => true;
}

/// What it has gathered so far. Its edge trembles like a liquid under pressure.
class _Charge extends CustomPainter {
  _Charge(this.s, this.fill) : super(repaint: s.frame);
  final _MangaHoldButtonState s;
  final Color fill;

  @override
  void paint(Canvas c, Size size) {
    if (s._charge <= 0) return;
    final x = size.width * s._charge, h = size.height, bite = s._held && s.lively ? 2 + 4 * s._charge : 0.0;
    c.drawPath(poly([Offset.zero, for (var i = 0; i <= 6; i++) Offset(x + (i.isOdd ? bite : 0) * (.6 + .4 * sin(s._t * 40 + i * 2.1)), h * i / 6), Offset(0, h)]), flat(fill));
  }

  @override
  bool shouldRepaint(_Charge old) => old.fill != fill;
}

class _Cracks extends CustomPainter {
  _Cracks(this.s, this.p) : super(repaint: s.frame);
  final _MangaHoldButtonState s;
  final FxColors p;

  @override
  void paint(Canvas c, Size size) {
    final path = Path();
    for (final (i, line) in s._cracks.indexed) {
      // The long ones first, their branches once they are there.
      final k = i % 3 == 0 ? span(s._charge, .42, .9) : span(s._charge, .62, .96);
      if (k <= 0) continue;
      final pts = [for (final q in line) Offset(q.dx * size.width, q.dy * size.height)];
      path.moveTo(pts.first.dx, pts.first.dy);
      final n = pts.length - 1;
      for (var j = 0; j < n && k * n > j; j++) {
        final to = Offset.lerp(pts[j], pts[j + 1], min(1, k * n - j))!;
        path.lineTo(to.dx, to.dy);
      }
    }
    if (s._charge < .42) return;
    c
      ..drawPath(path, pen(p.fill, 4.6))
      ..drawPath(path, pen(p.ink, 2.2));
  }

  @override
  bool shouldRepaint(_Cracks old) => old.p != p;
}

class _Tick extends CustomPainter {
  _Tick(this.s, this.color) : super(repaint: s.frame);
  final _MangaHoldButtonState s;
  final Color color;

  @override
  void paint(Canvas c, Size size) {
    final k = s._tick.x;
    if (k < .02) return;
    c
      ..translate(size.width / 2, size.height / 2)
      ..scale(k)
      ..drawPath(
          Path()
            ..moveTo(-7.5, .5)
            ..lineTo(-2.7, 5.3)
            ..lineTo(7.5, -5.5),
          pen(color, 4.2));
  }

  @override
  bool shouldRepaint(_Tick old) => old.color != color;
}

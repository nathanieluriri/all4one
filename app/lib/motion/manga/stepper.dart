import 'dart:math';

import 'package:flutter/services.dart';

import '../../data/lang.dart';
import '../kit.dart';

final mangaStepper = Control(
  Style.manga,
  'stepper',
  words: ['kacha'],
  skins: [Skin<AmountData>(MangaStepper.new)],
  film: Film(
    (toy) => AmountData(toy.value + 128, min: 1, max: 320, steps: 319, label: t('motion.film.goToPage'), say: (v) => '${v.round()}', onChanged: (v) => toy.value = v - 128, onAsk: () {}, role: toy.role),
    acts: [...tap(.05, x: .87, hold: .07), ...tap(1.2, x: .13, hold: .07), ...tap(2.2, x: .87, hold: 1.8)],
    shots: const [0, .16, .2, .26, .34, .44, .6, .9, 1.36, 2.9, 3.9],
    size: const Size(270, 300),
  ),
);

/// Minus, a number, plus. A step throws the old number up or down, leaves its echoes in the air and squashes the pill;
/// holding a side runs on, faster and faster.
class MangaStepper extends StatefulWidget {
  const MangaStepper(this.data, {super.key});
  final AmountData data;
  @override
  State<MangaStepper> createState() => _MangaStepperState();
}

class _MangaStepperState extends State<MangaStepper> with FxControl {
  static const _cap = 46.0, _pad = 5.0;
  final _squash = Spring(1, 480, 16), _tilt = Spring(0, 300, 12), _roll = Spring(0, 520, 18), _gap = Spring(0, 420, 13), _lit = Spring(0, 620, 34);
  late double _v = widget.data.value;
  int _side = 0, _held = 0, _ran = 0, _turn = 0;
  double _wait = 0;
  bool _ring = false;

  AmountData get d => widget.data;
  @override
  FxRole get role => d.role;
  bool _can(int by) => d.onChanged != null && d.next(by, _v) != _v;
  TextStyle get _style => T.headline.copyWith(fontSize: 26, height: 1.15, letterSpacing: -.4, fontWeight: FontWeight.w700, fontFeatures: const [FontFeature.tabularFigures()]);

  @override
  void didUpdateWidget(MangaStepper old) {
    super.didUpdateWidget(old);
    _v = d.value;
  }

  @override
  bool move(double dt) {
    if (_held != 0) _run(dt);
    for (final s in [_squash, _tilt, _roll, _gap, _lit]) {
      s.step(dt);
    }
    return _held != 0 || ![_squash, _tilt, _roll, _gap, _lit].every((s) => s.rests);
  }

  void _down(int by) {
    _side = _held = by;
    _ran = 0;
    _wait = .42;
    _lit.x = _lit.to = 1;
    _squash.to = .94;
    _tilt.to = by * 1.6;
    wake();
  }

  void _let() {
    if (_ran > 0) d.onEnd?.call(_v);
    _held = _ran = 0;
    _dim();
    _squash.to = 1;
    _tilt.to = 0;
    wake();
  }

  void _dim() {
    final turn = ++_turn;
    after(.16, () {
      if (_held != 0 || turn != _turn) return;
      _lit.to = 0;
      wake();
    });
  }

  void _run(double dt) {
    for (_wait -= dt; _wait <= 0 && _held != 0;) {
      if (!_can(_held)) {
        final by = _held;
        _let();
        return _bump(by);
      }
      _ran++;
      // Long ways, like the pages of a book, go in tens after a while.
      final far = _ran > 14 && (d.steps ?? 20) > 100;
      _wait += far ? .09 : max(.055, .17 - _ran * .01);
      _step(_held * (far ? 10 : 1));
    }
  }

  void _tapped(int by) {
    final ran = _ran > 0;
    _let();
    if (ran) return;
    if (!_can(by)) return _bump(by);
    _step(by);
    d.onEnd?.call(_v);
  }

  /// It can't go on: the pill runs against a wall.
  void _bump(int by) {
    _tilt.x = by * 5;
    _squash.x = .94;
    wake();
    if (strike() == 0) return;
    final s = context.size!;
    front.wob(Offset(by > 0 ? s.width + 8 : -8, s.height / 2), dir: by.sign.toDouble(), r: 12, life: .32);
  }

  void _step(int by) {
    final was = d.tell(_v), to = d.next(by, _v), way = by.sign, run = _ran > 0;
    _v = to;
    d.onChanged!(to);
    if (!mounted) return;
    Haptic.tick();
    _side = way;
    _lit.x = 1;
    _roll.x = way * (run ? 9 : 14);
    _gap.x = run ? .5 : 1;
    if (!run) {
      _squash.x = .84;
      _tilt.x = way * 3.8;
    }
    wake();
    final s = context.size, power = run ? 1.0 : strike();
    if (power == 0 || s == null) return;
    final mid = s.center(Offset.zero), cap = Offset(way > 0 ? s.width - _pad - _cap / 2 : _pad + _cap / 2, mid.dy), up = way > 0 ? -1.0 : 1.0;
    if (run) return _spray(mid, cap, was, up);
    final style = _style.copyWith(fontSize: _style.fontSize! * _grown);
    final p = colors, f = front.dyed(FxColors(p.fill, p.night ? p.shade : p.deep, p.deep, p.night ? p.deep : p.line, p.accent, p.ink, p.word, p.edge, night: p.night));
    f.afterimageRoll(mid + Offset(0, up * 14), was, d.tell(to), style, dir: up, dist: 100, life: .5);
    _wedges(cap, way);
    front
      ..puff(cap + Offset(way * 26, 16), size: 8, n: 3, v: Offset(way * 26, 8), life: .44)
      ..puff(cap + Offset(way * 30, -8), size: 4.5, n: 2, v: Offset(way * 34, -14), life: .34)
      ..sfx('kacha', mid + Offset(way * 94, up * 52), or: mid + Offset(way * 94, -up * 52), size: 100, rot: way * .14, life: .5);
  }

  /// While it runs, one echo a step and a little dust: the faster, the further.
  void _spray(Offset mid, Offset cap, String was, double up) {
    final p = colors, fast = clamp01(_ran / 16), style = _style.copyWith(fontSize: _style.fontSize! * _grown), dx = rnd(-10, 10) * fast, far = lerp(46, 104, fast);
    final text = TextPainter(textDirection: TextDirection.ltr, text: TextSpan(text: was, style: style.copyWith(color: p.night ? p.shade : p.deep)))..layout();
    front.add(.34, (c, k, t) {
      final s = .92 * fall(k, .3);
      if (s < .1) return;
      c
        ..translate(mid.dx + dx * k, mid.dy + up * (18 + far * out(k)))
        ..scale(s, s * (1 + .3 * (1 - k)));
      text.paint(c, Offset(-text.width / 2, -text.height / 2));
    });
    final way = cap.dx > mid.dx ? 1.0 : -1.0;
    if (_ran % 3 == 1) front.puff(cap + Offset(way * 26, 14), size: 5 + 3 * fast, n: 3, v: Offset(way * (24 + 50 * fast), rnd(-10, 8)), life: .4);
    if (_ran % 4 == 2) front.ticks(cap, dir: way > 0 ? rnd(-.5, .5) : pi + rnd(-.5, .5), n: 3, r: 26, len: 10 + 8 * fast, fan: .5, life: .24);
  }

  /// The heavy strokes that fly off a pressed side.
  void _wedges(Offset cap, int way) {
    final by = front.scale, accent = colors.accent;
    final all = [
      for (final (a, long, w) in const [(-1.02, 42.0, 11.0), (-.42, 28.0, 8.5), (.95, 34.0, 9.5)]) (a: (way > 0 ? a : pi - a) + rnd(-.09, .09), long: long * by * rnd(.86, 1.12), w: w * by * rnd(.9, 1.1)),
    ];
    front.add(.34, (c, k, t) {
      final s = back(clamp01(t / .06)), gone = inn(span(k, .42, 1)), path = Path();
      for (final (:a, :long, :w) in all) {
        final r0 = 18 + long * gone, r1 = 18 + long * s, half = w / 2 * s * (1 - gone);
        if (r1 - r0 < 1) continue;
        final tip = cap + polar(a, r1), side = polar(a + pi / 2, half);
        path.addPolygon([cap + polar(a, r0), tip + side, tip - side], true);
      }
      c.drawPath(path, flat(accent));
    });
  }

  double get _grown => (MediaQuery.textScalerOf(context).scale(26) / 26).clamp(1, 1.8);

  double _wide(BuildContext context) {
    var w = 0.0;
    for (final v in {d.min, (d.min + d.max) / 2, d.max, _v}) {
      final t = TextPainter(textDirection: TextDirection.ltr, text: TextSpan(text: d.tell(v), style: _style), textScaler: TextScaler.linear(_grown))..layout();
      w = max(w, t.width);
      t.dispose();
    }
    return max(56, w) + 38;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, p = colors, on = d.onChanged != null, ink = on ? mangaInk(c, p) : c.text3, high = max(_cap, 38 * _grown) + _pad * 2;
    Widget cap(int by) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: on ? (_) => _down(by) : null,
          onTapCancel: on ? _let : null,
          onTap: on ? () => _tapped(by) : null,
          child: MouseRegion(
            cursor: _can(by) ? SystemMouseCursors.click : MouseCursor.defer,
            child: SizedBox(
              width: _cap + _pad,
              child: Padding(
                padding: EdgeInsets.only(left: by < 0 ? _pad : 0, right: by > 0 ? _pad : 0),
                child: Center(child: CustomPaint(size: const Size.square(_cap), painter: _Cap(this, by, _can(by) ? ink : c.text3, role.main(c), role.onMain(c)))),
              ),
            ),
          ),
        );
    final number = ListenableBuilder(
      listenable: frame,
      builder: (context, child) => CustomPaint(painter: _Brackets(ink, _gap.x), child: Transform.translate(offset: Offset(0, _roll.x), child: child)),
      child: Center(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 15), child: FittedBox(fit: BoxFit.scaleDown, child: Text(d.tell(_v), maxLines: 1, textScaler: TextScaler.linear(_grown), style: _style.copyWith(color: ink))))),
    );
    final face = Container(
      height: high + 4.8,
      decoration: mangaCard(c, p, radius: high / 2, line: 2.4, shadow: const Offset(3.5, 4.5), edge: ink, flat: !on),
      foregroundDecoration: _ring ? BoxDecoration(borderRadius: BorderRadius.circular(high / 2), border: Border.all(color: c.accent, width: 3, strokeAlign: 2.4)) : null,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        cap(-1),
        Flexible(
          child: SizedBox(
            width: _wide(context),
            height: high,
            child: d.onAsk == null || !on ? number : GestureDetector(behavior: HitTestBehavior.opaque, onTap: d.onAsk, child: MouseRegion(cursor: SystemMouseCursors.text, child: number)),
          ),
        ),
        cap(1),
      ]),
    );
    void key(int by) {
      if (!_can(by)) return _bump(by.sign);
      _step(by);
      d.onEnd?.call(_v);
      _dim();
    }

    return Semantics(
      container: true,
      slider: true,
      enabled: on,
      label: d.label,
      value: d.tell(_v),
      increasedValue: _can(1) ? d.tell(d.next(1, _v)) : null,
      decreasedValue: _can(-1) ? d.tell(d.next(-1, _v)) : null,
      onIncrease: _can(1) ? () => key(1) : null,
      onDecrease: _can(-1) ? () => key(-1) : null,
      onTap: on ? d.onAsk : null,
      excludeSemantics: true,
      child: FocusableActionDetector(
        enabled: on,
        onShowFocusHighlight: (v) => setState(() => _ring = v),
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.arrowRight): _By(1),
          SingleActivator(LogicalKeyboardKey.arrowUp): _By(1),
          SingleActivator(LogicalKeyboardKey.arrowLeft): _By(-1),
          SingleActivator(LogicalKeyboardKey.arrowDown): _By(-1),
          SingleActivator(LogicalKeyboardKey.pageUp): _By(10),
          SingleActivator(LogicalKeyboardKey.pageDown): _By(-10),
        },
        actions: {
          _By: CallbackAction<_By>(onInvoke: (i) => key(i.by)),
          if (d.onAsk != null) ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => d.onAsk!()),
        },
        child: ListenableBuilder(
          listenable: frame,
          builder: (context, child) => Transform(
            transform: Matrix4.rotationZ(_tilt.x * pi / 180)..scaleByDouble(1 + (1 - _squash.x) * .24, _squash.x, 1, 1),
            alignment: Alignment.center,
            child: child,
          ),
          child: face,
        ),
      ),
    );
  }
}

class _By extends Intent {
  const _By(this.by);
  final int by;
}

/// A round side of the pill with its sign. Under a finger it fills, and the sign grows heavy.
class _Cap extends CustomPainter {
  _Cap(this.s, this.by, this.ink, this.fill, this.on) : super(repaint: s.frame);
  final _MangaStepperState s;
  final int by;
  final Color ink, fill, on;

  @override
  void paint(Canvas c, Size size) {
    final mid = size.center(Offset.zero), lit = s._side == by ? clamp01(s._lit.x) : 0.0, r = 7.5 + 1.5 * lit;
    if (lit > .02) c.drawCircle(mid, size.width / 2 * lit, flat(fill));
    final line = pen(lit > .5 ? on : ink, 3.6 + .8 * lit);
    c.drawLine(mid - Offset(r, 0), mid + Offset(r, 0), line);
    if (by > 0) c.drawLine(mid - Offset(0, r), mid + Offset(0, r), line);
  }

  @override
  bool shouldRepaint(_Cap old) => old.ink != ink || old.fill != fill;
}

/// The two brackets round the number. They jump apart when it changes.
class _Brackets extends CustomPainter {
  _Brackets(this.ink, this.gap);
  final Color ink;
  final double gap;

  @override
  void paint(Canvas c, Size s) {
    final h = min(24.0 + gap * 5, s.height - 14), y = (s.height - h) / 2, line = pen(ink, 3, round: false);
    for (final (x, way) in [(6 - gap * 4, 1.0), (s.width - 6 + gap * 4, -1.0)]) {
      c.drawPath(
          Path()
            ..moveTo(x + way * 6, y)
            ..lineTo(x, y)
            ..lineTo(x, y + h)
            ..lineTo(x + way * 6, y + h),
          line);
    }
  }

  @override
  bool shouldRepaint(_Brackets old) => old.gap != gap || old.ink != ink;
}

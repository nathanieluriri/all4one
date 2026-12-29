import 'dart:math';

import 'package:flutter/services.dart';

import '../../data/lang.dart';
import '../kit.dart';
import 'paint.dart';

final soapSlider = Control(
  Style.soap,
  'slider',
  skins: [Skin<AmountData>(SoapSlider.new)],
  film: Film(
    (toy) => AmountData(toy.value, min: 0, max: 1, onChanged: (v) => toy.value = v, label: t('motion.film.warmth'), role: toy.role),
    start: (toy) => toy.value = .3,
    pose: (toy) => toy.value = .45,
    acts: [...drag(.1, .4, (.33, .5), (.84, .5)), ...drag(2.6, .3, (.8, .5), (.3, .5))],
    shots: const [0, .2, .3, .42, .55, .75, 1, 1.3, 1.7, 2.3, 2.75, 2.9, 3.1, 3.6],
    size: const Size(300, 150),
    width: 250,
  ),
);

/// The filled part is a film that ends in a round bubble. That one runs after the finger and hands out a smaller bubble
/// with the value in it. When the hand comes to rest, small bubbles gather in the corners, melt together and are drunk
/// by the film.
class SoapSlider extends StatefulWidget {
  const SoapSlider(this.data, {super.key});
  final AmountData data;
  @override
  State<SoapSlider> createState() => _SoapSliderState();
}

class _Nudge extends Intent {
  const _Nudge(this.by);
  final int by;
}

/// A small bubble in a corner of the film: it comes at [born], and at [end] goes into [into], or into the film.
class _Bit {
  _Bit(this.bub, this.r, this.born, this.end, this.into);
  final Bub bub;
  final double r, born, end;
  final _Bit? into;
  bool drunk = false;
}

class _SoapSliderState extends State<SoapSlider> with FxControl, Soapy {
  static const _edge = 21.0, _r = 17.0, _mid = 24.0, _thick = 13.0;
  late final _at = Spring(widget.data.part, 760, 44);
  final _pane = Bub(Offset.zero, const Size(20, _thick), glow: 1, calm: 0, corner: 11), _thumb = Bub(Offset.zero, const Size(_r, _r), glow: .3, fill: 1, reach: 12, nm: 110, calm: .4), _say = Bub(Offset.zero, Size.zero, k: 420, d: 24, nm: 40, reach: 26);
  final _bits = <_Bit>[];
  bool _hand = false, _ring = false, _gather = false;
  double _still = 0, _charge = 0, _last = 0, _shift = 0, _shed = 0, _t = 0;
  int _shown = 0, _stops = 0;

  AmountData get d => widget.data;
  @override
  FxRole get role => d.role;
  double get _wide => box?.width ?? 0;

  /// In a comic that is read from the right the whole slider is mirrored, but what it throws and says must not be.
  double get _way {
    final b = context.findRenderObject();
    return b is RenderBox && b.attached && b.getTransformTo(null).entry(0, 0) < 0 ? -1 : 1;
  }

  double _x(double part) => lerp(_edge, max(_edge, _wide - _edge), part);

  @override
  void didUpdateWidget(SoapSlider old) {
    super.didUpdateWidget(old);
    final to = d.part;
    if (to == _at.to) return;
    if (d.steps != null && _hand && d.steps! <= 60) Haptic.tick();
    _at.to = to;
    // What plays or is pushed on from elsewhere just moves on.
    if (!_hand && !_gather && (to - _at.x).abs() < .02) {
      _at.x = to;
    } else {
      _gather = true;
      _still = 0;
      stir();
    }
  }

  @override
  bool move(double dt) {
    _t += dt;
    final was = _at.x, x = _x(_at.step(dt)), v = _at.v, run = min(6.0, v.abs());
    // It gets longer the faster it goes, and rings when it stops.
    _thumb.hit(run * 1.5 * dt * 9);
    flow += dt * run * .35;
    _charge = min(1.4, _charge + (_at.x - was).abs() * 3.2);
    var busy = flows(dt) | !_at.rests | _thumb.step(dt) | _pane.step(dt);
    if (_wide > 0) _say.x.to = _x(_at.x) + _shift * _way;
    busy |= _say.step(dt);
    if (lively && run > 1.6 && stage.strength.loud) _trail(dt, x, v);
    if (_gather && lively && run < .1) {
      _still += dt;
      if (_still > (_hand ? .16 : .07)) {
        _gather = false;
        if (_charge > .08) _bloom(min(1.2, _charge));
        _charge = 0;
      }
      busy = true;
    }
    if (_bits.isNotEmpty) busy |= _melt(dt, x);
    return busy;
  }

  /// Beads that a fast hand leaves behind in the air.
  void _trail(double dt, double x, double v) {
    for (_shed += dt * v.abs() * 2.2 * stage.strength.count; _shed > 1; _shed--) {
      final way = _way, at = Offset(x * way - v.sign * way * rnd(10, 26), _mid - rnd(6, 14)), color = Soap.film(rnd(200, 600)), r = rnd(1.6, 3.8), up = rnd(24, 46), look = ink, turn = rnd(tau);
      front.add(rnd(.5, .9), (c, k, t) => Soap.bead(c, at + Offset(sin(t * 5 + turn) * 3 - v.sign * way * 16 * out(k), -up * t), r * fall(k, .8), color, look, longer: r * .2 * exp(-4 * t) * cos(18 * t)));
    }
  }

  /// Where the small ones gather: heavy at the end that moved, some strays at the other. Every stop is another pile.
  void _bloom(double much) {
    _bits.clear();
    final right = _x(_at.to) - _r * .3, left = 6.0, wide = right - left, top = _mid - _thick, low = _mid + _thick, turn = _stops++ % 2 == 0 ? 1.0 : -1.0, big = .8 + .25 * much;
    if (wide < 34) return;
    double y(double at) => _mid + at * turn;
    _Bit bit(double x, double at, double r, double born, double end, [_Bit? into]) {
      final by = r * big * rnd(.88, 1.14), b = _Bit(Bub(Offset((x + rnd(-1.5, 1.5)).clamp(left + 3, right), y(at).clamp(top + by * .6, low - by * .6)), Size.zero, k: 300, d: 17, glow: 1, nm: rnd(-120, 260), calm: 0), by, born, end * rnd(.94, 1.06), into);
      _bits.add(b);
      return b;
    }

    final main = bit(right - 15, 8, 6.6, .02, 1.28), second = bit(right - 17, -9, 5, .06, 1.0);
    bit(right - 25, 10, 4.2, .1, .5, main);
    bit(right - 6, 4, 3.4, .14, .62, main);
    if (wide > 70) bit(right - 27, -10, 3.3, .18, .56, second);
    if (wide > 90) {
      final stray = bit(left + 9, -8, 4.8, .1, 1.14);
      bit(left + 18, -10, 2.9, .22, .7, stray);
      bit(left + 11, 10, 3.9, .16, .86);
    }
    _t = 0;
    stir();
  }

  bool _melt(double dt, double x) {
    _bits.removeWhere((b) => b.drunk && b.bub.r < .6);
    for (final b in _bits) {
      if (_t < b.born) continue;
      if (_t < b.end) {
        b.bub.to(b.bub.at, Size.square(b.r));
      } else if (!b.drunk) {
        b.drunk = true;
        final to = b.into;
        if (to != null && !to.drunk) {
          b.bub
            ..reach = 0
            ..to(to.bub.at, Size.zero);
          to.bub
            ..to(to.bub.at, Size.square(sqrt(to.r * to.r + b.r * b.r) * 1.04))
            ..puff(40)
            ..hit(1.6, (to.bub.at - b.bub.at).direction);
        } else {
          b.bub.to(Offset(lerp(b.bub.at.dx, x / 2, .12), _mid), Size.zero);
          _pane.puff(16);
          _thumb.hit(1.1);
        }
      }
      b.bub.step(dt);
    }
    return _bits.isNotEmpty;
  }

  void _hold(bool on) {
    _hand = on;
    _shown++;
    if (on) {
      strike();
      // The small ones are gulped down.
      for (final b in _bits) {
        b
          ..drunk = true
          ..bub.to(b.bub.at, Size.zero);
      }
      _thumb
        ..w.to = _r + 1.5
        ..h.to = _r + 1.5
        ..hit(1.4, rnd(pi));
      _open(true);
    }
    stir();
  }

  /// The value may be read for a moment after the hand has gone.
  void _loose() {
    _hold(false);
    _thumb
      ..w.to = _r
      ..h.to = _r
      ..hit(1.2, rnd(pi));
    final now = _shown;
    if (!lively) return _open(false);
    after(.6, () => now == _shown ? _open(false) : null);
  }

  Size _words = const Size(40, 24);
  bool _shows = false;
  void _open(bool on) {
    _shows = on;
    _measure();
    if (on && _say.r < 2) _say.put(Offset(_x(_at.x), _mid));
    final h = _words.height / 2 + 6;
    _say.to(Offset(_x(_at.to), on ? _mid - _r - 7 - h : _mid), on ? Size(max(h, _words.width / 2 + 12), h) : Size.zero);
    if (!on && lively && _say.r > 8) Soap.pinch(front, ink, Offset(_x(_at.x) * _way, _mid - _r - 4), const Offset(0, -1));
    wake();
  }

  /// The bubble has room for what it says and stays on the screen.
  void _measure() {
    final text = TextPainter(textDirection: TextDirection.ltr, textScaler: MediaQuery.textScalerOf(context), text: TextSpan(text: d.tell(d.value), style: _style))..layout();
    _words = text.size;
    text.dispose();
    final half = _words.width / 2 + 16, wide = stage.size.width, mid = (spot?.dx ?? 0) + _x(_at.to) * _way;
    _shift = wide < half * 2 + 8 ? 0 : mid.clamp(half + 2, wide - half - 2) - mid;
  }

  TextStyle get _style => T.labelL.copyWith(color: context.c.text, fontWeight: FontWeight.w700, fontFeatures: const [FontFeature.tabularFigures()]);

  void _set(double dx) {
    final v = d.at((dx - _edge) / max(1, _wide - _edge * 2)), end = v != d.value && (v == d.min || v == d.max);
    if (v != d.value) d.onChanged!(v);
    _last = v;
    if (_shows) {
      _measure();
      final h = _words.height / 2 + 6;
      _say
        ..w.to = max(h, _words.width / 2 + 12)
        ..h.to = h;
    }
    if (!end) return;
    Haptic.beat();
    if (lively) _thumb.hit(4);
    if (lively) _pane.puff(30);
  }

  void _tap(TapUpDetails e) {
    _set(e.localPosition.dx);
    d.onEnd?.call(_last);
    Haptic.tick();
    _loose();
  }

  void _nudge(int by) {
    if (d.onChanged == null) return;
    d.nudge(by);
    _hold(true);
    _loose();
  }

  void _paint(Canvas c, Size size) {
    final a = context.c, on = d.onChanged != null, look = on ? ink : SoapInk.off(a, role), x = lerp(_edge, max(_edge, size.width - _edge), _at.x);
    behind(c);
    final rail = RRect.fromLTRBR(2, _mid - _thick - 3, size.width - 2, _mid + _thick + 3, const Radius.circular(14));
    c
      ..drawRRect(rail, flat(a.surface2))
      ..drawRRect(rail.deflate(.6), pen(a.track, 1.2));
    if (d.usual case final u?) {
      final at = lerp(_edge, size.width - _edge, clamp01((u - d.min) / (d.max - d.min)));
      c.drawLine(Offset(at, _mid - 5), Offset(at, _mid + 5), pen(a.text3, 2));
    }
    // From the left end of the rail to the middle of the round one.
    final from = 5.0 - (_pane.h.x - _thick), to = max(from + 12, x);
    _pane.w.x = _pane.w.to = (to - from) / 2;
    _pane
      ..x.x = _pane.x.to = (from + to) / 2
      ..y.x = _pane.y.to = _mid;
    _thumb.put(Offset(x, _mid));
    final far = _at.v.abs() > .05 || _hand;
    Soap.paint(c, Foam([_pane, _thumb, if (_say.r > 1) _say], solid: on ? .55 : .8, lean: a.dark && role != FxRole.read ? .55 : .3, grain: 52, center: Offset(0, _mid), shadow: .5), look, flow, moving: far);
    if (_ring) c.drawCircle(Offset(x, _mid), _r + 5, pen(role.main(a), 2.5));
    if (_bits.isNotEmpty) Soap.paint(c, Foam([for (final b in _bits) b.bub], solid: .12, grain: 24, shadow: 0), look, flow);
    // What is taken hold of.
    c.drawCircle(Offset(x, _mid), 3.2, flat(on ? (a.dark ? role.main(a) : role.colors(a).line) : a.text3));
  }

  @override
  Widget build(BuildContext context) {
    final on = d.onChanged != null;
    return Semantics(
      slider: true,
      enabled: on,
      label: d.label,
      value: d.tell(d.value),
      increasedValue: d.tell((d.value + d.step).clamp(d.min, d.max)),
      decreasedValue: d.tell((d.value - d.step).clamp(d.min, d.max)),
      onIncrease: on ? () => _nudge(1) : null,
      onDecrease: on ? () => _nudge(-1) : null,
      child: FocusableActionDetector(
        enabled: on,
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.arrowRight): _Nudge(1),
          SingleActivator(LogicalKeyboardKey.arrowUp): _Nudge(1),
          SingleActivator(LogicalKeyboardKey.arrowLeft): _Nudge(-1),
          SingleActivator(LogicalKeyboardKey.arrowDown): _Nudge(-1),
          SingleActivator(LogicalKeyboardKey.pageUp): _Nudge(3),
          SingleActivator(LogicalKeyboardKey.pageDown): _Nudge(-3),
          SingleActivator(LogicalKeyboardKey.home): _Nudge(-9999),
          SingleActivator(LogicalKeyboardKey.end): _Nudge(9999),
        },
        actions: {_Nudge: CallbackAction<_Nudge>(onInvoke: (i) => _nudge(i.by))},
        mouseCursor: on ? SystemMouseCursors.click : MouseCursor.defer,
        onShowFocusHighlight: (v) => setState(() => _ring = v),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: on ? (_) => _hold(true) : null,
          onTapUp: on ? _tap : null,
          onTapCancel: on ? _loose : null,
          onHorizontalDragStart: on
              ? (e) {
                  _hold(true);
                  _set(e.localPosition.dx);
                }
              : null,
          onHorizontalDragUpdate: on ? (e) => _set(e.localPosition.dx) : null,
          onHorizontalDragCancel: on ? _loose : null,
          onHorizontalDragEnd: on
              ? (_) {
                  d.onEnd?.call(_last);
                  _loose();
                }
              : null,
          child: ExcludeSemantics(
            child: SizedBox(
              height: 48,
              width: double.infinity,
              child: Stack(clipBehavior: Clip.none, children: [
                Positioned.fill(child: filmed(_paint)),
                Positioned.fill(child: Flow(clipBehavior: Clip.none, delegate: _Float(this), children: [Text(d.tell(d.value), maxLines: 1, style: _style)])),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Carries the value in its bubble.
class _Float extends FlowDelegate {
  _Float(this.s) : super(repaint: s.frame);
  final _SoapSliderState s;
  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints box) => const BoxConstraints();

  @override
  void paintChildren(FlowPaintingContext c) {
    final size = c.getChildSize(0)!, b = s._say, by = clamp01((b.h.x - 6) / max(1, size.height / 2));
    if (by < .12) return;
    c.paintChild(0, transform: Matrix4.translationValues(b.x.x, b.y.x, 0)
      ..scaleByDouble(by * s._way, by, 1, 1)
      ..translateByDouble(-size.width / 2, -size.height / 2, 0, 1));
  }

  @override
  bool shouldRepaint(_Float old) => old.s != s;
}

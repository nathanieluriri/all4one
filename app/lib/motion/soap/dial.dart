import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../../data/lang.dart';
import '../kit.dart';
import 'paint.dart';

final soapDial = Control(
  Style.soap,
  'dial',
  skins: [Skin<AmountData>(SoapDial.new)],
  film: Film(
    (toy) => AmountData(5 + toy.value * 85, min: 5, max: 90, steps: 17, usual: 30, label: t('narration.sleep.title'), say: (v) => t('common.minutes', {'n': v.round()}), onChanged: (v) => toy.value = (v - 5) / 85, role: toy.role),
    start: (toy) => toy.value = 2 / 17,
    pose: (toy) => toy.value = 5 / 17,
    acts: [..._round(.1, .7, 167, 330), ..._round(2.2, .3, 330, 415)],
    shots: const [0, .2, .35, .5, .65, .8, 1, 1.5, 2.1, 2.35, 2.5, 2.56, 2.64, 2.8, 3.2],
    size: const Size(300, 270),
    width: 240,
  ),
);

/// A finger that goes round, for the film.
List<Act> _round(double at, double seconds, double from, double to) {
  (double, double) on(double degrees) => (.5 + cos(degrees * pi / 180) * .36, .5 + sin(degrees * pi / 180) * .36);
  final n = (seconds * 60).ceil();
  return [
    (at, (f) => f.down(on(from).$1, on(from).$2)),
    for (var i = 1; i <= n; i++) (at + i / 60, (f) => f.move(on(lerp(from, to, i / n)).$1, on(lerp(from, to, i / n)).$2)),
    (at + (n + 1) / 60, (f) => f.up()),
  ];
}

const _low = pi * .75, _span = pi * 1.5;

/// A disc of film that is turned by its rim. The hand winds its colours up into a whirl, which runs on and unwinds when
/// the hand is gone. The value itself never runs on. At either end it bounces and a ring runs over it.
class SoapDial extends StatefulWidget {
  const SoapDial(this.data, {super.key});
  final AmountData data;
  @override
  State<SoapDial> createState() => _SoapDialState();
}

class _By extends Intent {
  const _By(this.by);
  final int by;
}

class _SoapDialState extends State<SoapDial> with FxControl, Soapy {
  late final _ang = Spring(_low + widget.data.part * _span, 520, 34);
  final _swirl = Spring(0, 12, 6.2), _grip = Spring(0, 300, 22);
  final _disc = Bub(Offset.zero, Size.zero, k: 210, d: 13, glow: .8), _bead = Bub(Offset.zero, Size.zero, glow: .15, fill: 1, nm: 130, reach: 15);
  late double _v = widget.data.value;
  double _turned = 0, _wave = -1, _was = 0, _moved = 0, _loose = 0;
  int? _pointer;
  bool _ring = false, _turns = false;

  AmountData get d => widget.data;
  @override
  FxRole get role => d.role;
  double get _k => (box?.width ?? 240) / 240;
  Offset get _mid => Offset(120, 120) * _k;
  double _part(double v) => d.max == d.min ? 0 : clamp01((v - d.min) / (d.max - d.min));

  @override
  void didUpdateWidget(SoapDial old) {
    super.didUpdateWidget(old);
    if ((d.value - _v).abs() < 1e-9 && d.min == old.data.min && d.max == old.data.max) return;
    _v = d.value;
    _ang.to = _low + d.part * _span;
    stir();
  }

  @override
  bool move(double dt) {
    final was = _ang.x, by = _ang.step(dt) - was;
    if (lively) {
      _turned += by * .55;
      _swirl.x = (_swirl.x + by * 1.5).clamp(-4.2, 4.2);
      flow += by.abs() * .35;
      _disc.hit(min(1, by.abs() * 5));
    }
    if (_wave >= 0) {
      _wave += dt;
      if (_wave > .62 || !lively) _wave = -1;
    }
    _swirl.step(dt);
    if (_pointer == null) Bub.still(_swirl);
    _grip.step(dt);
    final r = 80 * _k * (1 + .02 * _grip.x + min(.03, _swirl.x.abs() * .008));
    _disc.to(_mid, Size.square(r));
    return flows(dt) | _disc.step(dt) | _bead.step(dt) | !_ang.rests | !_swirl.rests | !_grip.rests | (_wave >= 0);
  }

  // ---------------------------------------------------------------- the hand

  double _way(Offset at) => (at - _mid).direction;

  /// How far on is this from that, the short way round.
  static double _far(double to, double from) => (to - from + pi * 3) % tau - pi;

  void _down(PointerDownEvent e) {
    if (_pointer != null || e.buttons > 1) return;
    _pointer = e.pointer;
    _moved = 0;
    _was = _way(e.localPosition);
    _loose = _part(_v);
    // On the rim it goes where the finger is; on the disc it is only turned with it.
    _turns = (e.localPosition - _mid).distance < 56 * _k;
    _grip.to = 1;
    if (lively) _bead.hit(2);
    strike();
    if (!_turns) _point(e.localPosition, first: true);
    stir();
  }

  void _point(Offset at, {bool first = false}) {
    if ((at - _mid).distance < 10) return;
    final way = _way(at);
    if (_turns) {
      final by = _far(way, _was);
      _was = way;
      _moved += by.abs();
      if (_moved < .06) return;
      _loose = d.loop ? (_loose + by / _span) % 1 : clamp01(_loose + by / _span);
      return _set(d.at(_loose));
    }
    _moved += _far(way, _was).abs();
    _was = way;
    final a = (way - _low) % tau;
    // In the gap at the bottom it stays at the nearer end, and does not jump from one to the other.
    var part = a <= _span ? a / _span : (a - _span < (tau - _span) / 2 ? 1.0 : 0.0);
    if (!first && !d.loop && (part - _part(_v)).abs() > .6) part = _part(_v) > .5 ? 1 : 0;
    _set(d.at(part));
  }

  void _set(double v) {
    if ((v - _v).abs() < 1e-9) return;
    final was = _v, u = d.usual;
    _v = v;
    d.onChanged!(v);
    if (!mounted) return;
    _ang.to = _low + _part(v) * _span;
    u != null && (v - u) * (was - u) <= 0 ? Haptic.beat() : Haptic.tick();
    stir();
    if (!lively || d.loop || v != d.min && v != d.max) return;
    Haptic.beat();
    after(.1, () {
      _wave = 0;
      _disc
        ..puff(70 * _k)
        ..hit(3.5, _ang.x);
      _bead.hit(4, _ang.x);
      wake();
    });
  }

  void _let(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    _grip.to = 0;
    if (_turns && _moved < .06 && e is PointerUpEvent) {
      d.onAsk?.call();
    } else {
      d.onEnd?.call(_v);
    }
    stir();
  }

  void _nudge(int by) {
    _set(d.next(by, _v));
    d.onEnd?.call(_v);
  }

  // ---------------------------------------------------------------- the picture

  /// Where the long strokes stand: at round numbers, seven of them at most.
  double get _round {
    final range = d.max - d.min;
    return const [.25, .5, 1.0, 2.0, 5.0, 10.0, 15.0, 20.0, 25.0, 50.0, 100.0].firstWhere((n) => range / n <= 6.5, orElse: () => range / 4);
  }

  void _paint(Canvas c, Size size) {
    final a = context.c, on = d.onChanged != null, look = on ? ink : SoapInk.off(a, role), k = size.width / 240, mid = size.center(Offset.zero), now = _part(_v), lit = on ? (a.dark ? role.main(a) : role.colors(a).line) : a.text3, n = (d.steps ?? 24) <= 40 ? d.steps ?? 24 : 24, round = _round;
    behind(c);
    final long = Path(), short = Path(), longOn = Path(), shortOn = Path();
    for (var i = 0; i <= n; i++) {
      final part = i / n, v = lerp(d.min, d.max, part), way = _low + part * _span, big = (v / round - (v / round).roundToDouble()).abs() < 1e-6, from = mid + polar(way, 106 * k), to = mid + polar(way, (big ? 116 : 111) * k);
      (part <= now + 1e-6 ? (big ? longOn : shortOn) : (big ? long : short))
        ..moveTo(from.dx, from.dy)
        ..lineTo(to.dx, to.dy);
    }
    final rim = Rect.fromCircle(center: mid, radius: 99.5 * k);
    c
      ..drawPath(short, pen(a.track, 1.5))
      ..drawPath(long, pen(a.track, 2.2))
      ..drawPath(shortOn, pen(lit, 1.8))
      ..drawPath(longOn, pen(lit, 2.8))
      ..drawArc(rim, _low, _span, false, pen(a.lineStrong, 1.2))
      ..drawArc(rim, _low, max(.001, _ang.x - _low), false, pen(lit, 2.4));
    if (d.usual case final u?) c.drawCircle(mid + polar(_low + _part(u) * _span, 99.5 * k), 3.4, flat(_part(u) <= now + 1e-6 ? lit : a.track));
    if (_disc.r < 1) _disc.put(mid, Size.square(80 * k));
    if (_disc.at != mid) _disc.put(mid);
    _bead.put(mid + polar(_ang.x, _disc.r + 3 * k), Size.square((13.5 + 1.8 * _grip.x) * k));
    Soap.paint(
      c,
      Foam([_disc, _bead], solid: .85, grain: 56 * k, center: mid, turn: -_turned, swirl: -_swirl.x, swirlReach: 62 * k, wave: _wave < 0 ? 0 : 1.1 * (1 - _wave / .62), waveAt: _wave < 0 ? 0 : (50 + 62 * out(_wave / .62)) * k),
      look, flow, moving: _pointer != null || _ang.v.abs() > .3 || _swirl.x.abs() > .6,
    );
    c.drawCircle(_bead.at, 3.2 * k, flat(on ? (a.dark ? a.text : role.colors(a).line) : a.text3));
    if (_ring) c.drawCircle(mid, 118.5 * k, pen(a.accent, 2.5));
  }

  @override
  Widget build(BuildContext context) {
    final on = d.onChanged != null, say = d.tell(_v), can = (up: on && (d.loop || _v < d.max), down: on && (d.loop || _v > d.min));
    return Semantics(
      container: true,
      slider: true,
      enabled: on,
      label: d.label,
      value: say,
      increasedValue: can.up ? d.tell(d.next(1, _v)) : null,
      decreasedValue: can.down ? d.tell(d.next(-1, _v)) : null,
      onIncrease: can.up ? () => _nudge(1) : null,
      onDecrease: can.down ? () => _nudge(-1) : null,
      onTap: on ? d.onAsk : null,
      excludeSemantics: true,
      child: FocusableActionDetector(
        enabled: on,
        mouseCursor: MouseCursor.defer,
        onShowFocusHighlight: (v) => setState(() => _ring = v),
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.arrowRight): _By(1),
          SingleActivator(LogicalKeyboardKey.arrowUp): _By(1),
          SingleActivator(LogicalKeyboardKey.arrowLeft): _By(-1),
          SingleActivator(LogicalKeyboardKey.arrowDown): _By(-1),
          SingleActivator(LogicalKeyboardKey.pageUp): _By(3),
          SingleActivator(LogicalKeyboardKey.pageDown): _By(-3),
          SingleActivator(LogicalKeyboardKey.home): _By(-9999),
          SingleActivator(LogicalKeyboardKey.end): _By(9999),
        },
        actions: {
          _By: CallbackAction<_By>(onInvoke: (i) {
            i.by.abs() < 999 ? _set(d.next(i.by, _v)) : _set(i.by < 0 ? d.min : d.max);
            d.onEnd?.call(_v);
            return null;
          }),
          if (d.onAsk != null) ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => d.onAsk!()),
        },
        child: LayoutBuilder(builder: (context, room) {
          final w = min(240.0, min(room.maxWidth, room.maxHeight));
          return SizedBox.square(
            dimension: w,
            child: _Disc(child: Listener(
              onPointerDown: on ? _down : null,
              onPointerMove: (e) => e.pointer == _pointer ? _point(e.localPosition) : null,
              onPointerUp: _let,
              onPointerCancel: _let,
              child: RawGestureDetector(
                // On the dial a finger turns it, whatever the page round it would like to do.
                gestures: {if (on) EagerGestureRecognizer: GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(EagerGestureRecognizer.new, (_) {})},
                child: MouseRegion(
                  cursor: on ? SystemMouseCursors.grab : MouseCursor.defer,
                  hitTestBehavior: HitTestBehavior.deferToChild,
                  child: filmed(_paint, child: Center(child: SizedBox(width: w * .46, height: w * .36, child: _words(context, say, on)))),
                ),
              ),
            )),
          );
        }),
      ),
    );
  }

  /// The number is large and what it counts stands under it, in whatever order the language says them.
  Widget _words(BuildContext context, String say, bool on) {
    final c = context.c, color = on ? c.text : c.text3, m = RegExp(r'\d+([.,:]\d+)?').firstMatch(say), rest = m == null ? '' : say.replaceRange(m.start, m.end, ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(m == null ? say : m[0]!, textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.25), style: (m == null ? T.titleL : T.display.copyWith(fontSize: 46, height: 1.05)).copyWith(color: color, fontFeatures: const [FontFeature.tabularFigures()])),
        if (rest.isNotEmpty) Text(rest, textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4), style: T.labelL.copyWith(color: color, fontWeight: FontWeight.w600)),
      ]),
    );
  }
}

/// Only the round part takes the finger. The corners of its square belong to the page.
class _Disc extends SingleChildRenderObjectWidget {
  const _Disc({required super.child});
  @override
  RenderObject createRenderObject(BuildContext context) => _RoundBox();
}

class _RoundBox extends RenderProxyBox {
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) => (position - size.center(Offset.zero)).distance <= size.shortestSide / 2 && super.hitTest(result, position: position);
}

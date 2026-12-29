import 'dart:math';

import 'package:flutter/services.dart';

import '../../data/lang.dart';
import '../kit.dart';

final mangaSlider = Control(
  Style.manga,
  'slider',
  skins: [Skin<AmountData>(MangaSlider.new)],
  film: Film(
    (toy) => AmountData(toy.value, min: 0, max: 1, onChanged: (v) => toy.value = v, label: t('motion.film.volume'), role: toy.role),
    start: (toy) => toy.value = .3,
    pose: (toy) => toy.value = .3,
    acts: drag(.1, .34, (.33, .5), (.86, .5)),
    shots: const [0, .2, .28, .36, .44, .52, .6, .75, 1, 1.4],
    size: const Size(300, 190),
    width: 230,
  ),
);

/// The knob runs after the finger and becomes a drop as it goes. A fast hand rolls up a bank of clouds behind it, and
/// where it lets go a crescent flies on. The value stands in a bubble while a hand is on it.
class MangaSlider extends StatefulWidget {
  const MangaSlider(this.data, {super.key});
  final AmountData data;
  @override
  State<MangaSlider> createState() => _MangaSliderState();
}

class _Nudge extends Intent {
  const _Nudge(this.by);
  final int by;
}

class _MangaSliderState extends State<MangaSlider> with FxControl {
  static const _r = 12.0, _edge = _r + 3;
  late final _at = Spring(widget.data.part, 420, 30);
  final _grip = Spring(0, 520, 17), _bubble = Spring(0, 460, 17);
  bool _hand = false, _live = false, _fly = false, _ring = false;
  double _peak = 0, _acc = 0, _shift = 0;
  int _shown = 0;

  AmountData get d => widget.data;
  @override
  FxRole get role => d.role;

  /// In a comic that is read from the right the whole slider is mirrored, but what it throws and says must not be.
  double get _way {
    final b = context.findRenderObject();
    return b is RenderBox && b.attached && b.getTransformTo(null).entry(0, 0) < 0 ? -1 : 1;
  }

  double _x(double part) => lerp(_edge, (box?.width ?? 0) - _edge, part);

  @override
  void didUpdateWidget(MangaSlider old) {
    super.didUpdateWidget(old);
    final to = d.part;
    if (to == _at.to) return;
    if (d.steps != null && _hand && d.steps! <= 60) Haptic.tick();
    _at.to = to;
    // What plays or is pushed on from elsewhere just moves on.
    if (!_live && (to - _at.x).abs() < .02) {
      _at.x = to;
    } else {
      wake();
    }
  }

  @override
  bool move(double dt) {
    final x = _at.step(dt), v = _at.v;
    _grip.step(dt);
    _bubble.step(dt);
    if (v.abs() > _peak.abs()) {
      _peak = v;
    } else {
      _peak *= pow(.96, dt * 60);
    }
    if (_live && v.abs() > .35 && lively) _storm(dt, x, v);
    if (_fly && (x - _at.to).abs() < .03) {
      _fly = false;
      _let();
    }
    if (_at.rests && !_hand && !_fly) _live = false;
    return !_at.rests || !_grip.rests || !_bubble.rests;
  }

  /// A bank of clouds behind the knob, with lines and chips, thicker the faster it goes.
  void _storm(double dt, double x, double v) {
    final way = _way, at = Offset(_x(x) * way, 24), dir = v.sign * way, big = min(1.0, v.abs() / 2.4);
    for (_acc += dt * v.abs() * 20 * (.5 + stage.strength.count / 2); _acc > 1; _acc--) {
      _back(at + Offset(-dir * rnd(12, 28), -rnd(2, 11) - big * 7), rnd(6.5, 9) + big * 9, Offset(-dir * rnd(26, 66), -rnd(14, 38) * (.5 + big)));
      front.lines(at + Offset(-dir * 16, rnd(-4, 11)), n: 1, dir: dir > 0 ? pi : 0, len: 46 + big * 54, spread: 2, life: .24);
      if (rnd(1) < .3) front.shards(at + Offset(-dir * 20, 5), n: 1, size: 3.4, speed: 120, dir: dir > 0 ? pi + .5 : -.5, arc: 1);
    }
  }

  // Clouds stay behind the track, so that the knob and its value are never lost in them.
  void _back(Offset at, double size, Offset v) => rear.puff(Offset(at.dx * _way, at.dy), n: 4, size: size, v: Offset(v.dx * _way, v.dy), life: rnd(.6, .95));

  void _let() {
    final way = _way, dir = (_peak == 0 ? 1.0 : _peak.sign) * way, at = Offset(_x(_at.to) * way, 24), fast = _peak.abs();
    if ((_at.to >= 1 || _at.to <= 0) && fast > .2 && lively) {
      Haptic.beat();
      front.shards(at, n: 5, size: 4.4, dir: dir > 0 ? pi : 0, arc: 2);
    }
    _peak = 0;
    if (fast <= 1.3 || !lively) return;
    final big = .72 + .28 * span(fast, 1.3, 4);
    Haptic.beat();
    front.sized(big)
      ..slash(at + Offset(dir * 32, 0), len: 140, ang: dir > 0 ? 0 : pi, thick: 12, life: .46, color: colors.shade, flip: rnd(1) < .7 ? 1 : -1)
      ..shards(at + Offset(dir * 10, 0), n: 4, size: 4.2, dir: dir > 0 ? 0 : pi, arc: 2.4)
      ..ticks(at + Offset(dir * 46, -26), dir: dir > 0 ? -.6 : -2.5, r: 4, len: 11);
    rear.sized(big).burst(Offset(at.dx + dir * 4, at.dy).scale(way, 1), r: 38, spikes: 12, life: .32);
    after(.5, () {
      if (_hand) return;
      _back(at + Offset(-dir * 56, -20), 10, const Offset(0, -10));
      _back(at + Offset(-dir * 24, -14), 6, const Offset(0, -8));
    });
  }

  void _hold(bool on) {
    _hand = on;
    _grip.to = on ? 1 : 0;
    _shown++;
    if (on) {
      if (!_live) strike();
      _live = true;
      _bubble.to = 1;
    }
    wake();
  }

  /// The value may be read for a moment after the hand has gone.
  void _loose() {
    _hold(false);
    final now = _shown;
    if (!lively) {
      _bubble.to = 0;
      wake();
      return;
    }
    after(.55, () {
      if (now != _shown) return;
      _bubble.to = 0;
      wake();
    });
  }

  void _set(double dx) {
    final w = context.size!.width, v = d.at((dx - _edge) / (w - _edge * 2));
    if (v != d.value) d.onChanged!(v);
    _last = v;
  }

  double _last = 0;

  void _tap(TapUpDetails e) {
    _live = true;
    _set(e.localPosition.dx);
    d.onEnd?.call(_last);
    Haptic.tick();
    _fly = true;
    _loose();
  }

  void _nudge(int by) {
    if (d.onChanged == null) return;
    d.nudge(by);
    _live = true;
    _bubble.to = lively ? 1 : 0;
    _loose();
  }

  void _paint(Canvas c, Size size) {
    behind(c);
    final a = context.c, p = colors, on = d.onChanged != null, ink = on ? mangaInk(a, p) : a.track, mid = size.height / 2, x = _x(_at.x), v = _at.v;
    final bar = RRect.fromLTRBR(4, mid - 6, size.width - 4, mid + 6, const Radius.circular(6));
    c
      ..drawRRect(bar, flat(a.dark ? a.surface3 : a.surface))
      ..save()
      ..clipRRect(bar)
      ..drawRect(Rect.fromLTRB(0, 0, x, size.height), flat(on ? role.main(a) : a.track))
      ..restore()
      ..drawRRect(bar, pen(ink, 2));
    // At rest a ball; the faster, the longer and sharper its tail, and the thinner it is.
    final run = min(1.5, v.abs() * .36), r = _r * (1 + .14 * _grip.x) / pow(1 + run, .3), dir = v < 0 ? -1.0 : 1.0, head = x + dir * (_r - r) * .5, tip = head - dir * r * (1 + run * 1.75), side = lerp(.56, .3, min(1, run * 1.4));
    final knob = Path()
      ..moveTo(head, mid - r)
      ..arcToPoint(Offset(head, mid + r), radius: Radius.circular(r), clockwise: dir > 0)
      ..cubicTo(lerp(head, tip, .56), mid + r, tip, mid + r * side, tip, mid)
      ..cubicTo(tip, mid - r * side, lerp(head, tip, .56), mid - r, head, mid - r)
      ..close();
    if (_ring) c.drawPath(knob, pen(role.main(a), 11));
    cel(c, knob, on ? p : FxColors(a.surface3, a.surface3, a.surface3, a.track, a.track, a.track, a.track, a.track), lw: 1.1, light: Offset(-dir * _way * r * .16 - r * .1, -r * .3), line: on ? p.ink : a.track);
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
        shortcuts: const {SingleActivator(LogicalKeyboardKey.arrowRight): _Nudge(1), SingleActivator(LogicalKeyboardKey.arrowLeft): _Nudge(-1)},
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
                  _let();
                }
              : null,
          child: ExcludeSemantics(
            child: SizedBox(
              height: 48,
              width: double.infinity,
              child: Stack(clipBehavior: Clip.none, children: [
                Positioned.fill(child: CustomPaint(painter: FxPainter((c, size) => _paint(c, size), frame))),
                Positioned.fill(child: Flow(clipBehavior: Clip.none, delegate: _Float(this), children: [_say(context)])),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _say(BuildContext context) => CustomPaint(
        painter: _Balloon(this, context.c, colors),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(9, 3, 9, 4),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 28),
            child: Text(d.tell(d.value), maxLines: 1, textAlign: TextAlign.center, style: T.labelL.copyWith(color: mangaInk(context.c, colors), fontWeight: FontWeight.w700, fontFeatures: const [FontFeature.tabularFigures()])),
          ),
        ),
      );
}

/// Carries the value over the knob, leaning with the speed, and keeps it on the screen.
class _Float extends FlowDelegate {
  _Float(this.s) : super(repaint: s.frame);
  final _MangaSliderState s;
  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints box) => const BoxConstraints();

  @override
  void paintChildren(FlowPaintingContext c) {
    final by = max(0.0, s._bubble.x), size = c.getChildSize(0)!, way = s._way, wide = stage.size.width, half = size.width / 2;
    if (by < .02) return;
    final x = lerp(_MangaSliderState._edge, c.size.width - _MangaSliderState._edge, s._at.x), mid = (s.spot?.dx ?? 0) + x * way;
    s._shift = wide < size.width + 12 ? 0 : mid.clamp(half + 6, wide - half - 6) - mid;
    c.paintChild(0, transform: Matrix4.translationValues(x + s._shift * way, 8, 0)
      ..rotateZ((-s._at.v * .087).clamp(-.25, .25))
      ..scaleByDouble(by * way, by, 1, 1)
      ..translateByDouble(-half, -size.height - 7, 0, 1));
  }

  @override
  bool shouldRepaint(_Float old) => old.s != s;
}

/// The box of the value and its tail, in one line of ink. The tail keeps pointing at the knob when the box is pushed in
/// from the edge of the screen.
class _Balloon extends CustomPainter {
  _Balloon(this.s, this.a, this.p) : super(repaint: s.frame);
  final _MangaSliderState s;
  final A4Colors a;
  final FxColors p;

  @override
  void paint(Canvas c, Size size) {
    final x = (size.width / 2 - s._shift).clamp(12.0, size.width - 12), h = size.height;
    final path = Path.combine(PathOperation.union, Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(8))), poly([Offset(x - 5.5, h - 1), Offset(x, h + 7), Offset(x + 5.5, h - 1)]));
    c
      ..drawPath(path, flat(a.dark ? a.surface3 : a.surface))
      ..drawPath(path, pen(mangaInk(a, p), 2));
  }

  @override
  bool shouldRepaint(_Balloon old) => old.a != a || old.p != p;
}

import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

import '../../data/lang.dart';
import '../kit.dart';

final mangaDial = Control(
  Style.manga,
  'dial',
  words: ['byun', 'buon', 'dododo'],
  skins: [Skin<AmountData>(MangaDial.new)],
  film: Film(
    (toy) => AmountData(.5 + toy.value * 2.5, min: .5, max: 3, steps: 50, usual: 1, label: t('motion.film.speed'), say: (v) => '${v.toStringAsFixed((v * 10 - (v * 10).round()).abs() < .01 ? 1 : 2)}x', onChanged: (v) => toy.value = (v - .5) / 2.5, role: toy.role),
    start: (toy) => toy.value = .2,
    acts: [...tap(.05, x: .62, y: .141, hold: .07), ...tap(.85, x: .806, y: .296, hold: .07), ...drag(1.6, .22, (.806, .296), (.811, .758))],
    shots: const [0, .08, .12, .2, .9, .96, 1.05, 1.3, 1.76, 1.82, 1.9, 2.02, 2.2, 3.6],
    size: const Size(400, 400),
    width: 210,
  ),
);

const _low = -124.0, _high = 124.0, _c = Offset(88, 88), _r = 74.0;
double _rad(double degrees) => (degrees - 90) * pi / 180;
Offset _out(double degrees, double r) => polar(_rad(degrees), r);

/// The gauge of an engine. The needle whips after the finger with a fan of its last drawings behind it; the nearer it
/// comes to the end, the harder it shakes, the more flies off the rim, and the end itself is an explosion. When the hand
/// is off for a second it stands still.
class MangaDial extends StatefulWidget {
  const MangaDial(this.data, {super.key});
  final AmountData data;
  @override
  State<MangaDial> createState() => _MangaDialState();
}

class _MangaDialState extends State<MangaDial> with FxControl {
  final _squash = Spring(1, 520, 14), _pop = Spring(1, 360, 13);
  late final _ang = Spring(_angle(widget.data.part), 260, 14);
  late double _trail = _ang.x, _v = widget.data.value;
  double _t = 0, _pulse = 0, _burst = 0, _cool = 0, _live = 0, _last = 0;
  int? _pointer;

  /// How far each number has stepped aside for the needle, in degrees.
  late var _aside = _steps();
  List<Spring> _steps() => [for (final (at, _) in _figures(d)) Spring(dodge(at, _angle(d.part)), 420, 26)];
  bool _ring = false;

  AmountData get d => widget.data;
  @override
  FxRole get role => d.role;
  static double _angle(double part) => _low + part * (_high - _low);
  double _part(double v) => d.max == d.min ? 0 : clamp01((v - d.min) / (d.max - d.min));

  /// How much larger it is than the original, which was 176 wide.
  double get _k => (box?.width ?? 176) / 176;
  Offset get _mid => _c * _k;
  double get _heat => clamp01((_part(_v) - .375) / .625);

  @override
  void didUpdateWidget(MangaDial old) {
    super.didUpdateWidget(old);
    if (d.min != old.data.min || d.max != old.data.max || d.steps != old.data.steps) _aside = _steps();
    if ((d.value - _v).abs() < 1e-9 && d.min == old.data.min && d.max == old.data.max) return;
    _v = d.value;
    _ang.to = _angle(d.part);
    wake();
  }

  @override
  bool move(double dt) {
    _t += dt;
    _cool = max(0, _cool - dt);
    _burst = max(0, _burst - dt * 2.4);
    _live = _pointer != null ? 1.1 : max(0, _live - dt);
    for (final s in [_ang, _squash, _pop]) {
      s.step(dt);
    }
    for (final (i, (at, _)) in _figures(d).indexed) {
      _aside[i]
        ..to = dodge(at, _ang.to)
        ..step(dt);
    }
    if (!lively) {
      _trail = _ang.x;
      _live = _burst = 0;
      return false;
    }
    _trail += (_ang.x - _trail) * min(1, dt * 11);
    if ((_ang.x - _trail).abs() < .05) _trail = _ang.x;
    if (_live > .2 && _heat >= .16) {
      _pulse += dt * stage.strength.count;
      if (_pulse >= (_heat >= .96 ? .13 : .42 - _heat * .28)) {
        _pulse = 0;
        _spark();
      }
    }
    return _live > 0 || _burst > 0 || _trail != _ang.x || ![_ang, _squash, _pop].every((s) => s.rests) || _aside.any((s) => !s.rests);
  }

  // ---------------------------------------------------------------- the hand

  void _point(Offset at, {bool first = false}) {
    final way = at - _mid;
    if (way.distance < 16) return;
    var deg = way.direction * 180 / pi + 90;
    if (deg > 180) deg -= 360;
    var part = clamp01((deg - _low) / (_high - _low));
    // Through the gap at the bottom the needle would jump from one end to the other.
    final was = _part(_v);
    if (!first && (part - was).abs() > .5) part = was > .5 ? 1 : 0;
    _set(d.at(part), scrub: !first);
  }

  void _set(double v, {bool scrub = false}) {
    if ((v - _v).abs() < 1e-9) return;
    final was = _part(_v), usual = d.usual, crossed = usual != null && (v - usual) * (_v - usual) <= 0;
    _v = v;
    d.onChanged!(v);
    if (!mounted) return;
    final now = _part(v), far = (now - was).abs() * (_high - _low);
    _ang.to = _angle(now);
    crossed ? Haptic.beat() : Haptic.tick();
    _live = 1.1;
    wake();
    if (!lively) return;
    if (!scrub && far > 40) _ang.v += (now - was).sign * far * 5;
    if (now >= .975 && (was < .975 || !scrub)) {
      if (_cool <= 0) _explode();
    } else if (now >= .7 && now < .975 && (was < .7 || (!scrub && far > 48))) {
      _turbo();
    } else if (!scrub && far > 48) {
      _whip(now > was);
    } else if (now > was && now >= .5) {
      final a = _angle(now), at = _mid + _out(a, 76 * _k);
      if (_t - _last < .06) return;
      _last = _t;
      front.ticks(at, dir: _rad(a), r: 4, len: 15 + now * 12, fan: .7, life: .2);
      if (now > .8) front.animeBolt(at, at + _out(a, 46), width: 10, hot: true, life: .18);
    }
  }

  // ---------------------------------------------------------------- what flies off it

  void _whip(bool up) {
    if (strike('whip') == 0) return;
    final way = up ? 1.0 : -1.0, a = _ang.to;
    front
      ..ticks(_mid + _out(a, 78 * _k), dir: _rad(a), n: 3, r: 4, len: 16, fan: .5, life: .3)
      ..puff(_mid + _out(a - way * 26, 84 * _k), size: 6, n: 3, v: _out(a - way * 60, 34), life: .4)
      ..sfx('byun', _mid + Offset(way * 26, -_r * _k - 36), or: _mid + Offset(way * 30, _r * _k * 1.1), size: 108, rot: -.08, life: .46);
  }

  void _turbo() {
    if (strike('turbo') == 0) return;
    _squash.x = .9;
    final k = _k, a = _ang.to, tip = _mid + _out(a, 78 * k);
    shout(_mid);
    front
      ..animeBolt(tip, tip + _out(a - 10, 86), width: 15, hot: true, life: .3)
      ..animeBolt(_mid + _out(a - 24, 80 * k), _mid + _out(a - 30, 80 * k + 58), width: 11, life: .27)
      ..animeBolt(_mid + _out(a + 20, 80 * k), _mid + _out(a + 26, 80 * k + 50), width: 11, hot: true, life: .25)
      ..lines(tip, n: 6, dir: _rad(a), len: 44, spread: 34, life: .28)
      ..puff(_mid + Offset(-72 * k, 30 * k), size: 8, n: 3, v: const Offset(-34, -18), life: .4)
      ..sfx('buon', _mid + Offset(-26, -_r * k - 26), or: _mid + Offset(-20, _r * k * .95), size: 122, rot: -.1, life: .5);
  }

  void _explode() {
    if (strike('end') == 0) return;
    Haptic.beat();
    final k = _k, c = _mid;
    _squash.x = .74;
    _pop.x = 1.2;
    _burst = 1;
    _cool = .45;
    shout(c);
    rear.inkBurst(c + const Offset(0, 6), r: 132 * k, spikes: 17, life: .5, twice: true);
    front
      ..dialBackfire(c + Offset(0, 8 * k), rx: _r * k, life: .56)
      ..yutaponCubes(c - Offset(0, 40 * k), n: 9, speed: 260, size: 13.5, life: .7, grav: 300, spread: 58, dir: -pi / 2, arc: 2.1, focal: 175)
      ..ticks(c + const Offset(0, 6), n: 10, r: 78 * k, len: 26, fan: pi * 1.4 / 9, dir: -pi / 2, life: .34)
      ..sfx('dododo', c + Offset(2, -_r * k - 30), or: c + Offset(2, _r * k), size: 164, rot: -.05, life: .72);
    after(.5, () {
      front.kira(c + Offset(76 * k, -52 * k), r: 17, life: .85);
      after(.055, () => front.kira(c + Offset(94 * k, -30 * k), r: 9.5, life: .72));
    });
  }

  /// Sparks and steam while a hand is on it, more of them the hotter it runs.
  void _spark() {
    final k = _k, a = _ang.x, h = _heat, tip = _mid + _out(a, 76 * k), side = stage.random.nextBool() ? 1.0 : -1.0;
    void bolt(double at, double long, double w) => front.animeBolt(_mid + _out(at, 78 * k), _mid + _out(at, 78 * k + long), width: w, hot: rnd(1) < .7, life: .18);
    void steam(double size) => rear.puff(_mid + Offset(side * 70 * k, 24 * k), size: size, n: 3, v: Offset(side * 46, -22), life: .34);
    if (h >= .96) {
      bolt(side * rnd(26, 80), 46, 11);
      front.ticks(tip, dir: _rad(a) + rnd(-.3, .3), r: 5, len: 18, fan: .7, life: .2);
      steam(9);
      if (rnd(1) < .35) front.kira(_mid + Offset(side * rnd(66, 92), -rnd(36, 64)) * k, r: rnd(10, 15), life: .34);
    } else if (h >= .52) {
      front.ticks(tip, dir: _rad(a), n: h > .75 ? 3 : 2, r: 4, len: 14 + h * 8, fan: .7, life: .2);
      if (h > .68 || rnd(1) < .55) bolt(a + rnd(-16, 16), 28 + h * 20, 8.5 + h * 2.5);
      if (rnd(1) < .55) steam(7.5);
    } else {
      front.ticks(tip, dir: _rad(a), n: 2, r: 4, len: 11, fan: .6, life: .18);
    }
  }

  void _nudge(int by) {
    _set(d.next(by, _v));
    d.onEnd?.call(_v);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, on = d.onChanged != null, say = d.tell(_v), can = (up: on && _v < d.max, down: on && _v > d.min);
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
          SingleActivator(LogicalKeyboardKey.pageUp): _By(5),
          SingleActivator(LogicalKeyboardKey.pageDown): _By(-5),
        },
        actions: {_By: CallbackAction<_By>(onInvoke: (i) => _nudge(i.by))},
        child: LayoutBuilder(builder: (context, room) {
          final w = min(210.0, min(room.maxWidth, room.maxHeight / 168 * 176)), k = w / 176;
          return SizedBox(
            width: w,
            height: w / 176 * 168,
            child: Listener(
              onPointerDown: !on
                  ? null
                  : (e) {
                      if (_pointer != null || e.buttons > 1) return;
                      _pointer = e.pointer;
                      _point(e.localPosition, first: true);
                      wake();
                    },
              onPointerMove: (e) => e.pointer == _pointer ? _point(e.localPosition) : null,
              onPointerUp: _let,
              onPointerCancel: _let,
              child: RawGestureDetector(
                // On the gauge a finger turns it, whatever the page round it would like to do.
                gestures: {if (on) EagerGestureRecognizer: GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(EagerGestureRecognizer.new, (_) {})},
                child: MouseRegion(
                  cursor: on ? SystemMouseCursors.grab : MouseCursor.defer,
                  hitTestBehavior: HitTestBehavior.deferToChild,
                  child: staged(ListenableBuilder(
                    listenable: frame,
                    builder: (context, child) {
                      final shake = (_heat > .48 ? (_heat - .48) * 3.1 * clamp01(_live) : 0) + _burst * 7;
                      return Transform(
                        transform: Matrix4.translationValues(sin(_t * 62) * shake, cos(_t * 79 + .7) * shake * .85, 0)..scaleByDouble((1 + (1 - _squash.x) * .22) * _pop.x, _squash.x * _pop.x, 1, 1),
                        alignment: const Alignment(0, .048),
                        child: child,
                      );
                    },
                    child: CustomPaint(
                      painter: _Gauge(this, c, colors, role, on: on, ring: _ring, marks: _marks(d)),
                      child: Align(
                        alignment: const Alignment(0, .59),
                        child: SizedBox(
                          width: 84 * k,
                          height: 30 * k,
                          child: FittedBox(
                            child: Text(say, maxLines: 1, textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.35), style: T.titleL.copyWith(color: !on ? c.text3 : (_part(_v) >= .975 ? _hot(c) : mangaInk(c, colors)), fontWeight: FontWeight.w700, fontFeatures: const [FontFeature.tabularFigures()])),
                          ),
                        ),
                      ),
                    ),
                  )),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Color _hot(A4Colors c) => c.dark ? role.main(c) : colors.accent;

  void _let(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    d.onEnd?.call(_v);
    wake();
  }
}

/// The whole numbers and where they stand, as long as there are few.
List<(double angle, int number)> _figures(AmountData d) {
  if (d.max - d.min > 12) return const [];
  final long = _marks(d).long;
  return [
    for (var i = 0; i <= long; i++)
      if (d.min + (d.max - d.min) * i / long case final v when (v - v.roundToDouble()).abs() < 1e-6) (_MangaDialState._angle(i / long), v.round()),
  ];
}

/// The needle must not lie across a number: it goes to the side it is on already, and at the ends to where there is room.
double dodge(double at, double needle) {
  const room = 17.0;
  final by = needle - at;
  if (by.abs() >= room) return 0;
  return by > 0 && at > _low + 1 || at > _high - 1 ? by - room : by + room;
}

/// How many long strokes there are, so that they stand at round numbers where that is possible, and how many short ones
/// lie between two of them.
({int long, int short}) _marks(AmountData d) {
  final range = d.max - d.min;
  bool round(double v) => (v * 2 - (v * 2).roundToDouble()).abs() < 1e-6;
  final long = const [5, 4, 6, 8, 3, 10].where((n) => round(range / n) && round(d.min)).firstOrNull ?? 6;
  final each = (d.steps ?? long * 4) / long;
  return (long: long, short: each % 1 != 0 || each < 2 ? 4 : (each > 6 ? (each % 5 == 0 ? 5 : 4) : each.round()));
}

class _By extends Intent {
  const _By(this.by);
  final int by;
}

class _Gauge extends CustomPainter {
  _Gauge(this.s, this.a, this.p, this.role, {required this.on, required this.ring, required this.marks}) : super(repaint: s.frame);
  final _MangaDialState s;
  final A4Colors a;
  final FxColors p;
  final FxRole role;
  final bool on, ring;
  final ({int long, int short}) marks;
  late final _ink = on ? mangaInk(a, p) : a.text3;
  late final _strokes = _ticks();

  static Path _arc(double r, double from, double to) => Path()..addArc(Rect.fromCircle(center: _c, radius: r), _rad(from), (to - from) * pi / 180);
  static Path _wedge(double r, double from, double to) => Path()
    ..moveTo(_c.dx, _c.dy)
    ..arcTo(Rect.fromCircle(center: _c, radius: r), _rad(from), (to - from) * pi / 180, false)
    ..close();

  (Path, Path) _ticks() {
    final long = Path(), short = Path(), n = marks.long * marks.short;
    for (var i = 0; i <= n; i++) {
      final big = i % marks.short == 0, way = _out(_MangaDialState._angle(i / n), 1), from = _c + way * (big ? _r - 14 : _r - 8), to = _c + way * (_r - 2);
      (big ? long : short)
        ..moveTo(from.dx, from.dy)
        ..lineTo(to.dx, to.dy);
    }
    return (long, short);
  }

  late final _numbers = [
    for (final (at, n) in _figures(s.d))
      (at, TextPainter(textDirection: TextDirection.ltr, text: TextSpan(text: '$n', style: T.labelM.copyWith(fontSize: 12, height: 1, letterSpacing: 0, color: a.text2, fontWeight: FontWeight.w700)))..layout()),
  ];

  @override
  void paint(Canvas c, Size size) {
    FxPainter.cost.start();
    c
      ..save()
      ..scale(size.width / 176);
    final part = s._part(s._v), at = s._ang.x, heat = on ? s._heat : 0.0, live = clamp01(s._live), hot = role.main(a), usual = s.d.usual, still = !s.lively;
    c
      ..drawPath(_arc(_r + 2, _low, -50).shift(const Offset(-2.5, 3)), pen(a.dark ? p.deep : p.shade, 11))
      ..drawCircle(_c, _r, flat(a.dark ? a.surface3 : a.surface));
    // From where most people leave it to where it stands now: how much faster that is, or slower.
    if (on) {
      final shown = at.clamp(_low, _high), from = part >= .975 ? _low : (usual == null ? 0.0 : _MangaDialState._angle(s._part(usual)));
      if (usual != null ? (shown - from).abs() > 1 : shown > 1) {
        final faster = shown > from;
        c.drawPath(_arc(67, faster ? from : shown, faster ? shown : from), pen(faster ? hot : role.box(a), 14, round: false));
      }
    }
    final sweep = at - s._trail;
    if (!still && sweep.abs() > 6) {
      final a0 = s._trail;
      for (final (i, part) in const [0.0, .35, .68].indexed) {
        c.drawPath(_wedge(66, a0 + sweep * part, at), flat([Color.lerp(p.fill, p.shade, a.dark ? .25 : .45)!, Color.lerp(p.fill, p.shade, a.dark ? .6 : .8)!, a.dark ? p.shade : Color.lerp(p.shade, p.deep, .5)!][i]));
      }
      final way = sweep.sign, line = pen(p.bare, 2.2);
      c
        ..drawPath(_arc(84, a0 - way * 12, at + way * 8), line)
        ..drawPath(_arc(92, a0 + way * 18, at + way * 16), line);
    }
    for (final (i, (at, t)) in _numbers.indexed) {
      t.paint(c, _c + _out(at + s._aside[i].x, 50) - Offset(t.width / 2, t.height / 2));
    }
    c
      ..drawPath(_strokes.$2, pen(_ink, 1.7))
      ..drawPath(_strokes.$1, pen(_ink, 2.8))
      ..drawPath(_arc(_r, _low, _high), pen(_ink, 3.4));
    if (usual != null) {
      final u = _MangaDialState._angle(s._part(usual)), tip = _c + _out(u, _r + 3.5), foot = _c + _out(u, _r + 12), side = _out(u + 90, 5);
      final mark = poly([tip, foot + side, foot - side]);
      c
        ..drawPath(mark, pen(_ink, 2.6))
        ..drawPath(mark, flat(on ? hot : a.surface3));
    }
    var jit = 0.0;
    if (!still && (heat > .02 || s._burst > .01)) {
      final f = 34 + heat * 36, t = s._t;
      jit = (sin(t * f) * .55 + sin(t * f * 1.73 + 1.1) * .3 + cos(t * f * 2.41 + 2.3) * .15) * (heat * heat * 6.8 * live + s._burst * 5.2);
    }
    final needle = at + jit;
    if (!still && ((heat >= .36 && live > .05) || s._burst > .08)) {
      final span = 4.5 + heat * 8.5 + s._burst * 5, line = pen(p.bare, 2 * max(live, s._burst));
      _needle(c, at - jit * 1.15, p.accent, null, 4);
      c
        ..drawPath(_arc(84, needle - span * 1.15, needle + span * 1.15), line)
        ..drawPath(_arc(90, needle - span * .6, needle + span * .6), line);
    }
    _needle(c, needle, _ink, a.dark ? a.surface3 : a.surface, 5);
    c
      ..drawCircle(_c, 9.5, flat(_ink))
      ..drawCircle(_c, 3.4, flat(on ? hot : a.surface3));
    if (ring) c.drawPath(_arc(_r + 9, -138, 138), pen(a.accent, 3));
    c.restore();
    FxPainter.cost.stop();
  }

  void _needle(Canvas c, double angle, Color fill, Color? edge, double w) {
    c
      ..save()
      ..translate(_c.dx, _c.dy)
      ..rotate(angle * pi / 180);
    final path = poly([Offset(-w, 11), const Offset(0, -61), Offset(w, 11)]);
    if (edge != null) c.drawPath(path, pen(edge, 3));
    c
      ..drawPath(path, flat(fill))
      ..restore();
  }

  @override
  bool? hitTest(Offset at) => (at / s._k - _c).distance < _r + 10;

  @override
  bool shouldRepaint(_Gauge old) => old.a != a || old.role != role || old.on != on || old.ring != ring || old.marks != marks || old.s.d.usual != s.d.usual;
}

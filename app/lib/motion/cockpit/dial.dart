import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

import '../kit.dart';
import 'paint.dart';

final cockpitDial = Control(
  Style.cockpit,
  'dial',
  words: ['kachi', 'gogo', 'don'],
  skins: [Skin<AmountData>(CockpitDial.new)],
  film: Film(
    (toy) => AmountData(.5 + toy.value * 2.5, min: .5, max: 3, steps: 50, usual: 1, label: 'Speed', say: (v) => '${v.toStringAsFixed((v * 10 - (v * 10).round()).abs() < .01 ? 1 : 2)}x', onChanged: (v) => toy.value = (v - .5) / 2.5, role: toy.role),
    start: (toy) => toy.value = .2,
    pose: (toy) => toy.value = .4,
    acts: [..._turn(.1, 1.1, -160, -30), ..._turn(1.6, .9, -30, 24), ..._turn(4.6, .5, 24, -120)],
    shots: const [0, .6, .85, 1.1, 1.7, 2, 2.2, 2.32, 2.41, 2.5, 2.62, 2.9, 3.4, 4.2, 4.8, 5.1, 6.6],
    size: const Size(364, 260),
    width: 340,
  ),
);

/// A finger that goes round the knob.
List<Act> _turn(double at, double seconds, double from, double to) {
  (double, double) on(double deg) => (.236 + .062 * cos(deg * pi / 180), .432 + .062 * 1.643 * sin(deg * pi / 180));
  final n = (seconds * 60).round();
  return [
    (at, (f) => f.down(on(from).$1, on(from).$2)),
    for (var i = 1; i <= n; i++) (at + i / 60, (f) => f.move(on(from + (to - from) * i / n).$1, on(from + (to - from) * i / n).$2)),
    (at + (n + 1) / 60, (f) => f.up()),
  ];
}

/// The knob of an engine beside its screen. It clicks from level to level, lamps climb round it and the wave on the glass
/// gets wilder; in the last quarter everything trembles, and at the end the panel is struck. The number stays readable
/// through all of it. When the hand is off, it calms down and stands still.
class CockpitDial extends StatefulWidget {
  const CockpitDial(this.data, {super.key});
  final AmountData data;
  @override
  State<CockpitDial> createState() => _CockpitDialState();
}

class _CockpitDialState extends State<CockpitDial> with FxControl, Painted {
  static const _aspect = 1500 / 913, _sweep = 220.0, _finish = 1.95;
  static const _levels = [.0, .25, .5, .75, .9, 1.0];
  late final _ang = Spring(widget.data.part, 900, 34);
  final _grip = Spring(0, 700, 22);
  late double _v = widget.data.value, _raw = widget.data.part, _shown = _raw;
  double _t = 0, _live = 0, _since = -1, _was = 0, _far = 0;
  int? _pointer;
  bool _ring = false;

  AmountData get d => widget.data;
  double _part(double v) => d.max == d.min ? 0 : clamp01((v - d.min) / (d.max - d.min));
  double get _k => _part(_v);
  static int _level(double k) => _levels.lastIndexWhere((l) => k >= l - 1e-9);
  @override
  FxRole get role => d.role;
  @override
  ArtBook get book => ArtBook.cockpit;
  @override
  List<String> get pictures => const ['dial-sheet', 'crt', 'tag', 'tri', 'caution', 'dial-pod', 'dial-cap', 'dial-cutin'];

  @override
  void didUpdateWidget(CockpitDial old) {
    super.didUpdateWidget(old);
    if ((d.value - _v).abs() < 1e-9 && d.min == old.data.min && d.max == old.data.max) return;
    _v = d.value;
    _raw = _ang.to = _k;
    if (_k < 1) _since = -1;
    _live = max(_live, .4);
    wake();
  }

  @override
  bool move(double dt) {
    _t += dt;
    _ang.step(dt);
    _grip
      ..to = _pointer != null ? 1 : 0
      ..step(dt);
    if (!lively) {
      _shown = _k;
      _live = 0;
      _since = -1;
      return false;
    }
    _live = _pointer != null ? 1.6 : max(0, _live - dt);
    _shown += (_k - _shown) * (1 - exp(-dt * 11));
    if ((_k - _shown).abs() < .004) _shown = _k;
    if (_since >= 0) _since += dt;
    if (_since >= _finish) _since = -1;
    return _live > 0 || _since >= 0 || _shown != _k || !_ang.rests || !_grip.rests;
  }

  // ---------------------------------------------------------------- the hand

  /// The middle of the knob, and how far its rim is from it, in points.
  (Offset, double) get _knob {
    final w = box!.width, u = w / 970;
    return (Offset((90 + 310 * .5025 - 15) * u, (141.9 + 310 / 631 * 610 * .4965 - 35) * u), 72 * u);
  }

  void _grab(PointerDownEvent e, Offset at) {
    if (_pointer != null || e.buttons > 1) return;
    _pointer = e.pointer;
    final (mid, r) = _knob;
    final way = at - mid;
    _was = way.direction;
    _raw = _k;
    wake();
    // On the lamps it goes to where the finger is, on the knob it is taken along.
    if (way.distance < r * 1.12) return;
    var deg = way.direction * 180 / pi + 200;
    if (deg >= 360) deg -= 360;
    if (deg > _sweep + 40) return;
    _raw = clamp01(deg / _sweep);
    _set(d.at(_raw));
  }

  void _drag(PointerMoveEvent e, Offset at) {
    if (e.pointer != _pointer) return;
    final way = at - _knob.$1;
    if (way.distance < 4) return;
    var by = way.direction - _was;
    if (by > pi) by -= tau;
    if (by < -pi) by += tau;
    _was = way.direction;
    _raw = clamp01(_raw + by * 180 / pi / _sweep);
    _set(d.at(_raw), drag: true);
  }

  void _let(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    d.onEnd?.call(_v);
    wake();
  }

  void _nudge(int by) {
    _set(d.next(by, _v));
    _raw = _k;
    d.onEnd?.call(_v);
  }

  void _set(double v, {bool drag = false}) {
    if ((v - _v).abs() < 1e-9) return;
    final was = _k, usual = d.usual, crossed = usual != null && (v - usual) * (_v - usual) <= 0;
    _v = v;
    d.onChanged!(v);
    if (!mounted) return;
    _ang.to = drag ? _raw : _k;
    if (drag) _ang.x = _raw;
    crossed ? Haptic.beat() : Haptic.tick();
    _live = 1.6;
    if (_k < 1) _since = -1;
    wake();
    if (!lively) return;
    final now = _level(_k), before = _level(was), w = box!.width;
    if (_k >= 1) {
      _strike();
    } else if (now > before && strike() > 0) {
      front.sfx('kachi', Offset(w * .4, w * .035), or: Offset(w * .4, w * .56), size: w * .23, rot: -.12, life: .5);
    } else if (now < before && strike() > 0) {
      front.ticks(Offset(w * .235, w * .1), n: 3, r: 5, len: 11, life: .28);
    }
    // Each step that the lamps climb throws a spark off the last one.
    _far += (_k - was).abs() * 10;
    if (_far >= 1 && _k > .5 && _k < 1) {
      _far = 0;
      final (mid, r) = _knob;
      final a = (_k * _sweep - 200) * pi / 180;
      front.ticks(mid + polar(a, r * 1.85), dir: a, n: _k > .75 ? 3 : 2, r: 4, len: 10 + _k * 8, fan: .6, life: .22);
    }
  }

  void _strike() {
    if (strike() == 0) return;
    Haptic.beat();
    final w = box!.width;
    _since = 0;
    shout(Offset(w * .5, w * .3), true);
    after(.168, () {
      if (_since < 0) return;
      slam(front, 'don', Offset(w * .47, w * .52), or: Offset(w * .47, -w * .02), size: w * .4);
    });
  }

  // ---------------------------------------------------------------- the panel

  /// It glows whiter, the more it is asked for.
  Color get _light => Color.lerp(role.light, const Color(0xFFFFFFFF), _k >= .75 ? .62 : (_k >= .5 ? .3 : 0))!;

  void _paint(Canvas c, Size size, FxColors p) {
    final art = this.art;
    if (art == null) return;
    final live = lively && _live > 0, f = twelfth(_t), hot = _k >= .75, full = _k >= 1, on = d.onChanged != null;
    onPanel(c, art, 'dial', size, (deck) {
      final u = deck.u;
      if (hot && live) {
        final off = shake(_t, size.width * (full ? .009 : .005) * clamp01(_live));
        c.translate(off.dx, off.dy);
      }
      impactFrames(c, Rect.fromLTWH(0, 0, 1000 * u, 700 * u), _since, p, () {
        deck
          ..mount('dial-sheet')
          ..signs('dial-sheet')
          ..mount('crt')
          ..mount('tag')
          ..write('tag', 'number', '14')
          ..mount('tri')
          ..mount('caution')
          ..caution();
        if (hot && live) {
          if (f % 4 < 2) glow(c, deck.at('tri').inflate(18 * u), FxRole.listen.light);
          if (full && f % 4 < 2) glow(c, deck.at('caution').inflate(8 * u), role.light);
          if (_k >= .9 && f % 4 > 1) {
            for (final r in const [172.0, 158.0]) {
              c.drawCircle(deck.spot('dial-pod', 'knob').center, r * u, flat(role.light.withValues(alpha: .4)));
            }
          }
        }
        _pod(c, deck, f, live, on);
        _screen(c, deck, f, live, on);
      });
      if (hot && !full && live && stage.strength.loud) {
        if (Words.of('gogo') case final word?) {
          final wide = min(word.fit(320 * u, stage.size.center(Offset.zero), 0).$1, 400 * u);
          c
            ..save()
            ..translate((250 + (hash(f * 2.1) - .5) * 14) * u, (520 + (hash(f * 3.3) - .5) * 11) * u)
            ..rotate(-.07);
          word.paint(c, wide, clamp01(_live * 3) * lerp(.8, 1.05, (_k - .75) * 4), p);
          c.restore();
        }
      }
    });
    // Below the number, which has to be read just now.
    if (_since >= 0 && stage.strength.loud) cutIn(c, art, 'dial-cutin', Rect.fromLTWH(0, size.height * .485, size.width, size.width * .2), _since - .42, life: 1.4, rail: role.light);
  }

  void _pod(Canvas c, Deck deck, int f, bool live, bool on) {
    deck.mount('dial-pod');
    final u = deck.u, at = deck.at('dial-pod'), points = deck.points('dial-pod', 'lamps'), r = deck.art.drawing('dial-pod').number('lamp') * at.width / 2;
    // Its ends say what they are, if that is short.
    for (final (slot, v) in [('least', d.min), ('most', d.max)]) {
      deck.write('dial-pod', slot, _split(d.tell(v)).$1);
    }
    final n = _shown <= 0 ? 0 : max(1, (_shown * 11).round()), hot = _k >= .75, full = _k >= 1;
    if (on) {
      for (final (i, o) in points.indexed) {
        if (i >= n || (live && hot && !full && i == n - 1 && f.isEven) || (live && full && i > 7 && f % 4 < 2)) continue;
        lamp(c, o, r, Color.lerp(role.light, const Color(0xFFFFFFFF), i < 5 ? 0 : (i < 8 ? .3 : .62))!);
      }
    }
    final knob = deck.spot('dial-pod', 'knob').center;
    if (d.usual case final usual?) {
      final a = (_part(usual) * _sweep - 200) * pi / 180, tip = knob + polar(a, 121 * u), side = polar(a + pi / 2, 9 * u), mark = poly([tip, tip + polar(a, 17 * u) + side, tip + polar(a, 17 * u) - side]);
      c
        ..drawPath(mark, pen(steelInk, 7 * u))
        ..drawPath(mark, flat(stencil));
    }
    final cap = deck.spot('dial-pod', 'cap'), s = 1 + .06 * _grip.x;
    c
      ..save()
      ..translate(cap.center.dx, cap.center.dy)
      ..rotate((22 + _ang.x * _sweep) * pi / 180)
      ..scale(s);
    deck.art.draw(c, 'dial-cap', Rect.fromCenter(center: Offset.zero, width: cap.width, height: cap.height));
    c.restore();
  }

  /// A number and what it counts, when that is a word of its own.
  static (String, String) _split(String say) {
    final m = RegExp(r'^([-+]?[\d.,]+)\s*(\S.*)?$').firstMatch(say), unit = m?.group(2) ?? '';
    return m == null ? (say, '') : (unit.length < 3 ? ('${m.group(1)}$unit', '') : (m.group(1)!, unit));
  }

  void _screen(Canvas c, Deck deck, int f, bool live, bool on) {
    final (number, unit) = _split(d.tell(_v));
    final k = _shown, hot = _k >= .75, full = _k >= 1, flash = live && full && _since >= .168 && f % 4 < 2;
    Screen.draw(c, deck.spot('crt', 'glass'), wide: 220, color: on ? _light : _light.withValues(alpha: .6), flash: flash, t: live ? _t : null, draw: (s) {
      s.text(number, 14, 64, size: 42, room: 118);
      if (unit.isNotEmpty) s.text(unit, 132, 78, size: 14, room: 76, align: TextAlign.right);
      if (hot && live) s.c.translate(((hash(f * 1.3) - .5) * (full ? 4 : 2)).roundToDouble(), 0);
      for (final (i, at) in const [.5, .75, 1.0].indexed) {
        final own = _k >= at, last = full ? 2 : (hot ? 1 : 0), blink = own && live && !full && i == last && f % 4 > 1;
        s.warn(Offset(153 + i * 23, unit.isEmpty ? 66 : 50), 8.5 + i, on: own && !blink);
      }
      // The wave: higher, faster and rougher.
      const y0 = 114.0;
      final a = 2 + 21 * k, dots = Path(), wave = Path();
      for (var x = 12.0; x <= 208; x += 14) {
        dots.addRect(Rect.fromLTWH(x, y0, 5, 1.4));
      }
      dots
        ..addRect(const Rect.fromLTWH(11, y0 - 23, 1.6, 46))
        ..addRect(const Rect.fromLTWH(208, y0 - 23, 1.6, 46));
      s.c.drawPath(dots, flat(s.soft));
      for (var i = 0; i <= 49; i++) {
        final ph = i * (.35 + k * .9) - f * (.5 + k * 1.6), y = (sin(ph) * (.55 + .45 * sin(i * .21 + f * .7)) * a + (hash(i * 3.7 + f * 9.1) - .5) * a * k * k * 1.5).clamp(-24.0, 24.0);
        i == 0 ? wave.moveTo(12, y0 + y) : wave.lineTo(12 + i * 4, y0 + y);
      }
      s.line(wave, w: 2.4);
      final lit = (k * 20).round();
      for (var i = 0; i < 20; i++) {
        final x = 12 + i * 9.9;
        s.block(Rect.fromLTRB(x, 148, x + 6.5, 166), on: i < lit, lean: 3);
      }
    });
  }

  // ---------------------------------------------------------------- the page

  @override
  Widget build(BuildContext context) {
    final c = context.c, p = colors, on = d.onChanged != null, say = d.tell(_v), can = (up: on && _v < d.max, down: on && _v > d.min);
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
          SingleActivator(LogicalKeyboardKey.home): _By(-9999),
          SingleActivator(LogicalKeyboardKey.end): _By(9999),
        },
        actions: {_By: CallbackAction<_By>(onInvoke: (i) => _nudge(i.by))},
        child: LayoutBuilder(builder: (context, room) {
          final size = panelBox(_aspect, room), pod = Rect.fromLTWH(size.width * .068, size.height * .17, size.width * .335, size.height * .545);
          return Center(
            heightFactor: 1,
            child: SizedBox.fromSize(
              size: size,
              child: Stack(clipBehavior: Clip.none, children: [
                Positioned.fill(child: staged(CustomPaint(painter: FxPainter((c, s) => _paint(c, s, p), frame)))),
                Positioned.fromRect(
                  rect: pod,
                  child: Listener(
                    onPointerDown: on ? (e) => _grab(e, e.localPosition + pod.topLeft) : null,
                    onPointerMove: (e) => _drag(e, e.localPosition + pod.topLeft),
                    onPointerUp: _let,
                    onPointerCancel: _let,
                    child: RawGestureDetector(
                      behavior: HitTestBehavior.opaque,
                      // On the dial a finger turns it, whatever the page round it would like to do.
                      gestures: {if (on) EagerGestureRecognizer: GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(EagerGestureRecognizer.new, (_) {})},
                      child: MouseRegion(cursor: on ? SystemMouseCursors.grab : MouseCursor.defer),
                    ),
                  ),
                ),
                if (_ring) Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: PanelRing(c.accent)))),
              ]),
            ),
          );
        }),
      ),
    );
  }
}

class _By extends Intent {
  const _By(this.by);
  final int by;
}

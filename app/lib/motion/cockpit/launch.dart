import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

import '../../data/lang.dart';
import '../kit.dart';
import 'paint.dart';

final cockpitLaunch = Control(
  Style.cockpit,
  'launch',
  words: ['gakon', 'kyuin', 'hasshin'],
  skins: [Skin<HoldData>((d) => onlyPanel(CockpitLaunch(d)))],
  film: Film(
    (toy) => HoldData(t('more.reset'), () => toy.count++, seconds: 1.8, done: t('motion.film.allBack'), role: toy.role),
    acts: [...tap(.1, x: .755, y: .4, hold: .1), ...tap(1.1, x: .755, y: .4, hold: .7), ...tap(2.9, x: .755, y: .4, hold: 2.2)],
    shots: const [0, .13, .22, .4, 1.6, 2.1, 3.3, 3.9, 4.6, 4.92, 5, 5.2, 5.5, 5.92, 6.05, 6.3, 7, 7.7, 8.4, 10.6],
    size: const Size(364, 330),
    width: 340,
  ),
);

/// A button under a guard. A touch lifts the guard, and as long as the hand stays the machine counts down: lamps climb,
/// light gathers in the button, lines close in on it. Let go and it winds back, and says that nothing happened. At the
/// end the robot takes off. When there is nothing to be afraid of (0 seconds), the guard stands open and a tap is enough.
class CockpitLaunch extends StatefulWidget {
  const CockpitLaunch(this.data, {super.key});
  final HoldData data;
  @override
  State<CockpitLaunch> createState() => _CockpitLaunchState();
}

class _CockpitLaunchState extends State<CockpitLaunch> with FxControl, Painted {
  static const _aspect = 1500 / 924, _grace = .3, _flight = 1.95;
  late final _lid = Spring(_quick ? 1 : 0, 560, 15);
  final _cap = Spring(0, 900, 26);
  late bool _open = _quick;
  bool _held = false, _alone = false, _ring = false, _stopped = false, _done = false;

  /// How far the countdown is, how long the hand has been there, and the seconds since it went off and since the robot
  /// left, -1 for never.
  double _p = 0, _wait = 0, _since = -1, _fly = -1;
  double _t = 0, _idle = 9;
  int _turn = 0;

  HoldData get d => widget.data;
  bool get _on => d.onDone != null;
  bool get _quick => d.seconds <= 0;
  bool get _busy => !const {Work.idle, Work.done, Work.failed}.contains(d.work);
  bool get _gone => _since >= 0;
  @override
  FxRole get role => d.role;
  @override
  ArtBook get book => ArtBook.cockpit;
  @override
  List<String> get pictures => const ['launch-sheet', 'crt', 'launch-strip', 'caution', 'launch-open', 'launch-shut', 'launch-cap', 'launch-cutin', 'launch-splash'];

  @override
  void didUpdateWidget(CockpitLaunch old) {
    super.didUpdateWidget(old);
    if (_quick && !_open) _lift();
    if (d.work == old.data.work) return;
    _idle = 0;
    if (d.work == Work.done && _gone && _fly < 0) _finish();
    if (d.work == Work.failed) {
      _since = _fly = -1;
      _close();
    }
    wake();
  }

  @override
  bool move(double dt) {
    _t += dt;
    _idle += dt;
    final was = _p;
    if (_held) {
      _wait += stage.passed;
      if (_wait >= _grace && !_quick) {
        _p = min(1, _p + stage.passed / max(.2, d.seconds * (_alone ? 2 : 1)));
        if ((was * 10).round() != (_p * 10).round()) Haptic.tick();
        if (_p >= 1) _fire();
      }
    } else if (_p > 0 && !_gone) {
      _p = max(0, _p - dt * 2.5);
    }
    if (_gone) _since += dt;
    if (_fly >= 0) _fly += dt;
    _lid
      ..to = _open ? 1 : 0
      ..step(dt);
    _cap
      ..to = _held && _open && (_quick || _wait > _grace * .7) ? 1 : 0
      ..step(dt);
    if (!lively) return _held || _p > 0 || (_gone && _busy && _since < .1);
    return _held || _p > 0 || !_lid.rests || !_cap.rests || (_gone && (_fly < 0 ? _busy || _since < 1.5 : _fly < _flight)) || _idle < 2.2;
  }

  // ---------------------------------------------------------------- the hand

  void _lift() {
    _open = true;
    if (!mounted) return;
    Haptic.beat();
    if (strike() == 0) return;
    _lid.v = 9;
    final w = box!.width, at = Offset(w * .755, w / _aspect * .1);
    front.ticks(at, n: 4, r: w * .1, len: 13, fan: .5, life: .3);
    front.sfx('gakon', Offset(w * .47, w * .06), or: Offset(w * .47, w * .5), size: w * .3, rot: -.12, life: .62);
  }

  void _close() {
    if (!_open || _quick) return;
    _open = false;
    if (lively) Haptic.tick();
    wake();
  }

  void _start({bool alone = false}) {
    if (!_on || _held) return;
    _turn++;
    if (_gone && !_busy) _since = _fly = -1;
    if (_gone) return;
    if (_stopped || _done || _alone != alone) {
      setState(() {
        _stopped = _done = false;
        _alone = alone;
      });
    }
    _p = 0;
    _idle = 0;
    // The lid needs a moment to get out of the way, and whoever only wanted to look can still let go.
    _wait = _open ? _grace * .6 : 0;
    if (!_open) _lift();
    _held = true;
    wake();
  }

  void _stop({bool quiet = false}) {
    if (!_held) return;
    _held = false;
    _idle = 0;
    final far = _p, turn = _turn;
    if (_alone || (far > .02 && !quiet)) {
      setState(() {
        _alone = false;
        _stopped = far > .02 && !quiet;
      });
    }
    wake();
    if (_stopped && strike() > 0) {
      final w = box!.width;
      front
        ..puff(Offset(w * .67, w * .36), n: 4, size: 7 + far * 5, v: const Offset(-22, -14), life: .6)
        ..puff(Offset(w * .84, w * .36), n: 4, size: 6 + far * 5, v: const Offset(22, -16), life: .55);
    }
    after(4, () {
      if (turn != _turn || _held || _gone) return;
      if (_stopped) setState(() => _stopped = false);
      _close();
    });
  }

  void _fire() {
    _held = false;
    d.onDone!();
    if (!mounted) return;
    Haptic.beat();
    _turn++;
    _p = 1;
    _since = 0;
    _fly = -1;
    _idle = 0;
    strike();
    shout(Offset(box!.width * .755, box!.width * .25), true);
    if (!_busy) _finish();
    wake();
  }

  /// The work is done: the robot takes off, and after it the panel is ready for the next time.
  void _finish() {
    final turn = _turn, wait = max(0.0, .95 - _since);
    setState(() => _done = true);
    void end() {
      if (turn != _turn) return;
      _since = _fly = -1;
      _p = 0;
      _close();
      wake();
    }

    if (!lively) {
      _fly = _flight;
      return after(2.4, () {
        if (turn != _turn) return;
        setState(() => _done = false);
        end();
      });
    }
    after(wait, () {
      if (turn != _turn || art == null) return;
      _fly = 0;
      wake();
      _takeOff();
    });
    after(wait + 2.5, end);
    after(wait + 4.6, () => turn == _turn ? setState(() => _done = false) : null);
  }

  void _takeOff() {
    final w = box!.width, h = w / _aspect, art = this.art!, high = w * .97 / art.drawing('launch-splash').aspect, mid = Offset(w * .5, min(h * .44, h + 8 - high * .5)), lean = rnd(-.04, .04);
    // From below on the left, at his place with a jolt, a slow drift, and off to the right.
    front.add(_flight, loud: true, (c, k, t) {
      final a = out(span(k, 0, .11)), b = span(k, .11, .17), slow = span(k, .17, .8), go = inn(span(k, .8, 1));
      final s = k < .11 ? lerp(.25, 1.1, a) : lerp(1.1, 1, b) + slow * .05 - go * .98;
      if (s < .06) return;
      final at = mid + Offset(w * (-.28 * (1 - a) + .015 * slow + .5 * go), high * (.34 * (1 - a) - .02 * slow - .56 * go));
      final f = twelfth(t).toDouble();
      c
        ..translate(at.dx + (hash(f) - .5) * w * .008, at.dy + (hash(f + 5) - .5) * w * .008)
        ..rotate(lean * (1 - go))
        ..scale(s);
      art.draw(c, 'launch-splash', Rect.fromCenter(center: Offset.zero, width: w * .97, height: high));
    });
    after(_flight * .84, () {
      if (!stage.strength.loud) return;
      for (final (x, y, r) in const [(.42, .62, 13.0), (.6, .42, 11.0), (.76, .22, 9.0)]) {
        front.puff(Offset(w * (x + rnd(-.03, .03)), h * (y + rnd(-.04, .04))), size: r * w / 340, n: 5, v: Offset(rnd(-16, 4), rnd(4, 18)), life: rnd(.45, .7));
      }
    });
    after(.2, () {
      Haptic.beat();
      // A tall word stands higher, so that the line under the panel stays free.
      final word = Words.of('hasshin'), tall = word == null ? 0.0 : word.fit(w * .8 * front.scale, stage.size.center(Offset.zero), 0).$1 * word.size.height / word.size.width;
      slam(front, 'hasshin', Offset(w * .52, min(h * .74, h * .94 - tall / 2)), or: Offset(w * .52, -h * .1), size: w * .8, rot: -.07, life: 1.5, big: 1.6);
    });
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (!_on || (e.logicalKey != LogicalKeyboardKey.enter && e.logicalKey != LogicalKeyboardKey.space)) return KeyEventResult.ignored;
    if (e is KeyDownEvent) _start();
    if (e is KeyUpEvent) _let(true);
    return KeyEventResult.handled;
  }

  void _let(bool inside) => _quick && _held && inside ? _fire() : _stop();

  // ---------------------------------------------------------------- the panel

  void _paint(Canvas c, Size size, FxColors p) {
    final art = this.art;
    if (art == null) return;
    final f = twelfth(_t), live = lively, off = live && _p > 0 && !_gone ? shake(_t, size.width * .012 * _p) : Offset.zero;
    onPanel(c, art, 'launch', size, (deck) {
      final u = deck.u;
      c.translate(off.dx, off.dy);
      impactFrames(c, Rect.fromLTWH(0, 0, 1000 * u, 700 * u), _since, p, () {
        deck
          ..mount('launch-sheet')
          ..signs('launch-sheet', stamp: false)
          ..mount('crt')
          ..mount('caution')
          ..caution()
          ..mount('launch-strip');
        _block(c, deck);
        if (_p > .5 && !_gone && live && f % 4 < 2) glow(c, deck.at('caution').inflate(8 * u), role.light);
        _screen(c, deck, f, live);
        final cells = deck.spots('launch-strip', 'lamps'), n = _gone ? 10 : (_p * 10).round(), color = d.work == Work.failed ? FxRole.danger.light : (_done ? FxRole.done.light : role.light);
        for (final (i, r) in cells.indexed) {
          final shown = _gone && _busy ? (i - f) % 5 < 2 || !live : (_gone ? !(live && _since < 2.4 && f % 4 > 1) : i < n && !(live && i == n - 1 && f.isEven));
          if (shown || (d.work == Work.failed && !_gone && _p == 0 && i < 2)) lamp(c, r.center, 0, color, cell: r);
        }
      });
      if (_p > .03 && !_gone && live) {
        _lines(c, deck, f, p);
        _rev(c, deck, p, f);
      }
    });
    if (_gone && live) cutIn(c, art, 'launch-cutin', Rect.fromLTWH(0, size.height * .17, size.width, size.width * .27), _since - .17, life: _busy ? 1.2 : 1.05, rail: role.light);
  }

  /// The button, its lid, and the light that gathers in it.
  void _block(Canvas c, Deck deck) {
    final at = deck.at('launch-open'), k = _lid.x;
    if (k < .12) {
      // Both pictures stand on the same foot.
      final d = deck.art.drawing('launch-shut'), high = at.width / d.aspect;
      return deck.mount('launch-open', as: 'launch-shut', on: Rect.fromLTWH(at.left, at.bottom - high, at.width, high));
    }
    const hinge = .315;
    final cap = deck.spot('launch-open', 'cap'), axle = at.top + at.height * .345, press = _cap.x;
    deck.slice('launch-open', const Rect.fromLTWH(0, hinge, 1, 1 - hinge), Rect.fromLTRB(at.left, at.top + at.height * hinge, at.right, at.bottom));
    c
      ..save()
      ..translate(0, axle)
      ..scale(1, k)
      ..translate(0, -axle);
    deck.slice('launch-open', const Rect.fromLTWH(0, 0, 1, hinge), Rect.fromLTRB(at.left, at.top, at.right, at.top + at.height * hinge));
    c.restore();
    final mid = cap.center + Offset(0, cap.height * .035 * press), r = cap.width / 2;
    if (press > .02) deck.art.draw(c, 'launch-cap', Rect.fromCenter(center: mid, width: cap.width * (1 - .07 * press), height: cap.height * (1 - .07 * press)));
    if (_p <= 0 || _gone) return;
    final hot = _p * _p;
    for (final (i, (grow, a)) in const [(1.0, .5), (.74, .6), (.46, .95)].indexed) {
      final s = clamp01(hot * 1.9 - i * .32);
      if (s > .02) c.drawCircle(mid, r * .93 * grow * lerp(.55, 1, s), flat(Color.lerp(role.light, const Color(0xFFFFFFFF), (i + 1) * .32)!.withValues(alpha: a)));
    }
    if (hot > .3) c.drawCircle(mid, r * (1.12 + .1 * hot), pen(role.light.withValues(alpha: .5), r * .16 * hot));
  }

  /// Lines that close in on the button, new ones in each drawing.
  void _lines(Canvas c, Deck deck, int f, FxColors p) {
    final u = deck.u, at = deck.spot('launch-open', 'cap').center, k = _p * _p * (3 - 2 * _p), path = Path();
    for (var i = 0; i < 30; i++) {
      if (hash(i * 3.3 + f * 1.1) < .55 - k * .5) continue;
      final a = (i + hash(i * 9.1 + f) * .8) / 30 * tau, r = (300 - k * 170 + hash(i * 5.7 + f * 2.3) * 80) * u, long = (260 + 420 * hash(i * 4.1 + f)) * (.5 + k * .6) * u, w = (.3 + hash(i * 2.9 + f) * .7) * (6 + k * 13) * u, side = polar(a + pi / 2, w), way = polar(a, 1);
      path.addPolygon([at + way * r, at + way * (r + long * .8) + side, at + way * (r + long), at + way * (r + long * .8) - side], true);
    }
    c
      ..save()
      ..clipRRect(RRect.fromRectAndRadius(deck.at('launch-sheet').deflate(26 * u), Radius.circular(60 * u)))
      ..drawPath(path, flat(const Color(0xF2FFFFFF)))
      ..restore();
  }

  /// The word of the engine grows with it.
  void _rev(Canvas c, Deck deck, FxColors p, int f) {
    final word = Words.of('kyuin'), u = deck.u;
    if (word == null || !stage.strength.loud || _p < .1) return;
    final wide = word.fit(330 * u, stage.size.center(Offset.zero), 0).$1, s = .4 + _p * .7;
    c
      ..save()
      ..translate((540 + (hash(f * 2.1) - .5) * 14 * _p) * u, (432 + (hash(f * 3.3) - .5) * 12 * _p) * u)
      ..rotate(-.09);
    word.paint(c, min(wide, 380 * u), s * back(clamp01(_p / .12)), p);
    c.restore();
  }

  void _screen(Canvas c, Deck deck, int f, bool live) {
    final failed = d.work == Work.failed && !_gone, holding = _p > .02 && !_gone, color = failed ? FxRole.danger.light : (_done ? FxRole.done.light : role.light), blink = !live || _idle > 2 || f % 6 < 4;
    final flash = live && ((_gone && !_busy && _since < 2.4 && f % 4 < 2) || (holding && _held && _p > .66 && f % 4 < 2));
    Screen.draw(c, deck.spot('crt', 'glass'), wide: 220, color: _on ? color : color.withValues(alpha: .5), flash: flash, t: live && (holding || _gone || _idle < 2) ? _t : null, draw: (s) {
      if (holding && live) s.c.translate(((hash(f * 1.3) - .5) * 5 * _p).roundToDouble(), 0);
      final lit = _gone ? 20 : (_p * 20).round();
      for (var i = 0; i < 20; i++) {
        final x = 12 + i * 9.9;
        s.block(Rect.fromLTRB(x, 146, x + 6.5, 166), on: _gone && _busy ? (i - f) % 8 < 3 : i < lit, lean: 3);
      }
      if (failed) return s.warn(const Offset(110, 88), 46, on: true);
      if (_gone && !_busy) {
        return s.line(
            Path()
              ..moveTo(74, 84)
              ..lineTo(100, 112)
              ..lineTo(150, 50),
            w: 15);
      }
      if (_gone) return s.text('···', 12, 84, size: 40, room: 196, align: TextAlign.center);
      if (holding) {
        final left = d.seconds * (_alone ? 2 : 1) * (1 - _p);
        s
          ..text('${3 - min(2, (_p * 3).floor())}', 22, 84, size: 88, room: 84)
          ..text(left.toStringAsFixed(1), 116, 104, size: 30, room: 92)
          ..line(
              Path()
                ..moveTo(118, 48)
                ..lineTo(138, 48)
                ..lineTo(128, 64)
                ..close(),
              w: 3);
        return;
      }
      if (_open && !_stopped) {
        // Press here: a finger's circle on a button.
        s
          ..line(Path()..addOval(const Rect.fromLTWH(172, 26, 30, 30)), w: 3, on: blink)
          ..block(const Rect.fromLTWH(180, 34, 14, 14), on: blink);
        if (blink) s.text(Signs.of(_quick ? 'launch' : 'hold').toUpperCase(), 14, 98, size: 42, room: 192);
      } else {
        // A padlock.
        s
          ..line(
              Path()
                ..moveTo(180, 38)
                ..lineTo(180, 32)
                ..arcToPoint(const Offset(196, 32), radius: const Radius.circular(8))
                ..lineTo(196, 38),
              w: 4)
          ..block(const Rect.fromLTWH(174, 38, 28, 20))
          ..text(Signs.of('safe').toUpperCase(), 14, 98, size: 42, room: 192);
      }
    });
  }

  // ---------------------------------------------------------------- the page

  @override
  Widget build(BuildContext context) {
    final c = context.c, p = colors, on = _on, look = T.titleM.copyWith(color: on ? c.text : c.text3, fontWeight: FontWeight.w700), stopped = Signs.of('stopped');
    Widget says(String text, bool here, {IconPaths? icon, Color? color}) => ExcludeSemantics(
          child: Visibility(
            visible: here,
            maintainSize: true,
            maintainAnimation: true,
            maintainState: true,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (icon != null) ...[A4Icon(icon, size: 20, color: color ?? look.color!), const SizedBox(width: 8)],
              Flexible(child: Text(text, textAlign: TextAlign.center, style: look.copyWith(color: color))),
            ]),
          ),
        );
    Widget words(Widget child, {required bool low}) => low ? FittedBox(fit: BoxFit.scaleDown, child: child) : child;
    return Semantics(
      container: true,
      button: true,
      enabled: on,
      liveRegion: _done || _stopped,
      label: _done && d.done != null ? d.done : (_stopped ? '$stopped ${d.label}' : d.label),
      // Nobody can hold it with a screen reader's double tap, so that starts it, slower, and a second one stops it.
      onTap: on ? () => _quick ? _fire() : (_held ? _stop() : _start(alone: true)) : null,
      onLongPress: on ? _fire : null,
      child: LayoutBuilder(builder: (context, room) {
        // With little height the panel gives way first, then the words.
        final line = MediaQuery.textScalerOf(context).scale(24), full = panelBox(_aspect, room.copyWith(maxHeight: double.infinity)), low = room.maxHeight < full.height + 12 + line, size = low ? panelBox(_aspect, room.copyWith(maxHeight: max(40, room.maxHeight - 12 - line))) : full;
        return SizedBox(
          width: size.width,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Stack(clipBehavior: Clip.none, children: [
              CustomPaint(size: size, painter: FxPainter((c, s) => _paint(c, s, p), frame)),
              // The button with its guard.
              Positioned.fromRect(rect: Rect.fromLTWH(size.width * .6, size.height * .03, size.width * .31, size.height * .72), child: _hand(on)),
              if (_ring) Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: PanelRing(c.accent)))),
            ]),
            const SizedBox(height: 12),
            // The longest of them keeps the place, so that nothing round it moves.
            Flexible(flex: low ? 1 : 0, child: words(low: low, Stack(alignment: Alignment.center, children: [
              says(d.label, !_stopped && !(_done && d.done != null), icon: d.icon),
              says(stopped, _stopped),
              if (d.done != null) says(d.done!, _done, icon: A4Icons.check, color: c.success),
            ]))),
          ]),
        );
      }),
    );
  }

  Widget _hand(bool on) => Focus(
        canRequestFocus: false,
        skipTraversal: true,
        includeSemantics: false,
        onKeyEvent: _key,
        child: FocusableActionDetector(
          enabled: on,
          mouseCursor: on ? SystemMouseCursors.click : MouseCursor.defer,
          onShowFocusHighlight: (v) => setState(() => _ring = v),
          onFocusChange: (v) => v || _alone ? null : _stop(),
          child: Builder(
            builder: (context) => RawGestureDetector(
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
                          ..onLongPressCancel = (() => _stop(quiet: true))
                          ..onLongPressMoveUpdate = ((e) => (Offset.zero & context.size!).inflate(44).contains(e.localPosition) ? null : _stop())
                          ..onLongPressEnd = ((e) => _let((Offset.zero & context.size!).contains(e.localPosition))),
                      ),
                      TapGestureRecognizer: GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(TapGestureRecognizer.new, (g) => g..onTap = () => _quick ? _fire() : null),
                    },
              child: const SizedBox.expand(),
            ),
          ),
        ),
      );
}

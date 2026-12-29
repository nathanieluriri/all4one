import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

import '../../data/lang.dart';
import '../kit.dart';
import 'paint.dart';

final soapHoldButton = Control(
  Style.soap,
  'hold-button',
  skins: [Skin<HoldData>(SoapHoldButton.new)],
  film: Film(
    (toy) => HoldData(t('motion.film.holdClear'), () => toy.count++, icon: A4Icons.history, done: t('motion.film.cleared'), role: toy.role),
    acts: [...tap(.05, hold: .55), ...tap(1.2, hold: 1.4)],
    shots: const [0, .2, .4, .6, .7, .95, 1.5, 1.8, 2.1, 2.35, 2.45, 2.5, 2.56, 2.65, 2.85, 3.4],
    size: const Size(300, 460),
  ),
);

/// While it is held, a bubble is blown out of it, larger and larger, with what is missing written in it. Full, it tears
/// from one point and rains down as mist. Let go earlier, it sinks back in.
class SoapHoldButton extends StatefulWidget {
  const SoapHoldButton(this.data, {super.key});
  final HoldData data;
  @override
  State<SoapHoldButton> createState() => _SoapHoldButtonState();
}

class _SoapHoldButtonState extends State<SoapHoldButton> with FxControl, Soapy {
  static const _tears = .19;
  final _orb = Spring(0, 110, 11), _press = Spring(1, 210, 14), _tick = Spring(0, 300, 17), _shake = Spring(0, 520, 9);
  final _pill = Bub(Offset.zero, Size.zero, glow: .25, calm: .97), _ball = Bub(Offset.zero, Size.zero, glow: 1, nm: 40), _torn = Bub(Offset.zero, Size.zero, glow: 1, calm: 0);
  bool _held = false, _alone = false, _done = false, _ring = false, _down = false;
  double _charge = 0, _t = 0, _tear = -1;
  Offset _from = Offset.zero;
  int _turn = 0;

  HoldData get d => widget.data;
  @override
  FxRole get role => _done ? FxRole.done : d.role;
  bool get _on => d.onDone != null;

  @override
  void didUpdateWidget(SoapHoldButton old) {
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
      flow += dt * (.4 + _charge * 1.4);
      if (_charge > .68) _ball.hit(1.1 * _charge * dt * 14, _t * 5);
      if (_charge >= 1) _burst();
    } else if (_charge > 0) {
      _charge = max(0, _charge - dt * 3.6);
    }
    if (_tear >= 0) {
      _tear += dt;
      if (_tear > _tears || !lively) _tear = -1;
    }
    _orb.to = _charge;
    var busy = _held || _charge > 0 || _tear >= 0;
    for (final s in [_orb, _press, _tick, _shake]) {
      s.step(dt);
      busy |= !s.rests;
    }
    return busy | flows(dt) | _pill.step(dt) | _ball.step(dt);
  }

  /// How far the bubble may grow: on a small screen or right under the bar there is less room, so it hangs down then.
  double get _most {
    final y = spot?.dy ?? 300, h = box?.height ?? 54, up = y - stage.safe.top, low = stage.size.height - stage.safe.bottom - y - h;
    _down = up < 120 && low > up;
    // With room for it, it gets wider than the button.
    return min(((box?.width ?? 200) * .53).clamp(40, 116) * (.6 + .4 * stage.strength.size), max(20, ((_down ? low : up) - 14) / 1.95));
  }

  /// Where it is and how large when [p] of the time is over.
  (Offset, double) _place(Size s, double p, double most) {
    final q = max(0.0, p), r = 4 + pow(q, .76) * most, sway = Offset(sin(_t * 1.9) * 3.4 * q, sin(_t * 2.5) * 2 * q), rise = pow(q, .88) * (s.height / 2 + most * .86) - 5;
    return (Offset(s.width / 2, _down ? s.height / 2 + rise : s.height / 2 - rise) + sway, r);
  }

  void _start({bool alone = false}) {
    if (!_on || _held) return;
    _turn++;
    if (_done || _alone != alone) {
      setState(() {
        _done = false;
        _alone = alone;
      });
    }
    _held = true;
    _tick.to = 0;
    _press.to = .965;
    _pill
      ..hit(1.6)
      ..glow.to = .7;
    stir();
  }

  void _stop() {
    if (!_held) return;
    _held = false;
    _press.to = 1;
    _pill.glow.to = .25;
    if (_alone) setState(() => _alone = false);
    if (_charge > .05) {
      _pill.hit(-3 * _charge);
      _ball.hit(5 * _charge);
    }
    stir();
  }

  /// A short tap is no answer. The button says so: a bubble looks out, shakes its head and goes back.
  void _refuse() {
    _charge = max(_charge, .22);
    _shake.v = 260;
    _ball.hit(3);
    stir();
  }

  void _burst() {
    final s = context.size!;
    final (at, r) = _place(s, max(_orb.x, d.seconds == 0 ? .6 : .9), _most);
    _held = false;
    d.onDone!();
    if (!mounted) return;
    Haptic.beat();
    final power = strike();
    _charge = 0;
    _orb.x = 0;
    _orb.v = 0;
    _press
      ..to = 1
      ..x = .94;
    if (d.work == Work.idle || d.work == Work.done) _finished();
    stir();
    if (power == 0) return;
    _torn
      ..put(at, Size.square(r))
      ..nm = _ball.nm;
    _from = at + Offset(rnd(.2, .4) * (rnd(1) < .5 ? -1 : 1), -rnd(.25, .45)) * r;
    _tear = 0;
    _pill
      ..hit(4.5)
      ..puff(26);
    shout(at);
    Soap.pop(front, SoapInk(context.c, d.role), Rect.fromCircle(center: at, radius: r), from: _from, mist: 80, beads: 13, lasts: _tears * .8, force: 1.2, clear: Offset.zero & s);
  }

  void _finished() {
    final turn = ++_turn;
    setState(() => _done = true);
    _pill.glow
      ..x = 1
      ..to = .35;
    _tick
      ..x = 0
      ..to = 1;
    stir();
    after(2.4, () {
      if (turn != _turn || d.work == Work.done) return;
      setState(() => _done = false);
      _tick.to = 0;
      _pill.glow.to = .25;
      stir(1);
    });
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (!_on || (e.logicalKey != LogicalKeyboardKey.enter && e.logicalKey != LogicalKeyboardKey.space)) return KeyEventResult.ignored;
    if (e is KeyDownEvent) d.seconds == 0 ? _burst() : _start();
    if (e is KeyUpEvent) _stop();
    return KeyEventResult.handled;
  }

  void _paint(Canvas c, Size s) {
    final most = _most;
    final (at, r) = _place(s, _orb.x, most);
    final look = _on ? ink : SoapInk.off(context.c, role), p = _orb.x, busy = _held || _tear >= 0, by = _press.x;
    _pill.put(s.center(Offset.zero), Size((s.width / 2 - 1.5) * (2 - by), (s.height / 2 - 1.5) * by));
    _ball
      ..put(at, Size.square(p > .01 ? r : 0))
      ..reach = lerp(most * .62, 9, span(p, .72, 1));
    c.translate(_shake.x, 0);
    behind(c);
    Soap.paint(c, Foam([_pill, _ball], solid: .9, grain: 50, center: s.center(Offset.zero)), look, flow, moving: busy);
    if (_tear >= 0) Soap.paint(c, Foam([_torn], solid: .5, grain: 50, center: s.center(Offset.zero), shadow: 0, tear: 2 + _tear / _tears * _torn.r * 1.6, tearAt: _from), SoapInk(context.c, d.role), flow, moving: true);
    if (_ring) c.drawRRect(RRect.fromRectAndRadius((Offset.zero & s).inflate(4), Radius.circular(s.height / 2 + 4)), pen(context.c.accent, 2.5));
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
      excludeSemantics: true,
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: _key,
        child: FocusableActionDetector(
          enabled: on,
          mouseCursor: on ? SystemMouseCursors.click : MouseCursor.defer,
          onShowFocusHighlight: (v) => setState(() => _ring = v),
          onFocusChange: (v) => v || _alone ? null : _stop(),
          child: RawGestureDetector(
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
                        ..onLongPressCancel = _stop
                        ..onLongPressMoveUpdate = ((e) => (Offset.zero & context.size!).inflate(44).contains(e.localPosition) ? null : _stop())
                        ..onLongPressEnd = ((e) => end(e.localPosition)),
                    ),
                    TapGestureRecognizer: GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(TapGestureRecognizer.new, (g) => g..onTap = () => quick ? _burst() : _refuse()),
                  },
            child: Stack(clipBehavior: Clip.none, children: [
              Positioned.fill(child: filmed(_paint)),
              Container(constraints: const BoxConstraints(minWidth: 180, minHeight: 54), child: Center(widthFactor: 1, heightFactor: 1, child: _words(context, on))),
              Positioned.fill(child: IgnorePointer(child: Flow(clipBehavior: Clip.none, delegate: _Inside(this), children: [_part(context)]))),
            ]),
          ),
        ),
      ),
    );
  }

  Color _color(BuildContext context) => !_on ? context.c.text3 : (context.c.dark ? colors.accent : colors.line);

  // The longer of the two keeps the place, so that the box never changes.
  Widget _words(BuildContext context, bool on) {
    final color = _color(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 10),
      child: Stack(alignment: Alignment.center, children: [
        for (final (say, done, here) in [(d.label, false, !_done || d.done == null), if (d.done != null) (d.done!, true, _done)])
          Visibility(
            visible: here,
            maintainSize: true,
            maintainAnimation: true,
            maintainState: true,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (done || _done && d.done == null) ...[RepaintBoundary(child: CustomPaint(size: const Size(20, 16), painter: _Tick(this, color))), const SizedBox(width: 9)] else if (d.icon != null) ...[A4Icon(d.icon!, size: 20, color: color), const SizedBox(width: 9)],
              Flexible(child: Text(say, maxLines: 4, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: T.titleM.copyWith(color: color, fontWeight: FontWeight.w700))),
            ]),
          ),
      ]),
    );
  }

  Widget _part(BuildContext context) => ListenableBuilder(
        listenable: frame,
        builder: (context, _) => Text('${(_charge * 100).round()}%', textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3), style: T.titleL.copyWith(color: context.c.text, fontWeight: FontWeight.w700, fontFeatures: const [FontFeature.tabularFigures()])),
      );
}

/// Keeps how far it is in the middle of the bubble, where the finger does not hide it.
class _Inside extends FlowDelegate {
  _Inside(this.s) : super(repaint: s.frame);
  final _SoapHoldButtonState s;
  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints box) => const BoxConstraints();

  @override
  void paintChildren(FlowPaintingContext c) {
    final size = c.getChildSize(0)!, r = s._ball.r, by = min(1.0, (r * 1.35 - 14) / size.width);
    if (by < .45 || s._charge <= 0 || (s._down ? s._ball.y.x - c.size.height : -s._ball.y.x) < size.height * by / 2 - 5) return;
    c.paintChild(0, transform: Matrix4.translationValues(s._ball.x.x + s._shake.x, s._ball.y.x, 0)
      ..scaleByDouble(by, by, 1, 1)
      ..translateByDouble(-size.width / 2, -size.height / 2, 0, 1));
  }

  @override
  bool shouldRepaint(_Inside old) => old.s != s;
}

class _Tick extends CustomPainter {
  _Tick(this.s, this.color) : super(repaint: s.frame);
  final _SoapHoldButtonState s;
  final Color color;

  @override
  void paint(Canvas c, Size size) {
    final k = clamp01(s._tick.x);
    if (k < .02) return;
    final a = Offset(size.width / 2 - 7.5, 8.5), b = Offset(size.width / 2 - 2.7, 13.3), e = Offset(size.width / 2 + 7.5, 2.5), one = min(1.0, k * 2.4), two = span(k, .4, 1), path = Path()..moveTo(a.dx, a.dy);
    final m = Offset.lerp(a, b, one)!, n = Offset.lerp(b, e, two)!;
    path.lineTo(m.dx, m.dy);
    if (two > 0) path.lineTo(n.dx, n.dy);
    c.drawPath(path, pen(color, 3));
  }

  @override
  bool shouldRepaint(_Tick old) => old.color != color;
}

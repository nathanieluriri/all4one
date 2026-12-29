import 'dart:math';

import 'package:flutter/services.dart';

import '../../data/lang.dart';
import '../kit.dart';
import 'paint.dart';

final cartoonSlider = Control(
  Style.cartoon,
  'slider',
  words: ['toot'],
  skins: [Skin<AmountData>(CartoonSlider.new)],
  film: Film(
    (toy) => AmountData(toy.value, min: 0, max: 12, steps: 12, onChanged: (v) => toy.value = v, label: t('motion.film.louder'), say: (v) => '+${v.round()} dB', role: toy.role),
    start: (toy) => toy.value = 3,
    pose: (toy) => toy.value = 5,
    acts: [...drag(.1, .28, (.62, .7), (.98, .7)), ...drag(1.6, 1, (.9, .7), (.5, .7))],
    shots: const [0, .16, .22, .28, .36, .46, .6, .85, 1.5, 1.9, 2.3, 2.62, 3.4],
    size: const Size(330, 230),
    width: 300,
  ),
);

class _Note {
  _Note(this.near) : drift = rnd(1), flip = rnd(1) < .5;
  final double drift, near;
  final bool flip;
  double t = 0;
}

class _Nudge extends Intent {
  const _Nudge(this.by);
  final int by;
}

/// A trombone with somebody inside. His own hand holds the slide, so how far it is out is the value, and it is as long
/// as there is room for. Notes come out of the bell while it moves, a fast pull gets a real blast, and he watches your
/// finger all the way.
class CartoonSlider extends StatefulWidget {
  const CartoonSlider(this.data, {super.key});
  final AmountData data;
  @override
  State<CartoonSlider> createState() => _CartoonSliderState();
}

class _CartoonSliderState extends State<CartoonSlider> with FxControl, Painted {
  // The original's page: his horn, the floor, and where the slide begins.
  static const _wide = 146.0, _high = _wide * 341 / 380, _left = 4.0, _top = 30.0, _floor = 190.0, _from = 178.0, _grip = 24.0, _page = Rect.fromLTWH(0, 24, 300, 184);
  static const _gold = Color(0xFFF0B02C), _shine = Color(0xFFFFDF85);

  late double _x = d.part, _was = _x;
  final _blow = Spring(0, 520, 13), _hold = Spring(0, 600, 24), _gaze = Gaze();
  final _notes = <_Note>[];
  double _speed = 0, _t = 0, _idle = 9, _lastNote = 9, _lastToot = 9, _u = .8, _last = 0;
  bool _hand = false, _ring = false, _moved = false;

  AmountData get d => widget.data;
  @override
  FxRole get role => d.role;
  @override
  ArtBook get book => ArtBook.cartoon;
  @override
  List<String> get pictures => const ['trombone', 'note', 'fist', 'shoe'];

  /// Units across, and how far the slide goes out at most.
  double get _across => (box?.width ?? 300 * _u) / _u;
  double get _to => _across - 18;
  double _end(double part) => lerp(_from, _to, part);
  Offset get _face => Offset(_left + _wide * .33, _top + _high * .47);

  @override
  void didUpdateWidget(CartoonSlider old) {
    super.didUpdateWidget(old);
    if (d.value == old.data.value) return;
    if (_hand && d.steps != null && d.steps! <= 60) Haptic.tick();
    _idle = 0;
    wake();
  }

  @override
  bool move(double dt) {
    _t += dt;
    _was = _x;
    _x = lively ? lerp(_x, d.part, 1 - exp(-dt * 26)) : d.part;
    if ((_x - d.part).abs() < .0008) _x = d.part;
    // Counted in the length that the hand really goes, so a long slide is not quicker for being long.
    if (dt > 0) _speed = lerp(_speed, (_x - _was).abs() / dt * (_to - _from) / 104, 1 - exp(-dt * 22));
    _idle = _x == _was && !_hand ? _idle + dt : 0;
    _lastNote += dt;
    _lastToot += dt;
    for (final n in _notes) {
      n.t += dt;
    }
    _notes.removeWhere((n) => n.t >= 1.1);
    if (lively && _moved) {
      if (_speed > 2.4 && _lastToot > 1.2) _toot(min(1.0, .8 + _speed * .05));
      if (_speed > .12 && _lastNote > .24 - min(.14, _speed * .03)) _note();
    }
    if (_idle > .4) _moved = _moved && !_hand && _x != d.part;
    if (_hand) _gaze.watch(_face, Offset(_end(_x) - _grip, _top + _high * .7), 60);
    _hold
      ..to = _hand ? 1 : 0
      ..step(dt);
    _blow.step(dt);
    _gaze.step(dt);
    if (!lively) {
      _notes.clear();
      _idle = 9;
    }
    return _x != d.part || _idle < 1.6 || _notes.isNotEmpty || !_blow.rests || !_hold.rests || !_gaze.rests;
  }

  void _note() {
    _lastNote = 0;
    _notes.add(_Note(min(1, _speed)));
  }

  void _toot(double big) {
    _lastToot = 0;
    _blow.x = 1;
    if (strike() == 0) return;
    Haptic.beat();
    final u = _u, bell = Offset(_left + _wide * .84, _top + _high * .2 - _page.top) * u;
    shout(bell);
    front.sfx('toot', bell + Offset(max(92, _across * .5 - 78) * u, -16 * u), or: bell + Offset(92 * u, 20 * u), size: 126 * u * big, rot: -.05, life: .55);
  }

  /// A tap on himself is a joke of its own: he honks, and nothing is changed.
  void _honk() {
    for (var i = 0; i < 3; i++) {
      after(i * .07, _note);
    }
    _gaze.blink(.12);
    _lastToot = 9;
    _toot(.8);
    _idle = 0;
    wake();
  }

  void _take(bool on) {
    _hand = on;
    _idle = 0;
    if (on) {
      _moved = true;
    } else {
      _gaze
        ..rest()
        ..blink();
    }
    wake();
  }

  bool _onHim(Offset at) => at.dx < (_from - _grip - 26) * _u;
  void _set(double dx) {
    final v = _last = d.at((dx / _u - _from + _grip) / (_to - _from));
    if (v != d.value) d.onChanged!(v);
  }

  void _tap(TapUpDetails e) {
    if (_onHim(e.localPosition)) {
      _take(false);
      return _honk();
    }
    _moved = true;
    _set(e.localPosition.dx);
    d.onEnd?.call(_last);
    Haptic.tick();
    _take(false);
  }

  void _nudge(int by) {
    if (d.onChanged == null) return;
    d.nudge(by);
    _moved = true;
    _idle = 0;
    _note();
    wake();
  }

  /// A gold tube with a line of ink on both sides, open at its ends.
  static void _tube(Toon t, Path p, double w, [double ink = 2.3]) => t.under
      ? t.c.drawPath(p, pen(Art.cream, w + t.edge * 2, round: false))
      : (t.c
        ..drawPath(p, pen(toonInk, w, round: false))
        ..drawPath(p, pen(_gold, w - ink * 2, round: false)));

  void _draw(Toon t, A4Colors theme) {
    final still = _idle >= 1.6, calm = still ? 0.0 : 1 - span(_idle, .8, 1.6), bob = beat(_t, .4) * calm, blow = _blow.x, puff = clamp01(_speed * .6) + max(0, blow) * .7 + _x * .5;
    final end = _end(_x), hy = _top - bob * 2, hsx = 1 + .035 * puff - .03 * min(0, blow), hsy = 1 + .02 * bob + .02 * _x - .05 * blow, d = t.art.drawing('trombone');
    Offset at(Offset p) => Offset(_left + _wide / 2 + (p.dx - .5) * _wide * hsx, hy + _high - (1 - p.dy) * _high * hsy);
    void horn() => t.place('trombone', _left + _wide / 2, hy + _high, _wide, sx: hsx, sy: hsy);
    final up = at(d.point('top')), low = at(d.point('low')), steps = this.d.steps, marks = steps != null && steps <= 20 ? steps : 10;

    t.over(() {
      final ruler = Path(), y = low.dy;
      for (var i = 0; i <= marks; i++) {
        final x = _end(i / marks) - _grip;
        ruler
          ..moveTo(x, y + 24)
          ..lineTo(x, y + (i % (marks == 10 ? 5 : max(1, marks ~/ 2)) == 0 ? 13 : 18));
      }
      t.c.drawPath(ruler, pen(t.mark, 2.2));
    });
    // He taps a foot while he plays.
    final tap = still ? 0.0 : beat(_t, .4) * calm * 5;
    t
      ..leg(_left + 44, hy + _high * .88, _left + 34, _floor - 6, sag: -3, dir: -1, w: 34)
      ..leg(_left + 76, hy + _high * .91, _left + 88, _floor - 6 - tap * .4, sag: 3, w: 34, rot: -tap * .05);
    horn();
    t.eyes('trombone', _left + _wide / 2, hy + _high, _wide, this.d.onChanged == null ? _asleep : _gaze, sx: hsx, sy: hsy);

    // Two inner tubes that stay, each out of the dark of its opening; then the outer one that the hand moves.
    for (final p in [up, low]) {
      t.c.save();
      if (!t.under) t.c.clipPath(Path()..addOval(Rect.fromCenter(center: p, width: 4.8, height: 9.8))..addRect(Rect.fromLTRB(p.dx, p.dy - 12, _across + 20, p.dy + 12)));
      _tube(t, Path()..moveTo(p.dx - 3.4, p.dy)..lineTo(end - 6, p.dy), 7.6, 1.9);
      t.c.restore();
    }
    // The handle: a post with a knob, and his fist goes round the middle of it.
    final post = end - _grip, grip = _hold.x;
    _tube(t, Path()..moveTo(post, up.dy)..lineTo(post, up.dy - 40), 9);
    t.shape(Path()..addOval(Rect.fromCircle(center: Offset(post, up.dy - 42), radius: 6.2)), _gold, lw: 2.3);
    final r = (low.dy - up.dy) / 2, outer = Path()
      ..moveTo(end - 42, up.dy)
      ..lineTo(end, up.dy)
      ..arcToPoint(Offset(end, low.dy), radius: Radius.circular(r))
      ..lineTo(end - 42, low.dy);
    _tube(t, outer, 12.5);
    t.over(() {
      final rim = Path();
      for (final y in [up.dy, low.dy]) {
        rim
          ..moveTo(end - 42, y - 6.2)
          ..lineTo(end - 42, y + 6.2);
      }
      t.c
        ..drawCircle(Offset(post - 2, up.dy - 44), 1.8, flat(_shine))
        ..drawPath(rim, pen(toonInk, 2.4))
        ..drawLine(Offset(end - 38, up.dy - 2.2), Offset(end - 4, up.dy - 2.2), pen(_shine, 1.8));
    });
    // His arm comes from behind his cheek and passes in front of the bell: so he is drawn once more over its beginning.
    final hx = post, gy = up.dy - 22, way = t.hose(_left + _wide * .27, hy + _high * .73, hx - 11, gy, sag: 10 + 3 * _x + _speed.clamp(0, 3) * 3, to: -.16);
    if (!t.under) {
      t.c
        ..save()
        ..clipPath(Path()
          ..addOval(Rect.fromCircle(center: at(d.point('cheek')), radius: _wide * .2))
          ..addRect(Rect.fromPoints(at(d.spot('mouth').topLeft), at(d.spot('mouth').bottomRight))));
      horn();
      t.eyes('trombone', _left + _wide / 2, hy + _high, _wide, this.d.onChanged == null ? _asleep : _gaze, sx: hsx, sy: hsy);
      t.c.restore();
    }
    t.hand('fist', hx - 11, gy, way, w: 25 + 3 * grip, inward: -1);
    if (grip > .3) t.ticks(post, up.dy - 52, 3, 8, 8 + 9 * grip, a0: -2.3, a1: -.85, lw: 2.2, seed: (_t * 6).floorToDouble());
    // Notes leave the bell in drawings, not smoothly, and go by shrinking.
    final bell = d.point('bell');
    for (final n in _notes) {
      final k = (n.t / 1.1 * 13).floor() / 13, big = (18 + 9 * n.near) * (k < .6 ? 1 : 2.5 - 2.5 * k);
      t.place('note', _left + _wide * bell.dx + 22 + k * (50 + n.drift * 60), _top + _high * bell.dy - 8 - k * (36 + n.drift * 30) + sin(k * 9 + n.drift * 6) * 5, big, rot: (n.drift - .5) * .7, flip: n.flip);
    }
  }

  static final _asleep = Gaze()
    ..blink(9)
    ..step(1);

  @override
  Widget build(BuildContext context) {
    final on = d.onChanged != null, theme = context.c;
    return LayoutBuilder(builder: (context, room) {
      final wide = room.maxWidth.isFinite ? min(room.maxWidth, 480.0) : 300.0;
      _u = min(min(.8, wide / 260), room.maxHeight / _page.height);
      final u = _u;
      return Center(
        widthFactor: room.maxWidth.isFinite ? null : 1,
        heightFactor: 1,
        child: Semantics(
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
              onTapDown: on ? (e) => _onHim(e.localPosition) ? null : _take(true) : null,
              onTapUp: on ? _tap : null,
              onTapCancel: on ? () => _take(false) : null,
              onHorizontalDragStart: on
                  ? (e) {
                      _take(true);
                      _set(e.localPosition.dx);
                    }
                  : null,
              onHorizontalDragUpdate: on ? (e) => _set(e.localPosition.dx) : null,
              onHorizontalDragCancel: on ? () => _take(false) : null,
              onHorizontalDragEnd: on
                  ? (_) {
                      d.onEnd?.call(_last);
                      _take(false);
                    }
                  : null,
              child: ExcludeSemantics(
                child: SizedBox(
                  width: wide,
                  height: _page.height * u,
                  child: CustomPaint(
                    painter: FxPainter((c, size) {
                      final art = this.art;
                      if (_ring) c.drawRRect(RRect.fromRectAndRadius((Offset.zero & size).inflate(4), const Radius.circular(20)), pen(role.main(theme), 2.5));
                      if (art == null) return;
                      c
                        ..save()
                        ..scale(u)
                        ..translate(0, -_page.top);
                      Toon.draw(c, art, dark: theme.dark, edge: min(3.4, 1.7 / u), draw: (t) => _draw(t, theme));
                      c.restore();
                    }, frame),
                    child: Flow(clipBehavior: Clip.none, delegate: _Under(this), children: [
                      Text(d.tell(d.value), maxLines: 1, style: T.titleS.copyWith(color: theme.text, fontWeight: FontWeight.w700, fontFeatures: const [FontFeature.tabularFigures()])),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    });
  }
}

/// Carries the value along under the hand, and keeps it inside the box.
class _Under extends FlowDelegate {
  _Under(this.s) : super(repaint: s.frame);
  final _CartoonSliderState s;
  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints box) => BoxConstraints(maxWidth: box.maxWidth);

  @override
  void paintChildren(FlowPaintingContext c) {
    final size = c.getChildSize(0)!, x = (s._end(s._x) - _CartoonSliderState._grip) * s._u - size.width / 2;
    c.paintChild(0, transform: Matrix4.translationValues(x.clamp(0, max(0, c.size.width - size.width)), c.size.height - 24 * s._u - (size.height - 20 * s._u) * .3, 0));
  }

  @override
  bool shouldRepaint(_Under old) => old.s != s;
}

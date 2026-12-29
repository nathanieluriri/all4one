import 'dart:math';

import 'package:flutter/rendering.dart';

import '../../data/lang.dart';
import '../../ui/widgets.dart' show A4Button;
import '../kit.dart';
import '../manga/small.dart' show freshWord;
import 'paint.dart';

final Control cartoonToast = Control(
  Style.cartoon,
  'toast',
  words: ['ding'],
  leave: .4,
  skins: [Skin<NoteData>(CartoonToast.new)],
  film: Film(
    (toy) => NoteData(t('motion.film.saved'), action: t('motion.film.open'), onAction: () => toy.on = false, leaving: toy.leaving, close: () => toy.on = false, role: toy.role),
    acts: [...tap(.05, y: .1, hold: .05), ...tap(3, y: .1, hold: .05)],
    shots: const [.1, .16, .22, .3, .4, .46, .52, .6, .8, 1.4, 2.9, 3.16, 3.24, 3.32],
    size: const Size(330, 300),
    width: 300,
    show: (context, toy) => Column(mainAxisSize: MainAxisSize.min, children: [
      A4Button(t(toy.on ? 'motion.film.sendOff' : 'motion.film.showNote'), look: Look.text, () => toy.on = !toy.on),
      const SizedBox(height: 10),
      SizedBox(
        height: 124,
        child: Leaving(
          seconds: cartoonToast.leave,
          here: toy.on,
          builder: (context, leaving) => Center(child: CartoonToast(NoteData(t('motion.film.saved'), action: t('motion.film.open'), onAction: () => toy.on = false, leaving: leaving, close: () => toy.on = false, role: toy.role))),
        ),
      ),
    ]),
  ),
);

/// A toaster hops up, holds his breath and pops the note out, which gets as wide as its words; he carries it on both
/// hands. When it goes, it drops back into the slot and he sinks away. A flick takes it off him sideways, a tap on him
/// sends both away.
class CartoonToast extends StatefulWidget {
  const CartoonToast(this.data, {super.key});
  final NoteData data;
  @override
  State<CartoonToast> createState() => _CartoonToastState();
}

class _CartoonToastState extends State<CartoonToast> with FxControl, Painted {
  // The original's units, in which the toaster is 168 wide; the drawings of each part of the way up.
  static const _wide = 168.0, _u = 92 / _wide, _tall = _wide * 313 / 420, _hop = 4.0, _wind = 4.0, _over = 74.0, _slot = .118;

  /// From the bottom of the box to where the bread stands.
  static const _stand = _tall * (1 - _slot) * _u;
  final _drag = Spring(0, 320, 24), _gaze = Gaze();
  double _k = 0, _out = -1, _wait = 0;
  bool _said = false;
  int _thrown = 0;
  Size _bread = Size.zero;

  /// Another note has taken this one's place in this very frame, and he is still there.
  static bool _there = false;

  NoteData get d => widget.data;
  @override
  FxRole get role => d.role;
  @override
  ArtBook get book => ArtBook.cartoon;
  @override
  List<String> get pictures => const ['toaster-0', 'toaster-1', 'toast', 'fist', 'palm'];
  static const _popped = _hop + _wind;

  @override
  void initState() {
    super.initState();
    d.leaving.addListener(_leave);
    if (_there) _k = _hop;
    if (!lively) _k = _over;
    wake();
  }

  @override
  void didUpdateWidget(CartoonToast old) {
    super.didUpdateWidget(old);
    if (old.data.leaving == d.leaving) return;
    old.data.leaving.removeListener(_leave);
    d.leaving.addListener(_leave);
  }

  @override
  void deactivate() {
    if (_out < 0 && lively && !_there) {
      _there = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _there = false);
    }
    super.deactivate();
  }

  @override
  void dispose() {
    d.leaving.removeListener(_leave);
    super.dispose();
  }

  void _leave() {
    if (!d.leaving.value || _out >= 0) return;
    _out = lively ? 0 : 99;
    if (_thrown != 0) {
      _drag
        ..to = _thrown * stage.size.width
        ..v = _thrown * max(_drag.v.abs(), 1100.0);
    } else {
      _drag.to = 0;
    }
    wake();
  }

  @override
  bool move(double dt) {
    if (!lively) _k = _over;
    if (art == null) {
      // Nobody waits for pictures: if they are late, the words come without the show.
      if (_wait <= .25 && (_wait += dt) > .25) _k = _over;
    } else {
      _k = min(_over, _k + dt * fps);
    }
    if (_out >= 0) _out += dt * fps;
    if (!_said && _k >= _popped) {
      _said = true;
      if (lively && _out < 0) _ding();
    }
    if (_k > 40 && _k - dt * fps <= 40) _gaze.blink();
    _drag.step(dt);
    _gaze.step(dt);
    return _k < _over || art == null && _wait <= .25 || (_out >= 0 && _out < 14) || !_drag.rests || !_gaze.rests;
  }

  void _ding() {
    Haptic.beat();
    if (strike() == 0) return;
    final s = box!, w = _bread.width;
    shout(Offset(s.width / 2, 0));
    _gaze.watch(Offset.zero, const Offset(4, -40), 30);
    after(.5, _gaze.rest);
    if (freshWord()) front.sfx('ding', Offset(s.width / 2 + min(w * .5, s.width * .5 - 36), -24), or: Offset(s.width / 2 + min(w * .5, s.width * .5 - 36), s.height - 26), size: 74, rot: .08, life: .55);
  }

  void _pull(DragUpdateDetails e) {
    _drag
      ..x += e.delta.dx
      ..to = _drag.x
      ..v = 0;
    _gaze.watch(Offset.zero, Offset(_drag.x, -30), 60);
    wake();
  }

  void _let(DragEndDetails e) {
    final v = e.velocity.pixelsPerSecond.dx;
    if (_drag.x.abs() > 80 || (v.abs() > 500 && v.sign == _drag.x.sign)) {
      _thrown = _drag.x > 0 ? 1 : -1;
      _drag.v = v;
      return d.close();
    }
    _drag.to = 0;
    _gaze.rest();
    wake();
  }

  double get _ring => _k >= _over ? 0 : ringing(_k - _popped, 14, .9, 3.6);

  /// How far the bread is out of the slot, a little further while it still swings.
  double get _rise {
    final up = clamp01((_k - _popped) / 3) + (_k >= _over ? 0 : max(0.0, ringing(_k - _popped - 3, 12, .8, 3)) * .1);
    return _out >= 0 && _thrown == 0 ? up * clamp01(1 - _out / 4) : up;
  }

  /// Out of a narrow slot comes a wide piece: it is pulled like dough and springs back.
  double get _spread => max(.2, lerp(.2, 1, clamp01(_rise)) - (_k >= _over ? 0 : .07 * ringing(_k - _popped - 3, 12, .8, 3)));

  /// Where the bread is drawn now: moved by the drag, and pushed down into the slot.
  Matrix4 _way(Size size) {
    final low = _bread.height * (1 - _rise);
    return Matrix4.translationValues(size.width / 2 + _drag.x, _bread.height + low , 0)
      ..rotateZ(_drag.x * .0006 + (_k >= _over ? 0 : sin((_k - _popped) * .5) * .012 * clamp01((_over - _k) / 40)))
      ..scaleByDouble(_spread, 1, 1, 1)
      ..translateByDouble(-size.width / 2, -_bread.height, 0, 1);
  }

  /// How far he is below, from 0 to 1.
  double get _off => _out >= 0 ? easeInOut(clamp01((_out - 3) / 6)) : (_k >= _hop ? 0 : 1 - back(clamp01(_k / _hop)));

  void _paint(Canvas c, Size size, A4Colors theme) {
    final art = this.art;
    if (_bread.isEmpty || _off >= 1) return;
    if (art == null) {
      if (_k < _over) return;
      final slab = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(size.width / 2 + _drag.x, _bread.height / 2), width: _bread.width, height: _bread.height), const Radius.circular(14));
      c
        ..drawRRect(slab, flat(const Color(0xFFF7CB72)))
        ..drawRRect(slab, pen(toonInk, 2.2));
      return;
    }
    c.save();
    if (_off > 0) c.clipRect(Rect.fromLTRB(-200, -200, size.width + 200, size.height));
    Toon.draw(c, art, dark: theme.dark, edge: 1.7, draw: (t) => _draw(t, size));
    c.restore();
  }

  void _draw(Toon t, Size size) {
    final c = t.c, k = _k - _hop, wind = k >= 0 && k < _wind && _out < 0, up = _rise > 0, still = _k >= _over && _out < 0, f = (_k).floorToDouble(), pop = _ring;
    final bob = still ? 0.0 : beat(_k / fps, .7) * (1 - span(_k, 50, _over)), shake = wind ? (hash(f * 2.3) - .5) * 5 : 0.0, sy = wind ? .88 - .05 * sin(k * 2) : 1 + .16 * pop + .03 * bob, sx = wind ? 1.07 : 1 - .08 * pop;
    final mid = size.width / 2, down = _off * (_tall * _u + 20), foot = size.height - 1 + down, stand = foot - _tall * _u * sy * (1 - _slot);
    // With wide bread he holds it from below; with a small piece he throws his hands up beside it.
    final half = _bread.width / 2, carry = half > 66, lift = up ? clamp01((_k - _popped) / 3) : 0.0;
    final arms = <void Function()>[];
    for (final way in const [-1.0, 1.0]) {
      final far = carry ? min(half - 16, 78.0) : 60.0, hx = mid + way * lerp(wind ? 52 : 58, far, lift) + shake + (carry ? _drag.x * .1 : 0), hy = lerp(foot - _tall * _u * (wind ? .38 : .56), carry ? stand + 15 : foot - _tall * _u - 6 - bob * 3, lift) + (carry ? 0 : bob);
      final kind = wind ? 'fist' : 'palm', turn = wind ? -way : (carry ? lerp(0, -way * .15, lift) : -way * .15), reach = t.reach(mid + way * _wide * _u * .33 + shake, foot - _tall * _u * .33, hx, hy, sag: way * (wind ? -6 : lerp(6, carry ? 13 : 6, lift)), w: 18, turn: turn, lw: 4.6);
      arms.add(() => t.hand(kind, hx, hy, reach, w: 18, inward: -way));
    }
    final name = wind ? 'toaster-1' : 'toaster-0';
    t.place(name, mid + shake, foot, _wide * _u, sx: sx, sy: sy);
    if (!wind) t.eyes(name, mid + shake, foot, _wide * _u, _gaze, sx: sx, sy: sy);
    if (up) {
      final slotX = mid + shake + (.456 - .5) * _wide * _u * sx;
      c.save();
      // The middle stands in the slot, behind its front edge; what is wider hangs over.
      if (_thrown == 0) {
        final low = stand + (t.under ? 1 : 0);
        c.clipPath(Path()
          ..addRect(Rect.fromLTRB(-300, -200, size.width + 300, low))
          ..addRect(Rect.fromLTRB(-300, low - 1, slotX - 27, low + (_rise > .9 ? 12 : 0)))
          ..addRect(Rect.fromLTRB(slotX + 27, low - 1, size.width + 300, low + (_rise > .9 ? 12 : 0))));
      }
      c
        ..translate(0, stand + 5 - _bread.height)
        ..transform(_way(size).storage);
      _slab(t, Offset(mid - half, 0) & _bread);
      c.restore();
      final away = max(_bread.height * .5 + 12, min(half * .7 + 18, 74.0));
      if (_k - _popped < 7 && _out < 0) t.ticks(slotX, stand - _bread.height * .5, 7, away + (_k - _popped) * 3, away + 9 + (_k - _popped) * 6, a0: -pi * .85, a1: -pi * .15, seed: f ~/ 2 + 3.0);
    }
    for (final a in arms) {
      a();
    }
  }

  /// A slice as wide as its words: both ends keep their shape.
  void _slab(Toon t, Rect r) {
    const from = .34;
    final c = t.c, own = r.height * t.art.drawing('toast').aspect, edge = t.edge;
    if (r.width <= own * 1.02) return t.place('toast', r.left, r.top, own, ax: 0, ay: 0);
    final cap = own * from, middle = (r.width - cap * 2) / (own * (1 - from * 2));
    for (final (part, x0, x1, s) in [(0.0, r.left, r.left + cap, 1.0), (from, r.left + cap, r.right - cap, middle), (1 - from, r.right - cap, r.right, 1.0)]) {
      c
        ..save()
        ..clipRect(Rect.fromLTRB(part == 0 ? x0 - edge - 1 : x0, r.top - edge - 1, part > .5 ? x1 + edge + 1 : x1, r.bottom + edge + 1), doAntiAlias: false)
        ..translate(x0 - own * part * s, r.top)
        ..scale(s, 1);
      t.place('toast', 0, 0, own, ax: 0, ay: 0);
      c.restore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.c, act = d.action != null;
    final words = Padding(
      padding: EdgeInsets.fromLTRB(20, act ? 3 : 11, act ? 14 : 20, act ? 5 : 13),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        // Ink on bread in every theme.
        Flexible(child: Padding(padding: EdgeInsets.symmetric(vertical: act ? 6 : 0), child: Text(d.text, textAlign: act ? TextAlign.start : TextAlign.center, style: T.bodyM.copyWith(color: toonInk, fontWeight: FontWeight.w700)))),
        if (act) ...[
          const SizedBox(width: 10),
          Touch(
            label: d.action,
            radius: 16,
            ring: toonInk,
            onTap: d.onAction,
            child: SizedBox(
              height: 44,
              child: Center(
                widthFactor: 1,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(13, 6, 13, 7),
                  decoration: BoxDecoration(color: Art.cream, borderRadius: BorderRadius.circular(16), border: Border.all(color: toonInk, width: 1.8)),
                  child: Text(d.action!, style: T.labelL.copyWith(color: toonInk, fontWeight: FontWeight.w800)),
                ),
              ),
            ),
          ),
        ],
      ]),
    );
    return Semantics(
      container: true,
      onDismiss: d.close,
      child: CustomPaint(
        painter: FxPainter((c, size) => _paint(c, size, theme), frame),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          GestureDetector(
            onHorizontalDragUpdate: _pull,
            onHorizontalDragEnd: _let,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52, minWidth: 92, maxWidth: 520),
              child: _Sized(
                (s) => _bread = s,
                child: ListenableBuilder(
                  listenable: frame,
                  builder: (context, child) => Transform(
                    transform: art == null ? Matrix4.identity() : (Matrix4.translationValues(-(box?.width ?? _bread.width) / 2 + _bread.width / 2, 5 - _off * 20, 0)..multiply(_way(box ?? _bread))),
                    transformHitTests: false,
                    child: Visibility(visible: _rise > .6 || (!lively && _out < 0), maintainState: true, maintainAnimation: true, maintainSize: true, maintainSemantics: true, maintainInteractivity: true, child: child!),
                  ),
                  child: Center(widthFactor: 1, heightFactor: 1, child: words),
                ),
              ),
            ),
          ),
          GestureDetector(onTap: d.close, child: const SizedBox(width: _wide * _u, height: _stand, child: ColoredBox(color: Color(0x00000000)))),
        ]),
      ),
    );
  }
}

/// Tells how large its child became.
class _Sized extends SingleChildRenderObjectWidget {
  const _Sized(this.tell, {required super.child});
  final ValueChanged<Size> tell;
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderSized(tell);
  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) => (renderObject as _RenderSized).tell = tell;
}

class _RenderSized extends RenderProxyBox {
  _RenderSized(this.tell);
  ValueChanged<Size> tell;
  @override
  void performLayout() {
    super.performLayout();
    tell(size);
  }
}

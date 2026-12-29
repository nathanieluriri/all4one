import 'dart:math';

import '../../data/lang.dart';
import '../kit.dart';
import '../manga/small.dart' show freshWord;
import 'paint.dart';

final cartoonCheckbox = Control(
  Style.cartoon,
  'checkbox',
  words: ['splat'],
  skins: [Skin<CheckData>(CartoonCheckbox.new)],
  film: Film(
    (toy) => CheckData(toy.on, onChanged: (v) => toy.on = v, label: t('motion.film.finished'), role: toy.role),
    pose: (toy) => toy.on = true,
    acts: [...tap(.05, hold: .16), ...tap(2.2, hold: .08)],
    shots: const [0, .16, .24, .3, .36, .42, .54, .72, 1.1, 2.1, 2.34, 2.42, 2.54, 3],
    size: const Size(250, 230),
    width: 200,
  ),
);

/// Where he stands: the whole fellow, or in a row only his box, with an arm that shows for the slap.
class _Stand {
  const _Stand(this.size, this.x, this.foot, {this.small = false});
  final Size size;
  final double x, foot;
  final bool small;
  static const large = _Stand(Size(190, 178), 88, 172), row = _Stand(Size(116, 116), 58, 108 + 26, small: true);
}

/// A square fellow who ticks himself. Under a finger he winds up; let go, his own arm comes round and slaps the tick on
/// with ink flying, and he throws his fist up. Taken back, he wipes it off in a puff.
class CartoonCheckbox extends StatefulWidget {
  const CartoonCheckbox(this.data, {super.key});
  final CheckData data;
  @override
  State<CartoonCheckbox> createState() => _CartoonCheckboxState();
}

class _CartoonCheckboxState extends State<CartoonCheckbox> with FxControl, Painted {
  static const _wide = 98.0, _over = 60.0;
  final _press = Spring(0, 460, 19), _gaze = Gaze();

  /// Drawings since the change.
  double _k = _over, _seed = 0, _lean = -.06, _big = 1, _wound = 0;
  bool _said = true;
  _Stand _stand = _Stand.row;
  ValueNotifier<bool>? _row;

  CheckData get d => widget.data;
  bool get _on => d.on;
  @override
  FxRole get role => d.role;
  @override
  ArtBook get book => ArtBook.cartoon;
  @override
  List<String> get pictures => const ['box-0', 'box-1', 'check', 'puff', 'knuckle', 'fist', 'shoe'];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final row = d.onChanged == null ? Pressed.of(context) : null;
    if (row == _row) return;
    _row?.removeListener(_pressed);
    _row = row?..addListener(_pressed);
  }

  void _pressed() => _hold(_row!.value);
  void _hold(bool on, [Offset? at]) {
    if (d.dim) return;
    _press.to = on ? 1 : 0;
    at == null || !on ? _gaze.rest() : _look(at);
    wake();
  }

  void _look(Offset at) {
    final s = _scale;
    _gaze.watch(Offset(_stand.x, _stand.foot - 100) * s, at, 60 * s);
  }

  void _hover(Offset? at) {
    if (!lively || d.dim) return;
    at == null ? _gaze.rest() : _look(at);
    wake();
  }

  double get _scale => (box?.width ?? 32) / _stand.size.width;

  @override
  void didUpdateWidget(CartoonCheckbox old) {
    super.didUpdateWidget(old);
    if (old.data.on == _on) return;
    _wound = _press.x;
    _press.to = 0;
    _gaze.rest();
    _seed = rnd(1000);
    _lean = -.06 + rnd(-.07, .07);
    _said = false;
    _k = lively ? 0 : _over;
    _big = lively ? strike() : 1;
    wake();
  }

  @override
  bool move(double dt) {
    if (!lively) _k = _over;
    _press.step(dt);
    _gaze.step(dt);
    _k = min(_over, _k + dt * fps);
    if (!_said && _k >= (_on ? 3 : 1)) {
      _said = true;
      if (lively && art != null) _slap();
    }
    if (_on && _k > 30 && _k - dt * fps <= 30) _gaze.blink();
    return _k < _over || !_press.rests || !_gaze.rests;
  }

  void _slap() {
    if (!_on) return Haptic.tick();
    Haptic.beat();
    final s = _scale, at = Offset(_stand.x, _stand.foot - 75) * s, small = _stand.small;
    shout(at);
    // In a row there is a name to read on one side and other rows above and below.
    if (small && stage.strength != Strength.wild || !freshWord() && _big <= 1) return;
    front.sfx('splat', at + (small ? const Offset(0, -34) : Offset(-92 * s, -92 * s)), or: at + (small ? const Offset(0, 36) : Offset(-60 * s, 100 * s)), size: small ? 58 : 122 * s, rot: -.1, life: .6);
  }

  @override
  void dispose() {
    _row?.removeListener(_pressed);
    super.dispose();
  }

  void _draw(Toon t) {
    final on = _on, k = _k, still = k >= _over, small = _stand.small, press = _press.x, cx = _stand.x, foot = _stand.foot;
    final calm = still ? 0.0 : 1 - span(k, 40, _over), bob = beat(k / fps, .15) * calm, hit = still ? 0.0 : ringing(k - 3, 12) * (on ? 1 : .55);
    final sy = 1 + .03 * bob - .1 * hit - .07 * press, sx = 1 - .01 * bob + .07 * hit + .05 * press, bot = foot - 26, cy = bot - _wide * sy / 2, marked = on ? k >= 3 : k < 3;

    if (!small) {
      t
        ..leg(cx - 22, bot - 14, cx - 30, foot, sag: -4 - 3 * press, dir: -1, w: 38)
        ..leg(cx + 22, bot - 14, cx + 30, foot, sag: 4 + 3 * press, w: 38);
    }
    // The right arm: it winds up beside him, comes across with the tick and ends in the air. In a row it only comes for that.
    final swing = on ? clamp01(k / 3) : 0.0, done = on ? clamp01((k - 5) / 5) : 0.0, wipe = on || still ? 0.0 : (clamp01(1 - k / 6) * sin(k * 1.6)).abs();
    double hx, hy, sag, turn = 0;
    if (on && done > 0) {
      final e = out(done);
      (hx, hy, sag) = (lerp(cx + 24, cx + _wide / 2 + 22, e), lerp(cy + 8, cy - 62 - bob * 4, e) + press * 8, lerp(-30, 12, done));
    } else if (on) {
      final e = out(swing), from = lerp(26, 40, _wound);
      (hx, hy, sag, turn) = (lerp(cx + _wide / 2 + from, cx + 24, e), lerp(cy - 50, cy + 8, e), -30, .6);
    } else if (wipe > .02) {
      (hx, hy, sag, turn) = (cx + _wide / 2 + 4 - wipe * 36, cy + 30 - wipe * 18, 22, -1.6);
    } else {
      final e = clamp01(press) * (still ? 1 : 0);
      (hx, hy, sag, turn) = (lerp(cx + _wide / 2 - 3, cx + _wide / 2 + 34, e), lerp(cy + 32, cy - 44, e) - (press > 1 ? (press - 1) * 30 : 0), lerp(-28, -20, e), lerp(1.3, .5, e));
    }
    final arms = !small || (on && k < 32) || wipe > .02, across = on ? hx < cx + _wide / 2 + 8 : wipe > .02, lx = cx - _wide / 2 + 3, ly = cy + 32, gone = small && on ? inn(span(k, 26, 32)) : 0.0;
    if (gone > 0) (hx, hy) = (lerp(hx, cx + 30, gone), lerp(hy, cy, gone));
    final left = small ? 0.0 : t.reach(cx - _wide / 2 + 16, cy - 8, lx, ly, sag: 28, w: 26, turn: -1.3), right = across || !arms ? 0.0 : t.reach(cx + _wide / 2 - 16, cy - (on ? 4 : 8), hx, hy, sag: sag, w: 27, turn: turn);

    final face = on && k >= 3 ? 'box-1' : 'box-0';
    // Behind his box he pulls it in when there is no room for it.
    if (arms && gone > 0) t.hand('fist', hx, hy, right, w: 27, inward: -1);
    t.place(face, cx, bot, _wide, sx: sx, sy: sy);
    if (face == 'box-0') t.eyes(face, cx, bot, _wide, _gaze, sx: sx, sy: sy);
    if (marked) {
      final s = on ? const [1.4, .9, 1.06, 1.0][min(3, k.floor() - 3)] : 1 - clamp01(k / 3) * .5;
      t.place('check', cx + 4, cy + 12, 84 * s * (small ? 1.12 : 1), rot: _lean);
    }
    if (!small) t.hand('knuckle', lx, ly, left, w: 26);
    if (arms && gone == 0) across ? t.arm('knuckle', cx + _wide / 2 - 1, cy - 4, hx, hy, sag: sag, w: 27, turn: turn, inward: -1) : t.hand(on ? 'fist' : 'knuckle', hx, hy, right, w: 27, inward: -1);

    if (!still && on) {
      final mid = Offset(cx + 4, cy + 10), far = _big;
      t.blots(mid.dx, mid.dy + 2, (k - 3) / 9, n: 7 + (hash(_seed) * 5).floor(), far: 28 * far, seed: _seed);
      if (k >= 3 && k < 9) t.ticks(mid.dx, mid.dy, 8, 62 + k, 66 + (6 + k * 2) * far, lw: small ? 4 : 2.4, seed: _seed + k ~/ 2);
    }
    if (!still && !on) t.burst('puff', cx + 4, cy + 14, (k - 1) / 9, 3, r0: 6, r1: 46, size: 34, a0: -2.6, a1: -.5, seed: _seed);
  }

  @override
  Widget build(BuildContext context) {
    final change = d.onChanged, theme = context.c;
    return LayoutBuilder(builder: (context, room) {
      _stand = change != null && room.maxWidth.isFinite && room.maxWidth >= 130 && room.maxHeight >= 110 ? _Stand.large : _Stand.row;
      final size = _stand.small ? const Size.square(32) : toonSize(room, _stand.size, most: 152);
      final drawn = CustomPaint(size: size, painter: FxPainter((c, size) {
        final art = this.art, s = size.width / _stand.size.width;
        if (art == null) return;
        c
          ..save()
          ..scale(s);
        Toon.draw(c, art, dark: theme.dark, edge: min(3.4, 1.7 / s), draw: _draw);
        // On already and not to be changed here: half gone behind the page.
        if (d.dim) c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTRB(_stand.x - 52, _stand.foot - 127, _stand.x + 52, _stand.foot - 23), const Radius.circular(24)), flat(theme.surface.withValues(alpha: .55)));
        c.restore();
      }, frame));
      if (change == null) return drawn;
      final pressed = MouseRegion(
        onHover: (e) => _hover(e.localPosition),
        onExit: (_) => _hover(null),
        child: Touch(
          onTap: () => change(!d.on), onDown: (at) => _hold(true, at), onCancel: () => _hold(false), onUp: (_) => _hold(false), //
          label: d.label, toggled: d.on, button: false, radius: _stand.small ? 12 : 22,
          child: _stand.small ? Padding(padding: const EdgeInsets.all(8), child: drawn) : drawn,
        ),
      );
      return _stand.small ? pressed : Center(heightFactor: 1, child: pressed);
    });
  }
}

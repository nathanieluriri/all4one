import 'dart:math';

import '../../data/lang.dart';
import '../kit.dart';
import 'paint.dart';

final cartoonToggle = Control(
  Style.cartoon,
  'toggle',
  words: ['kachi'],
  skins: [Skin<ToggleData>(CartoonToggle.new)],
  film: Film(
    (toy) => ToggleData(toy.on, onChanged: (v) => toy.on = v, label: t('motion.film.lamp'), role: toy.role),
    acts: [...tap(.05, hold: .07), ...tap(2.9, hold: .07)],
    shots: const [0, .1, .18, .24, .32, .44, .7, 1.2, 2.8, 3, 3.08, 3.2, 3.6],
    size: const Size(264, 210),
    width: 240,
  ),
);

/// Where everything stands: the original's page of 300 by 210, or the small one that fits into a row.
class _Page {
  const _Page(this.size, {required this.left, required this.right, required this.track, required this.bulb, required this.high, this.small = false});
  final Size size;
  final double left, right, bulb, high;
  final Rect track;
  final bool small;
  static const large = _Page(Size(300, 210), left: 80, right: 220, track: Rect.fromLTWH(38, 102.6, 224, 58.8), bulb: 112, high: 106);
  static const row = _Page(Size(148, 92), left: 40, right: 108, track: Rect.fromLTWH(10, 22, 128, 54), bulb: 43, high: 80, small: true);
}

/// A bulb on a rail. He is pulled across like taffy, lights up and throws his fists in the air; switched off, he slumps
/// back into sleep. On, the rail is full of colour, off it is empty.
class CartoonToggle extends StatefulWidget {
  const CartoonToggle(this.data, {super.key});
  final ToggleData data;
  @override
  State<CartoonToggle> createState() => _CartoonToggleState();
}

class _CartoonToggleState extends State<CartoonToggle> with FxControl, Painted {
  static const _over = 58.0;
  final _press = Spring(0, 700, 24), _gaze = Gaze();

  /// Drawings since the flip, and where he was between the ends when it began.
  double _k = _over, _from = 0, _seed = 0;
  bool _said = true;
  late _Page _page = _Page.row;
  ValueNotifier<bool>? _row;

  bool get _on => widget.data.on;
  @override
  FxRole get role => widget.data.role;
  @override
  ArtBook get book => ArtBook.cartoon;
  @override
  List<String> get pictures => const ['track-0', 'track-1', 'bulb-0', 'bulb-1', 'fist'];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final row = widget.data.onChanged == null ? Pressed.of(context) : null;
    if (row == _row) return;
    _row?.removeListener(_pressed);
    _row = row?..addListener(_pressed);
  }

  /// Awake he looks at the mouse.
  void _look(Offset? at) {
    if (!lively || !_on) return;
    at == null ? _gaze.rest() : _gaze.watch(Offset(_page.right, _page.bulb) * (box!.width / _page.size.width), at);
    wake();
  }

  void _pressed() => _hold(_row!.value);
  void _hold(bool on) {
    _press.to = on ? 1 : 0;
    wake();
  }

  /// How far along the rail he is, 0 off and 1 on.
  double get _along {
    final e = easeInOut(clamp01(_k / 5));
    return lerp(_from, _on ? 1 : 0, e);
  }

  @override
  void didUpdateWidget(CartoonToggle old) {
    super.didUpdateWidget(old);
    if (old.data.on == _on) return;
    final e = easeInOut(clamp01(_k / 5));
    _from = lerp(_from, old.data.on ? 1 : 0, e);
    _seed = rnd(1000);
    _gaze.rest();
    _said = false;
    _k = lively ? 0 : _over;
    if (lively) strike();
    wake();
  }

  @override
  bool move(double dt) {
    if (!lively) _k = _over;
    _press.step(dt);
    _gaze.step(dt);
    final was = _k;
    _k = min(_over, _k + dt * fps);
    if (!_said && _k >= 5) {
      _said = true;
      _land();
    }
    if (_k > 34 && was <= 34 && _on) _gaze.blink();
    return !_press.rests || !_gaze.rests || (_k < _over && was != _k);
  }

  void _land() {
    if (!lively || art == null) return;
    Haptic.beat();
    final s = box!.width / _page.size.width, at = Offset(_on ? _page.right : _page.left, _page.bulb) * s;
    if (_on) shout(at);
    if (_page.small && !_on) return;
    // On the side he came from, where nothing else is.
    final word = Offset(_page.small ? 2 : (_on ? 66 : 234), _page.small ? -8 : 34) * s;
    front.sfx('kachi', word, or: Offset(word.dx, box!.height + 14), size: _page.small ? 46 : 104 * s, rot: (_on ? -.08 : .08) + rnd(-.04, .04), life: .6);
  }

  @override
  void dispose() {
    _row?.removeListener(_pressed);
    super.dispose();
  }

  void _paint(Canvas c, Size size, A4Colors theme, FxColors p) {
    final s = size.width / _page.size.width;
    if (art case final art?) {
      c.save();
      c.scale(s);
      Toon.draw(c, art, dark: theme.dark, edge: min(3.4, 1.7 / s), draw: (t) => _draw(t, theme, p));
      c.restore();
    }
  }

  void _draw(Toon t, A4Colors theme, FxColors p) {
    final page = _page, k = _k, m = clamp01(k / 5), run = sin(pi * m), go = _on ? 1.0 : -1.0, still = k >= _over;
    // Asleep and awake he keeps the beat for a while, and then holds still.
    final calm = still ? 0.0 : 1 - span(k, 40, _over), time = k / fps, x = lerp(page.left, page.right, _along);
    final lit = _on ? m > .55 : m < .45 && k < 5, land = ringing(k - 5, 12) * (still ? 0 : 1), bob = beat(time, _on ? 0 : .5) * (_on ? 1 : .35) * calm;
    final sx = 1 + .55 * run - .1 * land + .06 * _press.x, sy = 1 - .16 * run + .12 * land + .03 * bob - .1 * _press.x;
    final y = page.bulb - bob * (lit ? 5 : 1.5), tilt = (lit ? .14 : -.16) * (page.small ? .7 : 1) - go * .25 * run, u = page.high / 106;
    final f = (time * 6).floor() % 2 * (still ? 0 : 1);

    // The light: a flat disc behind the rail and rays that take turns.
    if (lit) {
      t.over(() => t.c.drawCircle(Offset(x, y - 12 * u), (60 + (still ? 0 : beat(time) * 3)) * u, flat(p.shade.withValues(alpha: theme.dark ? .26 : .5))));
      if (!page.small || !still) t.ticks(x, y - 12 * u, 9, 60 * u, (72 + f * 4) * u, a0: -pi * 1.08 + f * .17, a1: pi * .08 + f * .17, lw: page.small ? 3 : 2.6, seed: _seed + f, color: theme.dark ? p.accent : toonInk);
    }
    _rail(t, theme);

    // Awake he shows his arms. In a row there is no room to leave them up.
    final up = lit ? clamp01((k - 4) / 4) * (page.small ? 1 - span(k, 26, 34) : 1) : 0.0, sh = y + 2;
    if (up > 0) {
      for (final side in const [-1.0, 1.0]) {
        t.arm('fist', x + side * 20 * u, sh, x + side * lerp(36, 58, up) * u, lerp(sh, y - (62 + bob * 4) * u, up), sag: side * 10 * u, w: 27 * u, turn: -side * .2, lw: 6.6 * u);
      }
    }
    t.place(lit ? 'bulb-1' : 'bulb-0', x, y + page.high * .5, page.high * .767, sx: sx, sy: sy, rot: tilt);
    if (lit) t.eyes('bulb-1', x, y + page.high * .5, page.high * .767, _gaze, sx: sx, sy: sy, rot: tilt);
  }

  /// The rail.
  void _rail(Toon t, A4Colors theme) {
    final r = _page.track, on = _along > .5, name = on ? 'track-0' : 'track-1', d = t.art.drawing(name), wide = r.height * d.aspect;
    if (_page.small && t.under) {
      t.c.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(r.height / 2)).inflate(t.edge), flat(Art.cream));
    } else if (_page.small) {
      // Its two ends, without the paint between them.
      for (final (from, to, at) in [(r.left, r.center.dx, r.left), (r.center.dx, r.right, r.right - wide)]) {
        t.c
          ..save()
          ..clipRect(Rect.fromLTRB(from, r.top, to, r.bottom), doAntiAlias: false);
        t
          ..place(name, at, r.center.dy, wide, ax: 0)
          ..c.restore();
      }
    } else {
      t.place(name, r.center.dx, r.center.dy, r.width);
    }
    if (!on) {
      final inner = RRect.fromRectAndRadius(Rect.fromLTRB(r.left + r.height * .125, r.top + r.height * .125, r.right - r.height * .125, r.bottom - r.height * .125), Radius.circular(r.height * .375));
      t.over(() => t.c
        ..drawRRect(inner, flat(theme.dark ? theme.surface2 : theme.surface))
        ..drawRRect(inner, pen(toonInk, r.height * .035)));
    }
    if (_page.small) return;
    t.write(name, on ? 'on' : 'off', Signs.of(on ? 'on' : 'off'), r.center.dx, r.center.dy, r.width, color: on ? (role == FxRole.listen ? toonInk : null) : theme.text2, least: 7);
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data, change = d.onChanged, theme = context.c, p = colors;
    return LayoutBuilder(builder: (context, room) {
      _page = room.maxWidth.isFinite && room.maxWidth >= 160 && change != null ? _Page.large : _Page.row;
      final size = _page.small ? const Size(70, 44) : _page.size * (min(room.maxWidth, 260) / 300);
      final drawn = CustomPaint(size: size, painter: FxPainter((c, s) => _paint(c, s, theme, p), frame));
      if (change == null) return drawn;
      return MouseRegion(
        onHover: (e) => _look(e.localPosition),
        onExit: (_) => _look(null),
        child: Touch(onTap: () => change(!d.on), onDown: (_) => _hold(true), onUp: (_) => _hold(false), onCancel: () => _hold(false), label: d.label, toggled: d.on, button: false, radius: 22, child: drawn),
      );
    });
  }
}

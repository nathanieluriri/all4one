import 'dart:async';
import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

import '../buddy/buddy.dart';
import '../motion/kit.dart';
import 'app.dart';
import 'splash.dart';

/// The mark and the name, in the units of docs/specs/art/logo/logo.py: the mark lies in a square of 108.
abstract final class Mark {
  static final outer = parseSvgPath('M53.6 20.8C57.2 16.6 64 19.1 64 24.7L64 71.5L29.4 71.5C20.4 71.5 15.6 61 21.5 54.2Z');
  static final hole = parseSvgPath('M58 34.6L58 58.4L36.3 58.4C34.6 58.4 33.7 56.4 34.8 55.1L54.9 33.3C56 32.1 58 32.9 58 34.6Z');
  static final bar = parseSvgPath('M29 58.4L83 58.4C86.6 58.4 89.4 61.3 89.4 65C89.4 68.6 86.6 71.5 83 71.5L29 71.5Z');
  static final shade = parseSvgPath('M19.4 65.2L89.4 65.2C89.3 68.7 86.5 71.5 83 71.5L29.4 71.5C24.6 71.5 21 68.7 19.4 65.2Z');
  static final ribbon = parseSvgPath('M57.5 22.8C57.5 20.4 59.5 18.4 61.9 18.4L72.6 18.4C75 18.4 77 20.4 77 22.8L77 88C77 89.6 75.2 90.5 73.9 89.5L67.25 84.2L60.6 89.5C59.3 90.5 57.5 89.6 57.5 88Z');
  static final fold = parseSvgPath('M57.5 58.4L77 58.4L77 65.2L57.5 71.5Z');
  static final all = parseSvgPath('M16.98 72.06Q13.18 72.06 10.3 70.53Q7.41 69 5.8 66.4Q4.18 63.8 4.18 60.53Q4.18 57.16 6.03 54.57Q7.87 51.99 11.53 50.53Q15.18 49.07 20.56 49.07H28.93V55.47H20.63Q17.26 55.47 15.36 56.59Q13.46 57.72 13.46 60.11Q13.46 61.55 14.18 62.55Q14.9 63.55 16.2 64.08Q17.5 64.61 19.16 64.61Q20.67 64.61 22.67 63.94Q24.68 63.27 26.17 61.78Q27.66 60.29 27.66 57.86V53.99L27.03 52.09V47.24Q27.03 46.01 26.68 44.96Q26.33 43.9 25.54 43.09Q24.75 42.29 23.46 41.85Q22.18 41.41 20.35 41.41Q18.56 41.41 16.59 41.79Q14.62 42.18 12.85 42.83Q11.07 43.48 9.8 44.29L6.64 36.77Q8.08 35.92 10.4 35.13Q12.72 34.34 15.62 33.83Q18.52 33.32 21.69 33.32Q26.86 33.32 29.81 34.73Q32.76 36.13 34.15 38.29Q35.54 40.46 35.93 42.81Q36.31 45.17 36.31 47.1V58.84Q36.31 60.99 36.75 62.06Q37.19 63.13 38.49 63.55L39.34 63.84L35.82 72.06L34.7 71.64Q31.6 70.48 30.2 68.92Q28.79 67.35 28.58 65.8L30.41 67H27.31L29.42 66.02Q28.23 68.41 24.8 70.23Q21.37 72.06 16.98 72.06ZM53.1 72.06Q49.94 72.06 47.88 70.71Q45.82 69.36 44.78 67.04Q43.75 64.71 43.75 61.76V17.36H53.45V60.6Q53.45 61.45 53.64 62.17Q53.84 62.89 54.38 63.33Q54.93 63.77 55.98 63.77Q56.51 63.77 56.9 63.68Q57.28 63.59 57.6 63.48V71.32Q56.69 71.64 55.49 71.85Q54.29 72.06 53.1 72.06ZM71.01 72.06Q67.85 72.06 65.79 70.71Q63.73 69.36 62.7 67.04Q61.66 64.71 61.66 61.76V17.36H71.36V60.6Q71.36 61.45 71.56 62.17Q71.75 62.89 72.29 63.33Q72.84 63.77 73.89 63.77Q74.42 63.77 74.81 63.68Q75.19 63.59 75.51 63.48V71.32Q74.6 71.64 73.4 71.85Q72.21 72.06 71.01 72.06Z').shift(const Offset(197.3, 0));
  static final one = parseSvgPath('M176.23 72.06Q170.85 72.06 166.48 69.58Q162.1 67.11 159.52 62.71Q156.93 58.32 156.93 52.59Q156.93 46.86 159.52 42.51Q162.1 38.17 166.48 35.73Q170.85 33.29 176.23 33.29Q181.72 33.29 186.08 35.73Q190.44 38.17 192.98 42.51Q195.53 46.86 195.53 52.59Q195.53 58.32 192.97 62.71Q190.4 67.11 186.04 69.58Q181.68 72.06 176.23 72.06ZM176.23 63.66Q179.08 63.66 181.33 62.27Q183.58 60.88 184.88 58.39Q186.18 55.89 186.18 52.59Q186.18 49.35 184.92 46.91Q183.65 44.46 181.42 43.08Q179.19 41.69 176.27 41.69Q173.42 41.69 171.17 43.04Q168.92 44.39 167.62 46.86Q166.32 49.32 166.32 52.59Q166.32 55.89 167.62 58.39Q168.92 60.88 171.15 62.27Q173.39 63.66 176.23 63.66ZM199.87 71.5V33.81H209.3V38.66H210.91L207.89 42.25Q208.66 39.3 210.6 37.29Q212.53 35.29 215.22 34.27Q217.91 33.25 220.97 33.25Q225.01 33.25 227.81 35.1Q230.6 36.94 232.04 40.04Q233.48 43.13 233.48 46.96V71.5H223.78V49.07Q223.78 45.31 221.94 43.39Q220.09 41.48 216.96 41.48Q214.89 41.48 213.2 42.36Q211.51 43.23 210.54 44.94Q209.58 46.64 209.58 49.14V71.5ZM257.06 72.06Q251.11 72.06 246.72 69.58Q242.33 67.11 239.92 62.73Q237.51 58.35 237.51 52.73Q237.51 46.79 239.99 42.44Q242.47 38.1 246.6 35.71Q250.73 33.32 255.65 33.32Q260.33 33.32 264.21 35.48Q268.1 37.64 270.45 41.56Q272.81 45.48 272.81 50.83Q272.81 52.06 272.67 53.18Q272.52 54.31 272.24 55.82H244.75V49.35H263.88Q263.88 46.93 262.82 45.1Q261.77 43.27 259.92 42.23Q258.08 41.2 255.65 41.2Q252.7 41.2 250.53 42.62Q248.37 44.04 247.19 46.57Q246.02 49.11 246.02 52.45Q246.02 55.93 247.32 58.56Q248.62 61.2 251.04 62.69Q253.47 64.19 256.77 64.19Q258.64 64.19 260.4 63.75Q262.15 63.31 263.67 62.57Q265.18 61.83 266.27 60.95L269.43 68.62Q267.18 70.16 263.96 71.11Q260.75 72.06 257.06 72.06Z').shift(const Offset(-152.75, 0));

  /// Where the mark begins in the name, and how wide the name is.
  static const four = 106.6, wide = 274.39;
  static const mid = Offset(54.4, 54.4), den = Offset(49.5, 51.3), top = Offset(67.25, 18.4);

  static const paper = Color(0xFFFFFFFF), ink = Color(0xFF1E1640), amber = Color(0xFFFFC15C), gold = Color(0xFFF5A524);
  static Color letters(A4Colors c) => c.text;

  static void eyes(Canvas c, Offset look, double open) {
    for (final x in const [45.4, 53.7]) {
      final at = Offset(x, 51.3);
      c.drawOval(Rect.fromCenter(center: at, width: 7.9, height: max(.8, 10.2 * open)), flat(paper));
      if (open <= .25) continue;
      c
        ..drawOval(Rect.fromCenter(center: at + look, width: 4.58, height: 6.32 * open), flat(ink))
        ..drawCircle(at + look + Offset(.95, -1.22 * open), .83, flat(paper));
    }
  }

  static void paint(Canvas c, A4Colors colors, {Offset look = const Offset(.8, .2), double open = 1}) {
    final four = flat(colors.dark ? paper : const Color(0xFF6E48DB));
    c
      ..drawPath(outer, four)
      ..drawPath(hole, flat(ink))
      ..drawPath(bar, four)
      ..drawPath(shade, flat(colors.dark ? const Color(0xFFD9CCFF) : const Color(0xFF5636B8)));
    eyes(c, look, open);
    c
      ..drawPath(ribbon, flat(amber))
      ..drawPath(fold, flat(gold));
  }

  /// In two colours, for the frame of an impact.
  static void cut(Canvas c, Color body, Color hollow) => c
    ..drawPath(outer, flat(body))
    ..drawPath(hole, flat(hollow))
    ..drawPath(bar, flat(body))
    ..drawPath(ribbon, flat(body));
}

/// A place on the screen that the eyes follow, like a file that is dragged over the window. As long as there is one, the
/// logo of the library or the rail lies above everything that its page shows, so that the eyes can be seen.
final nookSees = ValueNotifier<Offset?>(null);

/// True when nobody has touched the app for two minutes. It listens only while a nook is on the screen.
final _quiet = _Quiet();

class _Quiet extends ValueNotifier<bool> {
  _Quiet() : super(false);
  int _nooks = 0;
  Timer? _timer;

  void join(VoidCallback heard) {
    addListener(heard);
    if (_nooks++ > 0) return;
    GestureBinding.instance.pointerRouter.addGlobalRoute(_touched);
    HardwareKeyboard.instance.addHandler(_key);
    _again();
  }

  void leave(VoidCallback heard) {
    removeListener(heard);
    if (--_nooks > 0) return;
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_touched);
    HardwareKeyboard.instance.removeHandler(_key);
    _timer?.cancel();
    value = false;
  }

  void _touched(PointerEvent e) => _again();
  bool _key(KeyEvent e) {
    _again();
    return false;
  }

  void _again() {
    value = false;
    _timer?.cancel();
    _timer = Timer(const Duration(minutes: 2), () => value = true);
  }
}

/// The logo, alive: somebody looks out of it. Every 20 to 60 seconds the eyes blink or find something new to look at, and
/// a tap makes the buddy pop out. In between nothing runs but one timer.
class Nook extends StatefulWidget {
  const Nook({super.key, this.scale = .345, this.word = true, this.home = 0});

  /// Pixels for each unit of the drawing. The letters are 72 units large.
  final double scale;

  /// The whole name, or the mark alone.
  final bool word;

  /// Above 0 the splash may land here. It takes the highest that is on the screen: 1 is the library or the rail, 2 the
  /// first welcome page, 3 the lock.
  final int home;

  static final _homes = <_NookState>{};

  /// Where the mark of the splash has to go in [space], how large it is there, and whether the letters come along.
  static ({Offset at, double scale, bool word})? landing(RenderBox space) {
    final all = [for (final n in _homes) if (n.box != null) n]..sort((a, b) => b.widget.home - a.widget.home);
    if (all.isEmpty) return null;
    final n = all.first, w = n.widget;
    final at = (n.context.findRenderObject()! as RenderBox).localToGlobal(n._origin, ancestor: space);
    return (at: at + Offset(w.word ? Mark.four * w.scale : 0, 0), scale: w.scale, word: w.word);
  }

  @override
  State<Nook> createState() => _NookState();
}

class _NookState extends State<Nook> with FxControl {
  final _lid = Spring(1, 1400, 74), _x = Spring(.8, 420, 34), _y = Spring(.2, 420, 34);
  final _luck = Random();
  Timer? _next;
  bool _away = false, _high = false;
  final _above = OverlayPortalController(debugLabel: 'nook');
  double _out = -9;
  int _pop = 0;

  @override
  FxRole get role => FxRole.read;

  double get _z => widget.scale;
  Size get _size => Size((widget.word ? 266 : 76) * _z, max(76 * _z, 44));
  Offset get _origin => Offset((widget.word ? -4 : -16.4) * _z, (_size.height - 76 * _z) / 2 - 16.4 * _z);
  Offset _at(Offset p) => _origin + (p + Offset(widget.word ? Mark.four : 0, 0)) * _z;

  @override
  void initState() {
    super.initState();
    _quiet.join(_sleep);
    nookSees.addListener(_follow);
    arrival.addListener(_landed);
    if (widget.home > 0) Nook._homes.add(this);
    _away = widget.home > 0 && arrival.playing;
  }

  @override
  void didUpdateWidget(Nook old) {
    super.didUpdateWidget(old);
    widget.home > 0 ? Nook._homes.add(this) : Nook._homes.remove(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    Motion.of(context);
    TickerMode.valuesOf(context);
    _plan();
  }

  @override
  void dispose() {
    Nook._homes.remove(this);
    _next?.cancel();
    arrival.removeListener(_landed);
    nookSees.removeListener(_follow);
    _quiet.leave(_sleep);
    super.dispose();
  }

  void _landed() {
    if (_away == (widget.home > 0 && arrival.playing)) return;
    setState(() => _away = !_away);
    if (_away) return;
    _x.x = _x.to = arrival.look.dx;
    _y.x = _y.to = arrival.look.dy;
  }

  void _plan() {
    _next?.cancel();
    if (!lively || _quiet.value || !TickerMode.valuesOf(context).enabled) return;
    _next = Timer(Duration(milliseconds: 20000 + _luck.nextInt(40000)), _something);
  }

  void _something() {
    final screen = MediaQuery.sizeOf(context), away = _luck.nextBool();
    if (away) _look(Offset(_luck.nextDouble() * screen.width, _luck.nextDouble() * screen.height));
    if (!away || _luck.nextBool()) _blink();
    _plan();
  }

  void _sleep() {
    _lid.to = _quiet.value ? .04 : 1;
    wake();
    _plan();
  }

  void _follow() {
    final p = nookSees.value;
    _lift(p != null && widget.home == 1 && !_away && TickerMode.valuesOf(context).enabled && (ModalRoute.of(context)?.isCurrent ?? false));
    if (p != null) return _look(p);
    _x.to = .8;
    _y.to = .2;
    wake();
  }

  void _lift(bool high) {
    if (high == _high) return;
    setState(() => _high = high);
    high ? _above.show() : _above.hide();
  }

  void _look(Offset p) {
    final o = spot;
    if (o == null) return;
    final way = p - o - _at(Mark.den), far = way / (way.distance + 40);
    _x.to = far.dx * 1.5;
    _y.to = far.dy * 1.9;
    wake();
  }

  void _blink() {
    _lid.to = .04;
    wake();
    after(.09, () {
      _lid.to = _quiet.value ? .04 : 1;
      wake();
    });
  }

  @override
  bool move(double dt) {
    for (final s in [_lid, _x, _y]) {
      s.step(dt);
    }
    return !(_lid.rests && _x.rests && _y.rests);
  }

  Future<void> _tapped() async {
    if (strike() == 0) return;
    Haptic.tick();
    _blink();
    _y.to = -1.9;
    final s = app.settings, kind = speciesOf(s.buddy), at = _at(Mark.den);
    front.ticks(_at(Mark.top) - Offset(8 * _z, 0), n: 4, r: 10, len: 8, dir: -pi / 2, fan: .5);
    if (!s.buddyOn || stage.now - _out < .34 && _pop > 0) return;
    final sheet = buddyShelf.of(kind) ?? await buddyShelf.need(kind), o = spot;
    if (sheet == null || !mounted || o == null) return;
    // On the ribbon, or before the mark where the screen ends right above it.
    final size = 60.0 * max(1, _z), least = size * (kind.flies ? 1.4 : 1.12) - o.dy + stage.safe.top, top = _at(Mark.top), sits = Offset(top.dx, max(top.dy + 4 * _z + (kind.flies ? size * .2 : 0), least)), me = ++_pop;
    _out = stage.now;
    const life = 1.5;
    front.add(life, (c, k, t) {
      if (me != _pop) return;
      final up = clamp01(t / .34), down = clamp01((t - 1.22) / .28), sat = t - .34, air = up < 1 || down > 0, u = down > 0 ? 1 - down : up;
      final high = 4 * u * (1 - u) * size * .14, grown = (down > 0 ? 1 - inn(down) : back(clamp01(t / .26)));
      if (grown < .05) return;
      final wob = air ? 1.0 : 1 - .26 * exp(-sat * 9) * cos(sat * 26), way = Offset.lerp(at, sits, out(u))! - Offset(0, high), at2 = Offset(way.dx, max(way.dy, least * min(1, grown)));
      c
        ..translate(at2.dx, at2.dy)
        ..rotate(air ? (.5 - u) * -.5 : 0)
        ..scale(size * grown * (2 - wob), size * grown * wob);
      sheet.draw(c, air ? 'air' : 'idle', air ? up * .999 : sat / 1.25);
    });
    after(.34, () {
      if (me != _pop) return;
      front.ring(sits + Offset(0, _z), rx: size * .3, ry: size * .08, w: 2.4);
      Haptic.beat();
    });
    after(1.3, () {
      if (me != _pop) return;
      _x.to = .8;
      _y.to = .2;
      wake();
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, letters = flat(Mark.letters(c));
    void draw(Canvas canvas) {
      canvas
        ..translate(_origin.dx, _origin.dy)
        ..scale(_z);
      if (widget.word) {
        canvas
          ..drawPath(Mark.all, letters)
          ..drawPath(Mark.one, letters)
          ..translate(Mark.four, 0);
      }
      Mark.paint(canvas, c, look: Offset(_x.x, _y.x), open: _lid.x);
    }

    return Semantics(
      label: 'one4all',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: _tapped,
        child: RepaintBoundary(
          child: OverlayPortal.overlayChildLayoutBuilder(
            controller: _above,
            overlayLocation: OverlayChildLocation.rootOverlay,
            overlayChildBuilder: (context, info) => Positioned(
              left: 0,
              top: 0,
              child: IgnorePointer(child: Transform(transform: info.childPaintTransform, child: CustomPaint(size: _size, painter: FxPainter((canvas, _) => draw(canvas), frame)))),
            ),
            child: CustomPaint(size: _size, painter: FxPainter((canvas, _) => _away || _high ? null : draw(canvas), frame)),
          ),
        ),
      ),
    );
  }
}

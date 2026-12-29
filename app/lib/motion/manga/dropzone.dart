import 'dart:math';

import 'package:flutter/foundation.dart' show listEquals;

import '../../data/lang.dart';
import '../kit.dart';

final mangaDropzone = Control(
  Style.manga,
  'dropzone',
  words: ['gogo', 'dogon'],
  skins: [Skin<DropData>(MangaDropzone.new)],
  film: Film(
    _files,
    show: (context, toy) => LayoutBuilder(
      builder: (context, size) => SizedBox(
        width: size.maxWidth,
        height: min(size.maxHeight, 236),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => toy.on = true,
          onTapCancel: () => toy.on = false,
          onTapUp: (_) => toy
            ..on = false
            ..count += 2,
          child: Stack(fit: StackFit.expand, children: [
            Center(child: Text(t('motion.film.hold'), style: T.bodyM.copyWith(color: context.c.text3))),
            MangaDropzone(_files(toy)),
          ]),
        ),
      ),
    ),
    acts: [(.05, (f) => f.toy.on = true), (1.2, (f) => f.toy..on = false..count = 2)],
    start: (toy) => toy
      ..count = 0
      ..on = false,
    pose: (toy) => toy.on = true,
    shots: const [0, .1, .18, .4, .9, 1.23, 1.28, 1.34, 1.42, 1.52, 1.7, 2.1, 2.78, 2.84, 3.1],
    size: const Size(380, 380),
    width: 236,
  ),
);

DropData _files(Toy toy) => DropData(over: toy.on, names: [if (toy.count > 0) 'Alice in Wonderland.epub', if (toy.count > 1) 'Dracula.epub'], label: t('motion.film.drop'), onGone: () => toy.count = 0);

/// Lies over the window while files are held above it. The card bends inwards under them and stones begin to float; when
/// they are let go they strike a crater. It names them, and goes by itself.
class MangaDropzone extends StatefulWidget {
  const MangaDropzone(this.data, {super.key});
  final DropData data;
  @override
  State<MangaDropzone> createState() => _MangaDropzoneState();
}

class _MangaDropzoneState extends State<MangaDropzone> with FxControl {
  final _bow = Spring(0, 340, 16), _high = Spring(1, 460, 16), _pop = Spring(1, 320, 13), _tilt = Spring(0, 260, 11), _rx = Spring(0, 280, 13), _ry = Spring(0, 280, 13), _doc = Spring(0, 380, 14), _ok = Spring(0, 420, 13);

  /// How much of it is there. It leaves by shrinking.
  final _here = Spring(0, 420, 19), _veil = Spring(0, 130, 23);
  List<String> _names = const [];
  bool _flash = false, _done = false;
  Path? _cracks;
  double _stones = 0, _held = 0, _said = -9;
  int _go = 0;

  /// Names that were given up, until they are taken away: they must not strike again.
  List<String>? _forgot;

  DropData get d => widget.data;
  @override
  FxRole get role => FxRole.read;

  @override
  void initState() {
    super.initState();
    if (d.over) {
      _here.x = _here.to = _veil.x = _veil.to = 1;
      _bow.x = _bow.to = 13;
    }
  }

  @override
  void didUpdateWidget(MangaDropzone old) {
    super.didUpdateWidget(old);
    if (d.names.isNotEmpty && !listEquals(d.names, _forgot ?? old.data.names)) return _strike();
    if (d.names.isEmpty) _forgot = null;
    if (d.over == old.data.over) return;
    if (d.over) {
      _hover();
    } else if (_names.isEmpty) {
      _leave();
    }
    wake();
  }

  /// The card of the original is 216 by 176. In a window it grows a little, and the rest is only covered.
  Rect _zone(Size s) => Rect.fromCenter(center: s.center(Offset.zero), width: min(s.width - 20, (s.width * .5).clamp(216, 380)), height: min(s.height - 24, (s.height * .42).clamp(176, 300)));
  double _u(Rect z) => (z.width / 216).clamp(.8, 1.45);

  void _hover() {
    _go++;
    // The next files are here before the last ones have gone: those were named, so whoever waits is told now.
    if (_names.isNotEmpty) {
      _forgot = _names;
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? d.onGone?.call() : null);
    }
    _names = const [];
    _done = _flash = false;
    _ok.x = _ok.to = _doc.x = _doc.to = 0;
    _here
      ..x = max(.55, _here.x)
      ..to = 1;
    _veil.to = 1;
    _bow.to = 13;
    _rx.to = 9;
    _stones = _held = 0;
    Haptic.tick();
    if (strike('over') == 0) return;
    // Its box may be as new as the files over it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !d.over) return;
      final z = _zone(box!), c = z.center, u = _u(z);
      front
        ..wob(Offset(z.left - 10, c.dy), dir: -1, r: 12, life: .38)
        ..wob(Offset(z.right + 10, c.dy), r: 12, life: .38);
      for (var i = 0, n = front.some(4); i < n; i++) {
        front.pebble(Offset(c.dx + rnd(-68, 68) * u, z.bottom + 28), size: rnd(7.2, 10.5) * u, vy: -rnd(26, 44), life: rnd(.7, 1.05));
      }
      if (stage.now - _said < 1.1) return;
      _said = stage.now;
      front.sfx('gogo', Offset(z.right - 12, z.top - 22), or: Offset(z.right - 12, z.bottom + 26), size: 84, rot: -.1, life: .42);
    });
  }

  void _leave() {
    _here.to = _veil.to = 0;
    _bow.to = _rx.to = _ry.to = 0;
  }

  void _strike() {
    final go = ++_go;
    _names = d.names;
    if (!lively) {
      _names = const [];
      _leave();
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? d.onGone?.call() : null);
      return wake();
    }
    Haptic.beat();
    _here.x = _here.to = 1;
    _veil.to = 1;
    _done = false;
    _bow
      ..x = -16
      ..to = 0;
    _high.x = .72;
    _pop.x = 1.16;
    _tilt.x = -6.5;
    _rx
      ..x = 22
      ..to = 0;
    _ry.x = -12;
    _doc
      ..x = 1.22
      ..to = 1;
    _ok.x = _ok.to = 0;
    _flash = stage.strength.loud;
    _cracks = _split();
    wake();
    strike('land');
    final z = _zone(box!), c = z.center, u = _u(z), f = front.sized(u), r = rear.sized(u);
    shout(c);
    r
      ..impactRays(c, innerR: 62 * u, outerR: 196 * u, life: .44)
      ..burst(c, r: 146, spikes: 15, life: .42)
      ..yutaponCubes(c, n: 5, speed: 250, size: 15, life: .6, grav: 320, spread: 36 * u, deep: true)
      ..smokePlume(c, ang: pi - .16, startR: 68 * u, len: 118 * u, headR: 26, life: .5);
    f.ring(c, rx: 98, ry: 84, rot: -.22, life: .48, w: 14);
    f
      ..yutaponCubes(c, n: 12, speed: 295, size: 19, life: .62, grav: 310, spread: 40 * u, focal: 195)
      ..smokePlume(c, ang: -.74, startR: 72 * u, len: 138 * u, headR: 34, life: .54)
      ..smokePlume(c, ang: .7, startR: 72 * u, len: 134 * u, headR: 32, life: .52)
      ..sfx('dogon', Offset(c.dx + 4, z.top - 56), or: Offset(c.dx + 4, z.bottom + 56), size: 176, rot: -.09, life: .62);
    after(.12, () {
      _flash = false;
      wake();
    });
    after(.195, () {
      if (go != _go) return;
      _high.x = 1.16;
      _doc.to = 0;
      wake();
      f
        ..wob(Offset(z.left - 12, c.dy), dir: -1)
        ..wob(Offset(z.right + 12, c.dy))
        ..windRibbon(c + Offset(74 * u, -46 * u), len: 108, ang: -.45, curl: -.9, thick: 9.5, life: .42)
        ..donut(Offset(c.dx + 54 * u, z.top - 18), r: 22, v: const Offset(26, -42), life: .62);
      r.windRibbon(c + Offset(-76 * u, 42 * u), len: 102, ang: 2.72, curl: .85, thick: 9, life: .4);
      after(.06, () => f.donut(Offset(c.dx - 56 * u, z.bottom - 4), r: 16, v: const Offset(-28, -20), life: .56));
    });
    after(.34, () {
      if (go != _go) return;
      _done = true;
      _ok.to = 1;
      wake();
      front.kira(z.topRight + const Offset(6, -6), r: 22, life: .95, edge: colors.ink);
      after(.07, () => front.kira(z.topRight + const Offset(-20, -24), r: 11, life: .78, edge: colors.ink));
    });
    // Long enough to read what came.
    after(1.55, () {
      if (go != _go) return;
      _leave();
      wake();
    });
    after(1.9, () {
      if (go != _go) return;
      _names = const [];
      _done = false;
      wake();
      d.onGone?.call();
    });
  }

  /// The ground breaks from the middle to the edges, never twice in the same way.
  Path _split() {
    final path = Path();
    for (var i = 0; i < 9; i++) {
      final a = i / 9 * tau + rnd(-.2, .2);
      var at = polar(a, rnd(26, 40));
      path.moveTo(at.dx, at.dy);
      for (var j = 0, n = 3 + i % 2; j < n; j++) {
        at += polar(a + (j.isOdd ? 1 : -1) * rnd(.35, .75), rnd(18, 32));
        path.lineTo(at.dx, at.dy);
        if (j == 1 && i.isEven) {
          final twig = at + polar(a + rnd(.8, 1.2) * (i % 4 == 0 ? 1 : -1), rnd(12, 22));
          path
            ..lineTo(twig.dx, twig.dy)
            ..moveTo(at.dx, at.dy);
        }
      }
    }
    return path;
  }

  @override
  bool move(double dt) {
    var rests = true;
    for (final s in [_bow, _high, _pop, _tilt, _rx, _ry, _doc, _ok, _here, _veil]) {
      s.step(dt);
      rests &= s.rests;
    }
    if (_here.to == 0 && _here.x <= .02) _here.x = _here.v = 0;
    // Whoever holds still for long gets a still card.
    if (!d.over || !lively || (_held += dt) > 8) return !rests;
    final z = _zone(box ?? const Size(236, 236)), u = _u(z);
    for (_stones += dt * 4.5; _stones >= 1; _stones--) {
      front.pebble(Offset(z.center.dx + rnd(-70, 70) * u, z.bottom + 18), size: rnd(6.4, 9.6) * u, vy: -rnd(26, 46), life: .78);
    }
    return true;
  }

  /// A round box whose sides bend in by [bow], or out.
  Path _box(Rect r, double round, double bow) => Path()
    ..moveTo(r.left + round, r.top)
    ..quadraticBezierTo(r.center.dx, r.top + bow, r.right - round, r.top)
    ..quadraticBezierTo(r.right, r.top, r.right, r.top + round)
    ..quadraticBezierTo(r.right - bow, r.center.dy, r.right, r.bottom - round)
    ..quadraticBezierTo(r.right, r.bottom, r.right - round, r.bottom)
    ..quadraticBezierTo(r.center.dx, r.bottom - bow, r.left + round, r.bottom)
    ..quadraticBezierTo(r.left, r.bottom, r.left, r.bottom - round)
    ..quadraticBezierTo(r.left + bow, r.center.dy, r.left, r.top + round)
    ..quadraticBezierTo(r.left, r.top, r.left + round, r.top)
    ..close();

  void _paintVeil(Canvas c, Size s) {
    final z = _zone(s), k = clamp01(_veil.x);
    // Where it is no larger than the card there is nothing to cover.
    if (k > .01 && (s.width > z.width * 1.25 || s.height > z.height * 1.5)) {
      final a = context.c, reach = s.center(Offset.zero).distance;
      c
        ..save()
        ..clipRect(Offset.zero & s)
        ..drawCircle(z.center, reach * k, flat(Color.alphaBlend(role.box(a).withValues(alpha: .55), a.canvas).withValues(alpha: .9)));
      if (k < .98) c.drawCircle(z.center, reach * k, pen(mangaInk(a, colors), 5));
      c.restore();
    }
    behind(c);
  }

  void _paintCard(Canvas c, Size s) {
    if (_here.x <= .02) return;
    final a = context.c, p = colors, r = Offset.zero & s, bow = _bow.x * (s.width / 216), ink = mangaInk(a, p), line = _flash ? p.fill : ink;
    final path = _box(r, 18, bow), page = _flash ? (a.dark ? p.fill : p.ink) : (a.dark ? a.surface3 : a.surface);
    c
      ..drawPath(path.shift(const Offset(5, 6)), flat(a.dark ? p.deep : p.shade))
      ..drawPath(path, flat(page))
      ..drawPath(path, pen(_flash ? p.ink : ink, 3));
    if (_done || _ok.x > .02) return;
    if (_cracks case final cracks? when _names.isNotEmpty) {
      c
        ..save()
        ..clipPath(path)
        ..translate(r.center.dx, r.center.dy)
        ..scale(s.width / 216)
        ..drawPath(cracks, pen(_flash ? (a.dark ? p.ink : p.fill) : (a.dark ? p.shade : p.line), 2.6, round: false))
        ..restore();
    }
    final dash = pen(_flash ? (a.dark ? p.ink : p.fill) : (d.over ? role.main(a) : line), 2.4);
    for (final m in _box(r.deflate(9), 13, bow * .92).computeMetrics()) {
      final n = (m.length / 12.5).round(), step = m.length / n, slide = d.over && lively ? stage.now * 22 % step : 0.0;
      for (var i = 0; i < n; i++) {
        final from = i * step + slide;
        c.drawPath(m.extractPath(from, min(m.length, from + step * .56)), dash);
      }
    }
  }

  /// The file that strikes: a sheet with a folded corner.
  void _paintDoc(Canvas c, Size s) {
    final k = _doc.x;
    if (k < .04) return;
    final p = colors;
    c
      ..translate(s.width / 2, s.height / 2)
      ..rotate((-14 + _tilt.x * .6) * pi / 180)
      ..scale(k);
    for (final (i, turn) in [if (_names.length > 1) .3, 0.0].indexed) {
      c
        ..save()
        ..rotate(turn);
      final page = poly(const [Offset(-37, -46), Offset(18, -46), Offset(37, -27), Offset(37, 46), Offset(-37, 46)]);
      c
        ..drawPath(page.shift(const Offset(5, 6)), flat(p.deep))
        ..drawPath(page, flat(i == 0 && turn != 0 ? p.shade : p.fill))
        ..drawPath(page, pen(p.ink, 3))
        ..drawPath(poly(const [Offset(18, -46), Offset(18, -27), Offset(37, -27)]), flat(p.shade))
        ..drawPath(poly(const [Offset(18, -46), Offset(18, -27), Offset(37, -27)]), pen(p.ink, 2.4));
      for (final (y, w) in const [(-14.0, 44.0), (-1.0, 50.0), (12.0, 46.0), (25.0, 30.0)]) {
        c.drawLine(Offset(-25, y), Offset(-25 + w, y), pen(p.deep, 3.4));
      }
      c.restore();
    }
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: CustomPaint(
          painter: FxPainter(_paintVeil, frame),
          child: LayoutBuilder(builder: (context, size) {
            final c = context.c, z = _zone(size.biggest);
            return Center(
              child: ListenableBuilder(
                listenable: frame,
                builder: (context, _) {
                  if (_here.x <= .02) return const SizedBox();
                  final tone = _flash ? (c.dark ? colors.ink : colors.fill) : c.text;
                  return Transform(
                    transform: Matrix4.identity()
                      ..setEntry(3, 2, 1 / 560)
                      ..rotateX(_rx.x * pi / 180)
                      ..rotateY(_ry.x * pi / 180)
                      ..rotateZ(_tilt.x * pi / 180)
                      ..scaleByDouble((1 + (1 - _high.x) * .28) * _pop.x * _here.x, _high.x * _pop.x * _here.x, 1, 1),
                    alignment: Alignment.center,
                    child: CustomPaint(
                      painter: FxPainter(_paintCard, frame),
                      foregroundPainter: FxPainter(_paintDoc, frame),
                      child: SizedBox(
                        width: z.width,
                        height: z.height,
                        child: Padding(
                          padding: const EdgeInsets.all(22),
                          child: Center(child: Semantics(liveRegion: true, child: _names.isEmpty ? _ask(c, tone) : (_done ? _came(c) : const SizedBox()))),
                        ),
                      ),
                    ),
                  );
                },
              ),
            );
          }),
        ),
      );

  Widget _ask(A4Colors c, Color tone) => FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          A4Icon(A4Icons.arrowDownToLine, size: 30, color: role.main(c)),
          const SizedBox(height: 10),
          SizedBox(width: 176, child: Text(d.label, textAlign: TextAlign.center, maxLines: 4, overflow: TextOverflow.ellipsis, style: T.titleM.copyWith(color: tone, fontWeight: FontWeight.w700))),
        ]),
      );

  Widget _came(A4Colors c) => FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Transform.scale(scale: max(0, _ok.x), child: CustomPaint(size: const Size(34, 26), painter: _Tick(role.main(c)))),
          const SizedBox(height: 10),
          for (final n in _names.take(_names.length > 3 ? 2 : 3)) SizedBox(width: 184, child: Text(n, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.titleS.copyWith(color: c.text, fontWeight: FontWeight.w700, letterSpacing: 0))),
          if (_names.length > 3) Text('+${_names.length - 2}', style: T.titleS.copyWith(color: c.text2)),
        ]),
      );
}

class _Tick extends CustomPainter {
  _Tick(this.tone);
  final Color tone;
  @override
  void paint(Canvas c, Size s) => c.drawPath(
      Path()
        ..moveTo(4, 13.5)
        ..lineTo(12.5, 22)
        ..lineTo(30, 4),
      pen(tone, 5));
  @override
  bool shouldRepaint(_Tick old) => old.tone != tone;
}

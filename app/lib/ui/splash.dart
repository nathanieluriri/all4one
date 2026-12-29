import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../buddy/buddy.dart';
import '../data/lang.dart';
import '../data/settings.dart';
import '../motion/kit.dart';
import '../platform/start.dart';
import 'about_screen.dart' show appVersion;
import 'nook.dart';

/// What is shown when the app opens. [fade] only lets go of the picture that the system showed.
enum Opening {
  full,
  short,
  fade,
  none;

  bool get film => this == full || this == short;
}

/// [plain] is false when a file, a notification or a media button opened the app.
Opening openingOf(Settings s, {required bool plain, required bool still, bool? phone}) {
  if (!plain) return Opening.none;
  if (s.splash == 'off') return phone ?? Platform.isAndroid ? Opening.fade : Opening.none;
  if (still) return Opening.fade;
  return s.splash == 'full' || s.raw('lastVersion') != appVersion ? Opening.full : Opening.short;
}

/// The language of "Boom!".
String splashLang(Settings s) => switch (s.soundWords ?? s.lang) { final l when Words.codes.contains(l) => l, _ => 'en' };

const welcomeHome = {
  'en': 'Welcome home',
  'pcm': 'You don reach house',
  'yo': 'Ẹ káàbọ̀ sílé',
  'ig': 'Nnọọ n\'ụlọ',
  'ha': 'Barka da zuwa gida',
  'sw': 'Karibu nyumbani',
  'fr': 'Bienvenue chez toi',
  'es': 'Ya estás en casa',
  'pt': 'Você está em casa',
  'de': 'Willkommen zu Hause',
  'id': 'Selamat datang di rumah',
  'ja': 'おかえりなさい',
};

/// Tells what lies under the film how far that is.
class Arrival extends ChangeNotifier {
  /// From 0, when the name sets off for its place, to 1. Stays 1 when nothing plays.
  double home = 1;

  /// Nothing under the film can be seen yet, so it needn't be painted.
  bool covered = false;

  /// Where the eyes looked last.
  Offset look = const Offset(.8, .2);
  bool get playing => home < 1;

  void begin() {
    home = 0;
    covered = true;
  }

  void _at(double home, bool covered) {
    if (home == this.home && covered == this.covered) return;
    this
      ..home = home
      ..covered = covered;
    notifyListeners();
  }

  /// Ends a film at once: something else has to be seen now.
  void end() => _at(1, false);
}

final arrival = Arrival();

/// Comes up from below when the film ends. Pieces with a longer [wait], up to .24, come later.
class Rise extends SingleChildRenderObjectWidget {
  const Rise({super.key, this.wait = 0, this.far = 160, required super.child});
  final double wait, far;

  @override
  RenderObject createRenderObject(BuildContext context) => _Rising()
    ..wait = wait
    ..far = far;
  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) => (renderObject as _Rising)
    ..wait = wait
    ..far = far;
}

class _Rising extends RenderProxyBox {
  double wait = 0, far = 0;
  bool _on = false;

  void _moved() {
    if (_on != arrival.playing) {
      _on = arrival.playing;
      markNeedsCompositingBitsUpdate();
    }
    markNeedsPaint();
  }

  @override
  bool get alwaysNeedsCompositing => _on;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _on = arrival.playing;
    arrival.addListener(_moved);
  }

  @override
  void detach() {
    arrival.removeListener(_moved);
    super.detach();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!_on) {
      layer = null;
      return super.paint(context, offset);
    }
    final d = clamp01((arrival.home - .26 - wait) / .5);
    if (d == 0) return;
    final e = 1 + 2.2 * pow(d - 1, 3) + 1.2 * (d - 1) * (d - 1);
    layer = context.pushOpacity(offset + Offset(0, (1 - e) * far), (clamp01(d * 3) * 255).round(), super.paint, oldLayer: layer as OpacityLayer?);
  }
}

/// Leaves out the app while the film covers all of it.
class Curtain extends SingleChildRenderObjectWidget {
  const Curtain({super.key, required super.child});
  @override
  RenderObject createRenderObject(BuildContext context) => _Curtain();
}

class _Curtain extends RenderProxyBox {
  bool _down = false;

  void _moved() {
    if (_down == arrival.covered) return;
    _down = arrival.covered;
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _down = arrival.covered;
    arrival.addListener(_moved);
  }

  @override
  void detach() {
    arrival.removeListener(_moved);
    super.detach();
  }

  @override
  void paint(PaintingContext context, Offset offset) => _down ? null : super.paint(context, offset);
}

/// Everything at the size of the film, whatever strength the reader likes.
class _Fx extends Fx {
  const _Fx(super.layer, super.p);
  @override
  double get scale => 1;
  @override
  int some(int n) => stage.half ? n ~/ 2 : n;
}

double _io(double t) => t < .5 ? 4 * inn(t) : 1 - pow(-2 * t + 2, 3) / 2;

/// The two films of docs/specs/art/splash, moment by moment. Its clock is [step], and it draws everything itself.
class SplashFilm {
  SplashFilm({required this.short, required this.colors, this.buddy, this.lang = 'en', this.window = 0, this.dusk = false}) : _fx = _Fx(_sheet, FxRole.read.colors(colors));
  final bool short;
  final A4Colors colors;
  final Species? buddy;
  final String lang;

  /// The height in which the system centred its own splash, or 0 when it had none.
  final double window;

  /// The system's splash was the dark one on a light page, so the film begins in its colours.
  final bool dusk;

  static final Sheet _sheet = Sheet.own();
  final _Fx _fx;

  /// The lines of a control have to show beside a button. A whole screen of them is quieter.
  late final _dim = switch (_fx.p) {
    final p when p.night => _Fx(_sheet, FxColors(p.fill, p.shade, p.line, p.ink, p.accent, p.ink, p.word, p.edge, night: true)),
    final p => _Fx(_sheet, FxColors(p.fill, p.shade, p.deep, p.shade, p.accent, p.deep, p.word, p.edge)),
  };
  Size size = Size.zero;

  /// Points for each unit of the film, which was made for a window of 390 by 844: it is that much larger on a wide one,
  /// and smaller where the word above the mark would not find its place.
  double get _k => min(size.width / 390, size.height * .46 / 288).clamp(.45, 1.7);

  /// Finds where the name goes. Asked again for each frame, as the window may change.
  ({Offset at, double scale, bool word})? Function()? landing;

  /// The first frame, and that of the system: the mark at 2.2 pixels for each unit, asleep.
  static const start = 2.2;
  static const _hit = .62, _lands = .40, _flight = .5;

  double t = 0, home = 0;
  bool _skipped = false;
  bool get over => home >= 1;

  /// When the page below can be painted, a little ahead of being seen.
  bool get opens => home > 0 || t > (short ? .5 : 1.6);

  final _done = <String>{};
  final _sy = Spring(1, 520, 15), _sx = Spring(1, 520, 15), _zoom = Spring(start, 260, 24), _letters = Spring(0, 300, 20), _aside = Spring(0, 300, 21), _lift = Spring(0, 340, 20);
  double _flash = 0, _pop = -1, _sat = -1;
  Offset _buddy = Offset.zero;

  /// The first picture is that of the system, whose mark is as large on every screen.
  void _fit() {
    if (t == 0 && window > 0 && !size.isEmpty) _zoom.x = _zoom.to = start / _k;
  }

  double get cx => size.width / 2;

  /// The system centres its picture, the film lies a little higher. The leap takes it there.
  double get cy {
    final up = size.height * .46, from = short ? .22 : .42, long = short ? .14 : .2;
    return window == 0 ? up : lerp(window / 2, up, out(span(t, from, from + long)));
  }

  Offset get _middle => Offset(cx, size.height * .46);

  void _once(String name, double at, VoidCallback run) {
    if (t >= at && _done.add(name)) run();
  }

  void step(double dt) {
    for (var left = dt; left > 1e-6; left -= 1 / 60) {
      _step(min(left, 1 / 60));
    }
  }

  void _step(double dt) {
    if (t == 0) {
      _sheet.clear();
      _fit();
    }
    t += dt;
    if (!_skipped) short ? _everyDay() : _first();
    if (home > 0) home = min(1, home + dt / (_skipped ? .28 : _flight));
    _flash = max(0, _flash - dt);
    for (final s in [_sy, _sx, _zoom, _letters, _aside, _lift]) {
      s.step(dt);
    }
    if (_pop >= 0) {
      _pop += dt;
      if (_pop >= _lands && _sat < 0) {
        _sat = 0;
        final at = Offset(0, (cy - _middle.dy) / _k) + _buddy + Offset(0, buddy!.flies ? -12 : 8);
        _fx
          ..ring(at, rx: 30, ry: 8)
          ..puff(at - const Offset(18, 0), size: 8, n: 3)
          ..puff(at + const Offset(20, 0), size: 8, n: 3);
      }
      if (_sat >= 0) _sat += dt;
    }
    _sheet.step(dt);
  }

  void _everyDay() {
    _once('crouch', .10, () => _press(.80, 1.12));
    _once('zip', .22, () {
      _press(1, 1);
      _sy.v = 4;
      _zip();
    });
    _once('pop', .26, _hop);
    _once('brake', .40, () {
      _brake();
      _fx.kira(const Offset(46, -44), r: 18);
    });
    _once('home', .74, _leave);
  }

  void _first() {
    const m = Offset.zero;
    final low = (cy - _middle.dy) / _k;
    _once('crouch', .26, () {
      _press(.74, 1.16);
      _zoom.to = start;
      _dim.focusLines(Offset(0, low), rx: 150, ry: 150, outer: max(560, size.longestSide * .7 / _k), n: 44, life: .4);
    });
    _once('leap', .42, () {
      final from = Offset(0, low + 72);
      _press(1, 1);
      _sy.v = 5;
      _lift.to = -46;
      _fx
        ..brakeDust(from - const Offset(30, 0), dir: -1, size: .8)
        ..brakeDust(from + const Offset(30, 0), size: .8);
    });
    _once('hit', _hit, () {
      Haptic.beat();
      _lift
        ..to = 0
        ..v = 900;
      _sy.x = .70;
      _sx.x = 1.22;
      _flash = .085;
      (colors.dark ? _dim : _fx).impactRays(m, innerR: 86, outerR: 300, life: .5);
      _fx
        ..impactFlash(m, r: 150)
        ..burst(m, r: 118, spikes: 19, life: .42)
        ..yutaponCubes(m, n: 16, speed: 420, size: 20);
      _boom();
      for (final (x, y) in const [(-1.0, -.4), (1.0, -.4), (-1.0, .6), (1.0, .6)]) {
        _fx.puff(m + Offset(x * 100, y * 90), size: 24, v: Offset(x * 60, -14), life: .9);
      }
    });
    _once('pop', .80, () {
      _hop();
      _fx.ticks(m - const Offset(14, 20), n: 5, r: 34, len: 16, dir: -1.6, fan: .4);
    });
    _once('zip', 1.08, _zip);
    _once('brake', 1.26, _brake);
    _once('kira', 1.46, () => _fx
      ..kira(m + const Offset(46, -44), r: 20)
      ..kira(m + const Offset(-120, -22), r: 12));
    _once('home', 2.02, _leave);
  }

  /// The word stands free above the mark, and keeps inside the screen.
  void _boom() {
    final word = Words.of('don', lang), k = _k;
    if (word == null) return;
    final lean = -.12 + rnd(-.035, .035);
    final (wide, mid) = word.fit(270 * k, _middle + const Offset(6, -190) * k, lean);
    final from = (mid - _middle) / k;
    word.warm(wide, _fx.p);
    _sheet.say(.78, (c, q, t) {
      final s = Word.pop.x(t) * fall(q, .85);
      if (s < .01) return;
      c
        ..translate(from.dx + sin(t * 31) * .8, from.dy + cos(t * 27) * .8)
        ..rotate(lean + sin(t * 6) * .03)
        ..scale(1 / k);
      word.paint(c, wide, s, _fx.p);
    });
  }

  void _press(double y, double x) {
    _sy.to = y;
    _sx.to = x;
  }

  void _hop() => _pop = buddy == null ? -1 : 0;

  /// The letters shoot out of the mark.
  void _zip() {
    _spread();
    for (final way in const [-1.0, 1.0]) {
      _fx.smearTrail(Offset(way * 97, 10), const Size(70, 44), dir: way, tail: 150, travel: 70);
    }
  }

  void _spread() {
    _zoom.to = 1.28;
    _aside.to = 1;
    _letters.to = 1;
  }

  void _brake() => _fx
    ..brakeDust(const Offset(-150, 38), dir: -1, size: .7)
    ..brakeDust(const Offset(158, 38), size: .7);

  double _from = 1;
  void _leave() {
    home = 1e-6;
    _from = _zoom.x;
  }

  /// A tap: the name sets off for its place now.
  void skip() {
    if (home > 0) return;
    _skipped = true;
    _sheet.clear();
    _flash = 0;
    _press(1, 1);
    _lift.to = 0;
    if (_letters.to == 0) _letters.x = .3;
    _spread();
    _leave();
  }

  // ---------------------------------------------------------------- what the eyes do

  double get _open {
    if (_skipped) return 1;
    if (short) return t < .06 ? .05 + t * 4 : 1;
    if (t < .10) return clamp01(.05 + t * 9);
    if (t > .26 && t < .42) return .45;
    return t > .98 && t < 1.08 || t > 1.74 && t < 1.83 ? .12 : 1;
  }

  Offset get look {
    final (x, y) = _skipped || short
        ? (t < .1 ? (-1.2, .1) : (.9, -1.2))
        : t < .12
            ? (.8, .2)
            : t < .26
                ? (-1.5, .1)
                : t < .42
                    ? (0.0, 1.2)
                    : t < _hit
                        ? (.2, -1.7)
                        : t < 1
                            ? (.9, -1.9)
                            : t < 1.5
                                ? (.8, .2)
                                : (-1.2, .4);
    return Offset(x, y);
  }

  // ---------------------------------------------------------------- drawing

  /// A picture of the first frame alone.
  void still(Canvas c, Size s) {
    size = s;
    final colors = dusk ? A4Colors.night : this.colors;
    c
      ..drawColor(colors.canvas, BlendMode.src)
      ..translate(cx, window == 0 ? s.height * .46 : window / 2)
      ..scale(start)
      ..translate(-Mark.mid.dx, -Mark.mid.dy);
    Mark.paint(c, colors, open: .05);
  }

  void paint(Canvas c, Size s) {
    size = s;
    _fit();
    final flash = _flash > 0, h = _io(home), night = colors.dark, to = home > 0 ? landing?.call() : null;
    // The bright frame of an impact, which is the dark one on a light page.
    final light = night ? _fx.p.fill : Mark.ink, body = night ? Mark.ink : _fx.p.fill;
    c.drawRect(Offset.zero & s, flat(flash ? light : colors.canvas.withValues(alpha: 1 - clamp01((home - .22) / .28))));
    if (!short && t > .30 && t < _hit && home == 0) _flyIn(c);

    final own = _zoom.x * _k, z = lerp(own, to?.scale ?? own, h), aside = home > 0 ? 1.0 : clamp01(_aside.x);
    final letters = to?.word == false ? _letters.x * (1 - out(clamp01(home * 1.6))) : _letters.x;
    // The corner of the square in which the mark lies.
    final stands = Offset(lerp(cx - Mark.mid.dx * own, cx - Mark.wide * own / 2 + Mark.four * own, aside), cy - Mark.mid.dy * own + _lift.x * _k);
    final at = to == null ? stands : Offset.lerp(stands, to.at, h)!;

    // What is still in the air goes along with the name.
    c.save();
    if (home > 0 && to != null) {
      final k = z / _from, mid = at + Offset((Mark.wide / 2 - Mark.four) * z, Mark.mid.dy * z);
      c
        ..translate(mid.dx, mid.dy)
        ..scale(k * (1 - h * .4));
    } else {
      c
        ..translate(_middle.dx, _middle.dy)
        ..scale(_k);
    }
    if (home < .9) _sheet.paint(c);
    c.restore();

    // The letters spread from the middle of the name, while the mark is still on its way to its place in it.
    if (letters > .02 && !flash) _word(c, at, lerp(cx - Mark.wide * z / 2, at.dx - Mark.four * z, home > 0 ? 1 : aside), z, min(1.06, letters), s);
    c
      ..save()
      ..translate(at.dx + Mark.mid.dx * z, at.dy + 89 * z)
      ..scale(_sx.x, _sy.x)
      ..scale(z)
      ..translate(-Mark.mid.dx, -89);
    flash ? Mark.cut(c, body, light) : Mark.paint(c, colors, look: look, open: _open);
    c.restore();
    if (_pop >= 0 && home < .55) _sitter(c, at, z);
    if (!short && t > 1.5 && home < .3 && !_skipped) _welcome(c);
    if (dusk && t < .1) _dusk(c, at, z);
  }

  /// The night of the system's splash goes, and the page is light.
  void _dusk(Canvas c, Offset at, double z) {
    c
      ..saveLayer(Offset.zero & size, Paint()..color = Color.fromRGBO(0, 0, 0, 1 - t / .1))
      ..drawColor(A4Colors.night.canvas, BlendMode.src)
      ..translate(at.dx, at.dy)
      ..scale(z);
    Mark.paint(c, A4Colors.night, look: look, open: _open);
    c.restore();
  }

  void _word(Canvas c, Offset at, double left, double z, double l, Size s) {
    final ink = flat(Mark.letters(colors));
    for (final (path, clip, by) in [(Mark.all, Rect.fromLTRB(0, 0, at.dx + 34 * z, s.height), 88), (Mark.one, Rect.fromLTRB(at.dx + 66 * z, 0, s.width, s.height), -96)]) {
      c
        ..save()
        ..clipRect(clip)
        ..translate(left + (1 - l) * by * z, at.dy)
        ..scale(z);
      // Keeps it readable while it crosses the covers.
      if (home > 0) c.drawPath(path, pen(colors.canvas, 16 * (1 - _io(home))));
      c
        ..drawPath(path, ink)
        ..restore();
    }
  }

  /// The buddy jumps out of the nook and lands on the bookmark.
  void _sitter(Canvas c, Offset at, double z) {
    final sheet = buddyShelf.of(buddy!);
    if (sheet == null) return;
    final k = clamp01(_pop / _lands), land = _sat >= 0, seat = at + Offset(Mark.top.dx * z, Mark.top.dy * z + (buddy!.flies ? 18 : -2) * _k) - Offset(cx, cy);
    final fell = clamp01((k - .5) / .5), high = lerp(-6, -104, out(clamp01(k / .55)));
    final sits = seat / _k;
    _buddy = land ? sits : Offset(lerp(-14, sits.dx, k * k), lerp(high, sits.dy, fell * fell));
    final squash = land ? 1 - .28 * exp(-_sat * 9) * cos(_sat * 26) : 1.12, grown = 100 * _k * lerp(.5, 1, clamp01(k * 2)) * (1 - home * 1.8);
    c
      ..save()
      ..translate(cx + _buddy.dx * _k, cy + _buddy.dy * _k)
      ..rotate(land ? 0 : (k - .5) * .7)
      ..scale(grown * (2 - squash), grown * squash);
    final kind = !land ? 'air' : _sat > .9 ? 'listen' : 'idle';
    sheet.draw(c, kind, land ? _sat * 16 / sheet.count(kind) : _pop * 22 / sheet.count('air'));
    c.restore();
  }

  late final _text = TextPainter(
    text: TextSpan(text: welcomeHome[Lang.code], style: T.titleM.copyWith(fontSize: 19, fontWeight: FontWeight.w500, color: colors.text2)),
    textDirection: TextDirection.ltr,
  )..layout();

  void _welcome(Canvas c) {
    final k = clamp01((t - 1.5) / .25), seen = k * (1 - home / .3);
    final at = Offset(cx - _text.width / 2, size.height * .46 + 82 * _k + (1 - out(k)) * 14);
    if (seen >= 1) return _text.paint(c, at);
    c.saveLayer((at & _text.size).inflate(4), Paint()..color = Color.fromRGBO(0, 0, 0, seen));
    _text.paint(c, at);
    c.restore();
  }

  // ---------------------------------------------------------------- the four things that become one

  void _flyIn(Canvas c) {
    final w = size.width, h = size.height, m = Offset(cx, cy);
    for (final (i, (draw, x, y, turn)) in [(_book, -.62, -.40, -.7), (_comic, .62, -.36, .6), (_pdf, -.62, .42, .8), (_sound, .62, .44, -.6)].indexed) {
      final q = clamp01((t - .30 - i * .018) / (_hit - .30 - i * .018)), e = inn(q) * .72 + q * .28, from = Offset(w * x, h * y), way = (-from).direction, speed = .35 + q * 1.1;
      c
        ..save()
        ..translate(m.dx + from.dx * (1 - e), m.dy + from.dy * (1 - e))
        ..scale(_k)
        ..rotate(way);
      final tail = flat(draw == _sound ? const Color(0xFFC47F17) : const Color(0xFF6E48DB));
      for (final o in const [-20.0, -6.0, 9.0, 22.0]) {
        c.drawPath(poly([Offset(-20, o - 3), Offset(-20 - 150 * speed * (1 - .3 * o.abs() / 22), o), Offset(-20, o + 3)]), tail);
      }
      c
        ..scale(1 + .55 * q, 1 - .22 * q)
        ..rotate(turn * (1 - q) - way)
        ..scale(1.25 - .35 * q);
      draw(c);
      c.restore();
    }
  }

  static const _lilac = Color(0xFFD9CCFF), _violet = Color(0xFFA98BFF);

  /// White paper on a white page needs its line.
  void _sheetOf(Canvas c, Path path, [Color color = Mark.paper]) {
    if (!colors.dark) c.drawPath(path, pen(Mark.ink, 5));
    c.drawPath(path, flat(color));
  }

  void _book(Canvas c) {
    _sheetOf(c, _pages);
    c.drawPath(_edge, flat(_lilac));
  }

  static final _pages = parseSvgPath('M0 16Q-12 8 -26 11L-26 -14Q-12 -17 0 -9Q12 -17 26 -14L26 11Q12 8 0 16Z');
  static final _edge = parseSvgPath('M0 16Q-12 8 -26 11L-26 5Q-12 2 0 10Q12 2 26 5L26 11Q12 8 0 16Z');
  static RRect _box(double x, double y, double w, double h, double r) => RRect.fromLTRBR(x, y, x + w, y + h, Radius.circular(r));

  void _comic(Canvas c) {
    _sheetOf(c, Path()..addRRect(_box(-22, -26, 44, 52, 5)), _violet);
    for (final (x, y, w, h) in const [(-17.0, -21.0, 34.0, 18.0), (-17.0, 1.0, 15.0, 20.0), (2.0, 1.0, 15.0, 20.0)]) {
      c.drawRRect(_box(x, y, w, h, 2.5), flat(Mark.paper));
    }
    c
      ..drawCircle(const Offset(-6, -12), 5, flat(Mark.ink))
      ..drawCircle(const Offset(3, -12), 5, flat(Mark.ink));
  }

  void _pdf(Canvas c) {
    _sheetOf(c, poly(const [Offset(-19, -26), Offset(8, -26), Offset(20, -14), Offset(20, 26), Offset(-19, 26)]));
    c.drawPath(poly(const [Offset(8, -26), Offset(8, -14), Offset(20, -14)]), flat(_violet));
    for (final (y, w) in const [(-4.0, 25.0), (5.0, 25.0), (14.0, 16.0)]) {
      c.drawRect(Rect.fromLTWH(-12, y, w, 4), flat(_lilac));
    }
  }

  void _sound(Canvas c) {
    final band = Path()..addArc(Rect.fromCircle(center: const Offset(0, 3), radius: 20), pi, pi), cups = Path();
    for (final x in const [-27.0, 13.0]) {
      cups.addRRect(_box(x, 1, 14, 23, 6));
    }
    if (!colors.dark) c.drawPath(band, pen(Mark.ink, 12));
    _sheetOf(c, cups, Mark.amber);
    c.drawPath(band, pen(Mark.amber, 7));
    for (final x in const [-27.0, 13.0]) {
      c.drawRRect(_box(x, 14, 14, 10, 5), flat(Mark.gold));
    }
  }
}

/// Lies over the app while it opens. The app is built and used below it all the while.
class Splash extends StatefulWidget {
  const Splash(this.opening, {super.key, this.window = 0, this.dusk = false, this.hold = const [], this.held, required this.settings, required this.onEnd});
  final Opening opening;

  /// See [SplashFilm.window], in pixels.
  final int window;

  /// See [SplashFilm.dusk].
  final bool dusk;

  /// Stands still at each of these moments until its picture is taken, and stays at the last one.
  final List<double> hold;
  final Future<void> Function(double at)? held;
  final Settings settings;
  final VoidCallback onEnd;

  @override
  State<Splash> createState() => SplashState();
}

@visibleForTesting
class SplashState extends State<Splash> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final _frame = FxFrame();
  late final _ticker = createTicker(_tick);
  late SplashFilm film;
  A4Colors? _colors;
  late bool _fade = !widget.opening.film;
  Duration _last = Duration.zero;
  double _gone = 0;
  bool _ended = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    FocusManager.instance.addEarlyKeyEventHandler(_key);
    arrival.addListener(_heard);
    unawaited(_begin());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final c = context.c, s = widget.settings;
    if (c == _colors) return;
    _colors = c;
    film = SplashFilm(
      short: widget.opening != Opening.full,
      colors: c,
      buddy: s.buddyOn ? speciesOf(s.buddy) : null,
      lang: splashLang(s),
      window: widget.window / MediaQuery.devicePixelRatioOf(context),
      dusk: widget.dusk && !c.dark,
    )..landing = () {
        final box = context.findRenderObject();
        return box is RenderBox && box.hasSize ? Nook.landing(box) : null;
      };
  }

  Future<void> _begin() async {
    unawaited(Words.load(splashLang(widget.settings)));
    if (widget.settings.buddyOn) buddyShelf.of(speciesOf(widget.settings.buddy));
    if (widget.hold.isNotEmpty) {
      await Words.load(splashLang(widget.settings));
      if (widget.settings.buddyOn) await buddyShelf.need(speciesOf(widget.settings.buddy));
      if (!mounted) return;
      stage.random = Random(7);
      film.size = MediaQuery.sizeOf(context);
      for (final (i, at) in widget.hold.indexed) {
        _move(at - (i == 0 ? 0 : widget.hold[i - 1]));
        await SchedulerBinding.instance.endOfFrame;
        await widget.held?.call(at);
      }
      return;
    }
    await SchedulerBinding.instance.endOfFrame;
    // The system may take a moment to put its picture away, and the film shouldn't play behind it.
    await Start.seen();
    if (!mounted) return;
    final look = Motion.read(context);
    // Some devices tell that they want less motion only after the first frame.
    if (!_fade && (!look.on || look.reduced || (MediaQuery.maybeAccessibleNavigationOf(context) ?? false))) {
      _fade = true;
      arrival
        ..removeListener(_heard)
        ..end();
    }
    unawaited(_ticker.start());
  }

  void _tick(Duration now) {
    final dt = (now - _last).inMicroseconds / 1e6;
    _last = now;
    // Even where every frame takes long, the film is not much longer.
    _move(min(.25, dt));
  }

  void _move(double dt) {
    if (_fade) {
      _gone += dt / .15;
      if (_gone >= 1) return _end();
    } else {
      film.step(dt);
      arrival
        ..look = film.look
        .._at(film.over ? 1 : min(film.home, .9999), !film.opens);
      if (film.over) return;
    }
    _frame.next();
  }

  /// It landed, or something else has to be seen at once.
  void _heard() {
    if (!arrival.playing) _end();
  }

  void _end() {
    if (_ended) return;
    _ended = true;
    if (_ticker.isActive) _ticker.stop();
    if (!_fade) widget.settings.note('lastVersion', appVersion);
    widget.onEnd();
  }

  void _skip() {
    if (!_fade) film.skip();
  }

  static final _with = {for (final k in [LogicalKeyboardKey.control, LogicalKeyboardKey.shift, LogicalKeyboardKey.alt, LogicalKeyboardKey.meta]) ...LogicalKeyboardKey.expandSynonyms({k})};

  /// Like a tap, a key only ends the film. What it does in the app below can't be seen yet.
  KeyEventResult _key(KeyEvent e) {
    if (_fade || film.home > 0) return KeyEventResult.ignored;
    if (e is KeyDownEvent && !_with.contains(e.logicalKey)) _skip();
    return KeyEventResult.handled;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) _fade ? _end() : arrival.end();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    FocusManager.instance.removeEarlyKeyEventHandler(_key);
    arrival.removeListener(_heard);
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: ListenableBuilder(
          listenable: _frame,
          // From the moment the name flies home the app takes the taps.
          builder: (context, child) => IgnorePointer(ignoring: _fade || film.home > 0, child: child),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (_) => _skip(),
            child: RepaintBoundary(child: CustomPaint(size: Size.infinite, painter: FxPainter(_paint, _frame))),
          ),
        ),
      );

  void _paint(Canvas c, Size s) {
    c.clipRect(Offset.zero & s);
    if (!_fade) return film.paint(c, s);
    c.saveLayer(Offset.zero & s, Paint()..color = Color.fromRGBO(0, 0, 0, clamp01(1 - _gone)));
    film.still(c, s);
    c.restore();
  }
}

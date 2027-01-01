// Small pictures in art pixels: painted smooth, crushed to a palette with an ordered dither, shown in whole device pixels.
//
// Ported from Pixel Worlds, Copyright (c) 2026 Justin Finkelman, MIT licence. [Soft] has the names and the numbers of its
// sources, so their calls can be copied over. Needs shaders/pixel.frag, which pubspec.yaml lists.
import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../art.dart';
import '../kit.dart';

// ---------------------------------------------------------------- numbers

int _i32(int v) => v.toSigned(32);
int _imul(int a, int b) => _i32(_i32(a) * _i32(b));

/// The same number from 0 to 1 for the same place, as in the originals.
double hash(num x, num y) {
  var h = _i32(x.toInt() * 374761393 + y.toInt() * 668265263);
  h = _imul(h ^ (h.toUnsigned(32) >> 13), 1274126177);
  return (h ^ (h.toUnsigned(32) >> 16)).toUnsigned(32) / 4294967296;
}

double vnoise(num x, num y) {
  final xi = x.floor(), yi = y.floor();
  final double fx = x.toDouble() - xi, fy = y.toDouble() - yi, sx = fx * fx * (3 - 2 * fx), sy = fy * fy * (3 - 2 * fy);
  return lerp(lerp(hash(xi, yi), hash(xi + 1, yi), sx), lerp(hash(xi, yi + 1), hash(xi + 1, yi + 1), sx), sy);
}

double fbm(num x, num y) => .55 * vnoise(x, y) + .3 * vnoise(x * 2.1, y * 2.1 + 7) + .15 * vnoise(x * 4.3, y * 4.3 + 19);

/// 0 up to [a], 1 from [b] on, soft at both ends.
double smooth(num a, num b, num v) {
  final t = ((v - a) / (b - a)).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

/// The dice of the originals. The same [seed] throws the same numbers.
double Function() mulberry(int seed) {
  var a = seed;
  return () {
    a = (a + 0x6D2B79F5).toUnsigned(32);
    var t = a;
    t = _imul(t ^ (t >> 15), t | 1).toUnsigned(32);
    t = (t ^ (t + _imul(t ^ (t >> 7), t | 61))).toUnsigned(32);
    return (t ^ (t >> 14)) / 4294967296;
  };
}

// ---------------------------------------------------------------- colours

/// The hue of [to] on [from], [by] of the way, just as light and as strong as it was.
int turned(int from, Color to, {double by = 1, double strong = 1}) {
  final (l, a, b) = _lab(from);
  final (_, ta, tb) = _lab(to.toARGB32());
  final s = sqrt(a * a + b * b) * strong;
  var turn = atan2(tb, ta) - atan2(b, a);
  turn = (turn + pi) % tau - pi;
  final h = atan2(b, a) + turn * by;
  return _rgb(l, cos(h) * s, sin(h) * s);
}

/// [by] of the way from one colour to the other.
int between(int a, int b, double by) {
  final (l, x, y) = _lab(a);
  final (m, u, v) = _lab(b);
  return _rgb(lerp(l, m, by), lerp(x, u, by), lerp(y, v, by));
}

double _flat(int v) => v <= 10 ? v / 255 / 12.92 : pow((v / 255 + .055) / 1.055, 2.4).toDouble();
int _bent(double v) => ((v <= .0031308 ? v * 12.92 : 1.055 * pow(v, 1 / 2.4) - .055) * 255).round().clamp(0, 255);
double _root(double v) => pow(max(0, v), 1 / 3).toDouble();

(double, double, double) _lab(int c) {
  final r = _flat(c >> 16 & 255), g = _flat(c >> 8 & 255), b = _flat(c & 255);
  final l = _root(.4122 * r + .5363 * g + .0514 * b), m = _root(.2119 * r + .6807 * g + .1074 * b), s = _root(.0883 * r + .2817 * g + .63 * b);
  return (.2105 * l + .7936 * m - .0041 * s, 1.978 * l - 2.4286 * m + .4506 * s, .0259 * l + .7828 * m - .8087 * s);
}

int _rgb(double l, double a, double b) {
  final x = pow(l + .3963 * a + .2158 * b, 3), y = pow(l - .1056 * a - .0639 * b, 3), z = pow(l - .0895 * a - 1.2915 * b, 3);
  return 0xFF000000 | _bent(4.0767 * x - 3.3077 * y + .231 * z) << 16 | _bent(-1.2684 * x + 2.6098 * y - .3413 * z) << 8 | _bent(-.0042 * x - .7034 * y + 1.7076 * z);
}

/// The fixed colours of one control. A picture is painted in the colours of the original and matched with [colors], and
/// [swap] says what stands on the screen instead of each: the way old games changed their colours.
class PixelPalette {
  PixelPalette(this.colors, {this.spread = 10, this.swap});
  final List<int> colors;

  /// How strong the dither is, 0 to 255.
  final double spread;
  final int Function(int color, FxRole role, A4Colors c)? swap;

  /// Which of [colors] is the nearest, for 32 steps of red, green and blue.
  late final Uint8List near = _nearest();
  final _tables = <(FxRole, bool), ui.Image?>{};

  /// What stands on the screen for each of [colors].
  List<int> table(FxRole role, A4Colors c) => _shown[(role, c.dark)] ??= [for (final v in colors) shown(v, role, c)];
  final _shown = <(FxRole, bool), List<int>>{};

  int shown(int color, FxRole role, A4Colors c) => swap?.call(color, role, c) ?? color;

  Uint8List _nearest() {
    final near = Uint8List(32768);
    for (var i = 0; i < near.length; i++) {
      final r = (i >> 10) * 8 + 4, g = (i >> 5 & 31) * 8 + 4, b = (i & 31) * 8 + 4;
      var best = 1 << 40;
      for (final (q, c) in colors.indexed) {
        final dr = r - (c >> 16 & 255), dg = g - (c >> 8 & 255), db = b - (c & 255), e = 2 * dr * dr + 4 * dg * dg + 3 * db * db;
        if (e >= best) continue;
        best = e;
        near[i] = q;
      }
    }
    return near;
  }

  ui.Image? _table(FxRole role, A4Colors c) {
    final key = (role, c.dark);
    if (_tables.containsKey(key)) return _tables[key];
    _tables[key] = null;
    final out = table(role, c), bytes = Uint8List(32768 * 4);
    for (var i = 0, o = 0; i < 32768; i++, o += 4) {
      final v = out[near[i]];
      bytes[o] = v >> 16 & 255;
      bytes[o + 1] = v >> 8 & 255;
      bytes[o + 2] = v & 255;
      bytes[o + 3] = 255;
    }
    _outside(() async {
      _tables[key] = await _picture(bytes, 1024, 32);
      _Crusher.arrived.next();
    });
    return null;
  }
}

// In a test time stands still between two pumps, so what the engine makes is waited for outside of it.
Future<void> _outside(Future<void> Function() work) => Zone.root.run(() => ArtBook.wait(work()));

Future<ui.Image> _picture(Uint8List bytes, int w, int h) {
  final done = Completer<ui.Image>();
  ui.decodeImageFromPixels(bytes, w, h, ui.PixelFormat.rgba8888, done.complete);
  return done.future;
}

class _Crusher {
  static final arrived = FxFrame();
  static ui.FragmentShader? _shader;

  /// Nothing can be crushed here. The pictures stay smooth then, which is no reason to show nothing.
  static bool broken = false;
  static bool _flip = false;
  static Future<void>? _coming;

  static void need() => _coming ??= _outside(_load);

  static Future<void> _load() async {
    try {
      final shader = (await ui.FragmentProgram.fromAsset('shaders/pixel.frag')).fragmentShader();
      await Ramp.ready();
      // Some devices hand over a picture that was drawn before upside down. One white pixel over a black one tells.
      final table = await _picture(Uint8List.fromList([for (var i = 0; i < 32768; i++) ...[i >> 10 << 3, i >> 10 << 3, i >> 10 << 3, 255]]), 1024, 32);
      final test = _drawn(1, 2, (c) => c
        ..drawRect(const Rect.fromLTWH(0, 0, 1, 1), Paint()..color = const Color(0xFFFFFFFF))
        ..drawRect(const Rect.fromLTWH(0, 1, 1, 1), Paint()..color = const Color(0xFF000000)));
      final seen = _through(shader, test, table, 0, false), data = (await seen.toByteData())!;
      final top = data.getUint8(0), low = data.getUint8(4);
      for (final i in [table, test, seen]) {
        i.dispose();
      }
      broken = max(top, low) < 200 || min(top, low) > 50;
      _flip = low > top;
      if (!broken) _shader = shader;
    } on Object {
      broken = true;
    }
    arrived.next();
  }

  static ui.Image _through(ui.FragmentShader shader, ui.Image from, ui.Image table, double spread, bool flip) {
    shader
      ..setFloat(0, from.width.toDouble())
      ..setFloat(1, from.height.toDouble())
      ..setFloat(2, spread)
      ..setFloat(3, flip ? 1 : 0)
      ..setImageSampler(0, from)
      ..setImageSampler(1, table);
    return _drawn(from.width, from.height, (c) => c.drawRect(Rect.fromLTWH(0, 0, from.width.toDouble(), from.height.toDouble()), Paint()..shader = shader));
  }
}

ui.Image _drawn(int w, int h, void Function(Canvas c) draw) {
  final record = ui.PictureRecorder();
  draw(Canvas(record));
  final picture = record.endRecording(), image = picture.toImageSync(w, h);
  picture.dispose();
  return image;
}

// ---------------------------------------------------------------- the picture of a control

/// One art pixel in points, so that it covers whole device pixels: as large as it can be with [w] by [h] of them in
/// [box], or a little too large when [over] of the picture may stick out.
double artPixel(Size box, num w, num h, {double over = 0}) {
  final fit = min(box.width / w, box.height / h) * stage.dpr * (1 + over);
  return max(1, (fit + .001).floor()) / stage.dpr;
}

/// For the state of a control, after [FxControl]: a picture that is drawn small, and again only when its key changes.
mixin Pixels<W extends StatefulWidget> on FxControl<W> {
  PixelPalette get palette;
  final _views = <Object, _View>{};
  final _words = <Object, PixelWord>{};
  ui.Image? _table;
  int _news = 0;

  /// Colours that only stand for others have to be asked for with this: a device that can't crush needs the real ones.
  int dye(int color) => _Crusher.broken ? palette.shown(color, role, context.c) : color;

  @override
  void initState() {
    super.initState();
    _Crusher.need();
    _Crusher.arrived.addListener(_arrived);
  }

  // Asked for before it is needed, because it takes a moment to come.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    palette._table(role, context.c);
  }

  @override
  void didUpdateWidget(W old) {
    super.didUpdateWidget(old);
    palette._table(role, context.c);
  }

  void _arrived() {
    if (!mounted) return;
    _news++;
    setState(() {});
  }

  @override
  void dispose() {
    _Crusher.arrived.removeListener(_arrived);
    for (final v in _views.values) {
      v.image.dispose();
    }
    for (final w in _words.values) {
      w.dispose();
    }
    super.dispose();
  }

  /// The time in steps of the [rate] at which the picture is drawn, for its key and for all that moves in it.
  double beat(double t, [double rate = 30]) => (t * rate + .001).floor() / rate;

  /// Moves what is drawn after it by less than a device pixel, so that every art pixel covers whole ones.
  /// [size] is that of the painter, which stands in the middle of its control.
  void snap(Canvas c, Size size) {
    final dpr = stage.dpr, all = box;
    if (all == null) return;
    final at = spot! + Offset(all.width - size.width, all.height - size.height) / 2;
    double by(double v) => ((v * dpr).round() - v * dpr) / dpr;
    c.translate(by(at.dx), by(at.dy));
  }

  /// Shows [w] by [h] art pixels of [px] points at [at]. [draw] paints them smooth in the colours of the original, and
  /// is only asked when [key] is another one than last time. [as] tells several pictures of one control apart. With
  /// [crush] false the colours stay as they are painted.
  void pixels(Canvas c, Offset at, double px, int w, int h, Object key, void Function(Soft s) draw, {Object as = 0, bool crush = true, FxRole? role, A4Colors? look}) {
    c.drawImageRect(small(w, h, key, draw, as: as, crush: crush, role: role, look: look), Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), at & Size(w * px, h * px), nearest);
  }

  /// The picture itself, in art pixels. It belongs to the control: don't dispose of it.
  ui.Image small(int w, int h, Object key, void Function(Soft s) draw, {Object as = 0, bool crush = true, FxRole? role, A4Colors? look}) {
    final by = role ?? this.role, c = look ?? context.c, all = (key, w, h, by, c.dark, _news), old = _views[as];
    if (old != null && old.key == all) return old.image;
    // After a change of role the old colours stay until the new ones are there. Before the first ones nothing is shown.
    final shader = crush ? _Crusher._shader : null, table = shader == null ? null : _table = palette._table(by, c) ?? _table;
    final empty = crush && !_Crusher.broken && table == null;
    var image = _drawn(w, h, (c) => empty ? null : draw(Soft(c)));
    if (shader != null && table != null) {
      final soft = image;
      image = _Crusher._through(shader, soft, table, palette.spread, _Crusher._flip);
      soft.dispose();
    }
    old?.image.dispose();
    _views[as] = (key: all, image: image);
    return image;
  }

  /// [text] in letters of whole art pixels, see [PixelWord]. The last ones are kept.
  PixelWord word(String text, {double size = 13, bool caps = false}) {
    final key = (text, size, caps), old = _words.remove(key);
    if (old != null) return _words[key] = old;
    if (_words.length > 11) _words.remove(_words.keys.first)!.dispose();
    return _words[key] = PixelWord(text, size: size, caps: caps);
  }
}

typedef _View = ({Object key, ui.Image image});

final nearest = Paint()
  ..filterQuality = FilterQuality.none
  ..isAntiAlias = false;

/// Reddit Sans drawn small. Each letter begins on a whole pixel and its soft edges are cut off, so the same letter always
/// looks the same.
class PixelWord {
  /// The only sizes where every hole stays open, every mark stands free and all stems are as thick as each other, with
  /// the weight that each needs for it.
  static final cuts = {13.0: FontWeight.w600, 16.0: FontWeight.w500, 19.0: FontWeight.w600, 21.0: FontWeight.w700, 24.0: FontWeight.w600};

  /// The one of [cuts] that is nearest to [size].
  static double cut(double size, {double most = 24}) => cuts.keys.where((s) => s <= most).reduce((a, b) => (b - size).abs() < (a - size).abs() ? b : a);
  static TextStyle style(double size) => TextStyle(fontFamily: 'Reddit Sans', fontFamilyFallback: const ['Atkinson Hyperlegible', 'Literata', ...T.letters], fontWeight: cuts[size], fontSize: size, height: 1.5, color: const Color(0xFFFFFFFF));

  PixelWord(String text, {double size = 13, bool caps = false}) {
    assert(cuts.containsKey(size), 'ask PixelWord.cut for a size');
    final style = PixelWord.style(size);
    final letters = <(TextPainter, double)>[];
    var x = 0.0;
    for (final ch in (caps ? text.toUpperCase() : text).characters) {
      final p = TextPainter(text: TextSpan(text: ch, style: style), textDirection: TextDirection.ltr, textScaler: TextScaler.noScaling)..layout();
      letters.add((p, x));
      x += (p.width + .35).roundToDouble();
    }
    width = max(1, x.ceil());
    height = (size * 1.5).ceil();
    base = letters.isEmpty ? height : letters.first.$1.computeDistanceToActualBaseline(TextBaseline.alphabetic).round();
    _image = _drawn(width + 2, height, (c) {
      for (final (p, x) in letters) {
        p.paint(c, Offset(x + 1, base - p.computeDistanceToActualBaseline(TextBaseline.alphabetic)));
        p.dispose();
      }
    });
  }
  late final int width, height;

  /// From its top to the line that the letters stand on.
  late final int base;
  late final ui.Image _image;

  /// Writes it with its top left corner at [at], [px] points for an art pixel: 1 inside of a picture.
  void draw(Canvas c, Offset at, Color color, [double px = 1]) {
    final a = color.toARGB32();
    c.drawImageRect(
        _image,
        Rect.fromLTWH(0, 0, width + 2, height.toDouble()),
        Rect.fromLTWH(at.dx - px, at.dy, (width + 2) * px, height * px),
        Paint()
          ..filterQuality = FilterQuality.none
          ..isAntiAlias = false
          ..colorFilter = ColorFilter.matrix([0, 0, 0, 0, (a >> 16 & 255) * 1.0, 0, 0, 0, 0, (a >> 8 & 255) * 1.0, 0, 0, 0, 0, (a & 255) * 1.0, 0, 0, 0, 255, -255 * .55 * 255]));
  }

  void dispose() => _image.dispose();
}

// ---------------------------------------------------------------- the soft brush

/// The path calls of a canvas on the web, which take whole numbers too.
class Track {
  final path = Path();
  bool _begun = false;
  void moveTo(num x, num y) {
    _begun = true;
    path.moveTo(x.toDouble(), y.toDouble());
  }

  void lineTo(num x, num y) => _begun ? path.lineTo(x.toDouble(), y.toDouble()) : moveTo(x, y);
  void quadraticCurveTo(num a, num b, num x, num y) => path.quadraticBezierTo(a.toDouble(), b.toDouble(), x.toDouble(), y.toDouble());
  void bezierCurveTo(num a, num b, num c, num d, num x, num y) => path.cubicTo(a.toDouble(), b.toDouble(), c.toDouble(), d.toDouble(), x.toDouble(), y.toDouble());
  void closePath() => path.close();
  void rect(num x, num y, num w, num h) => path.addRect(Rect.fromLTWH(x.toDouble(), y.toDouble(), w.toDouble(), h.toDouble()));
  void arc(num x, num y, num r, num a0, num a1, [bool back = false]) => ellipse(x, y, r, r, 0, a0, a1, back);

  void ellipse(num x, num y, num rx, num ry, num rot, num a0, num a1, [bool back = false]) {
    final whole = back ? a0 - a1 >= tau : a1 - a0 >= tau;
    var sweep = whole ? tau * .99999 : (a1 - a0) % tau;
    if (back) sweep = whole ? -sweep : sweep - tau;
    final box = Rect.fromCenter(center: Offset.zero, width: rx * 2.0, height: ry * 2.0);
    if (rot == 0) {
      path.arcTo(box.shift(Offset(x.toDouble(), y.toDouble())), a0.toDouble(), sweep, !_begun);
    } else {
      final m = Matrix4.translationValues(x.toDouble(), y.toDouble(), 0)..rotateZ(rot.toDouble());
      final arc = Path()..arcTo(box, a0.toDouble(), sweep, true);
      _begun ? path.extendWithPath(arc, Offset.zero, matrix4: m.storage) : path.addPath(arc, Offset.zero, matrix4: m.storage);
    }
    _begun = true;
  }
}

/// Something that gives light: where, how far, its colour, how much.
typedef Lamp = (num x, num y, num r, int color, double a);

/// A gradient that the graphics chip works out by itself. With Impeller every gradient of every frame is a new texture, and
/// hundreds of them at a time ended an Android emulator.
class Ramp {
  Ramp.line(this.colors, this.stops, num x, num y, num dx, num dy) : round = false, at = Offset(x.toDouble(), y.toDouble()), to = Offset(dx.toDouble(), dy.toDouble());
  Ramp.round(this.colors, this.stops, num x, num y, num r) : round = true, at = Offset(x.toDouble(), y.toDouble()), to = Offset(r.toDouble(), 0);
  final bool round;
  final List<int> colors;
  final List<double> stops;
  final Offset at, to;

  static const _few = 3, _many = 8;
  static ui.FragmentShader? _short, _long;
  static Future<void> ready() async {
    _short ??= (await ui.FragmentProgram.fromAsset('shaders/ramp.frag')).fragmentShader();
    _long ??= (await ui.FragmentProgram.fromAsset('shaders/ramp_long.frag')).fragmentShader();
  }

  /// How many became a texture after all.
  static int textures = 0;

  /// To be drawn with at once: the next one changes it.
  Shader get shader {
    final n = colors.length, most = n > _few ? _many : _few, s = n > _few ? _long : _short;
    if (s == null || n > most) {
      textures++;
      final all = [for (final c in colors) Color(c)];
      return round ? ui.Gradient.radial(at, to.dx, all, stops) : ui.Gradient.linear(at, at + to, all, stops);
    }
    s
      ..setFloat(0, at.dx)
      ..setFloat(1, at.dy)
      ..setFloat(2, round ? 1 / to.dx : to.dx / to.distanceSquared)
      ..setFloat(3, round ? 0 : to.dy / to.distanceSquared)
      ..setFloat(4, round ? 1 : 0);
    for (var i = 0; i < most; i++) {
      final c = colors[min(i, n - 1)];
      s
        ..setFloat(5 + i * 4, (c >> 16 & 255) / 255)
        ..setFloat(6 + i * 4, (c >> 8 & 255) / 255)
        ..setFloat(7 + i * 4, (c & 255) / 255)
        ..setFloat(8 + i * 4, (c >>> 24) / 255)
        ..setFloat(5 + most * 4 + i, stops[min(i, n - 1)]);
    }
    return s;
  }
}

/// The brush of the originals. What it is painted with is a colour as 0xAARRGGBB, a [Color] or one of the runs from
/// [lin] and [rad].
class Soft {
  Soft(this.c);
  final Canvas c;

  /// False on a page without a dark ground, where [glow] would be a flat disc.
  bool glows = true;

  Paint paint(Object what) => switch (what) { final Ramp r => Paint()..shader = r.shader, final Color v => Paint()..color = v, _ => Paint()..color = Color(what as int) };

  /// [color] with another strength.
  static int thin(int color, num a) => (color & 0xFFFFFF) | (a * 255).round().clamp(0, 255) << 24;
  static List<double> _even(int n) => [for (var i = 0; i < n; i++) i / (n - 1)];

  Ramp lin(num x0, num y0, num x1, num y1, List<int> colors, [List<double>? stops]) {
    final dx = x1 == x0 && y1 == y0 ? .01 : (x1 - x0).toDouble(), dy = (y1 - y0).toDouble();
    return Ramp.line(colors, stops ?? _even(colors.length), x0, y0, dx, dy);
  }

  Ramp rad(num x, num y, num r, List<int> colors, [List<double>? stops]) => Ramp.round(colors, stops ?? _even(colors.length), x, y, max(.01, r));

  void rc(num x, num y, num w, num h, Object what) => c.drawRect(Rect.fromLTWH(x.toDouble(), y.toDouble(), w.toDouble(), h.toDouble()), paint(what));

  /// Light that fades out to all sides. [add] puts it on top of the light that is there.
  void glow(num x, num y, num r, int color, num a, {bool add = false}) {
    if (a <= 0 || r <= 0 || !glows) return;
    final p = paint(rad(x, y, r, [thin(color, a), thin(color, 0)]));
    if (add) p.blendMode = BlendMode.plus;
    c.drawRect(Rect.fromCircle(center: Offset(x.toDouble(), y.toDouble()), radius: r.toDouble()), p);
  }

  void ell(num x, num y, num rx, num ry, Object what, [num a0 = 0, num a1 = 7, num rot = 0]) {
    if (rx <= 0 || ry <= 0) return;
    if (rot == 0 && a1 - a0 >= tau) return c.drawOval(Rect.fromCenter(center: Offset(x.toDouble(), y.toDouble()), width: rx * 2.0, height: ry * 2.0), paint(what));
    c.drawPath((Track()..ellipse(x, y, rx, ry, rot, a0, a1)).path, paint(what));
  }

  void fillP(Object what, void Function(Track k) shape) {
    final k = Track();
    shape(k);
    c.drawPath(k.path, paint(what));
  }

  void strokeP(Object what, num w, void Function(Track k) shape) {
    final k = Track();
    shape(k);
    c.drawPath(
        k.path,
        paint(what)
          ..style = PaintingStyle.stroke
          ..strokeWidth = w.toDouble()
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round);
  }

  void poly(List<List<num>> points, Object what) => fillP(what, (k) {
        for (final p in points) {
          k.lineTo(p[0], p[1]);
        }
      });

  /// A tapered capsule: thick at one joint, thinner at the next.
  void limb(num ax, num ay, num ra, num bx, num by, num rb, Object what) {
    final a = atan2(by - ay, bx - ax), nx = -sin(a), ny = cos(a), q = pi / 2;
    fillP(what, (k) {
      k
        ..moveTo(ax + nx * ra, ay + ny * ra)
        ..lineTo(bx + nx * rb, by + ny * rb)
        ..arc(bx, by, rb, a + q, a - q, true)
        ..lineTo(ax - nx * ra, ay - ny * ra)
        ..arc(ax, ay, ra, a - q, a + q, true);
    });
  }

  void group(void Function() draw) {
    c.save();
    draw();
    c.restore();
  }

  /// A layer of its own in art pixels, for [show], [shine] and [rim]. Give it back with `dispose`.
  static ui.Image layer(int w, int h, void Function(Soft s) draw) => _drawn(w, h, (c) => draw(Soft(c)));

  void show(ui.Image layer, [num x = 0, num y = 0, num a = 1]) => c.drawImage(layer, Offset(x.toDouble(), y.toDouble()), Paint()..color = Color.fromRGBO(0, 0, 0, a.toDouble()));

  /// Multiplies what is in [box] by the light there: [ambient], and every lamp added to it. What was painted before must
  /// be a [layer] alone, because all in the box is lit.
  void shine(Rect box, int ambient, List<Lamp> lamps, {double half = .42, void Function(Soft s)? more}) {
    c
      ..saveLayer(box, Paint()..blendMode = BlendMode.modulate)
      ..drawRect(box, paint(ambient));
    for (final (x, y, r, color, a) in lamps) {
      if (a <= 0 || r <= 0) continue;
      final s = min(1.0, a);
      c.drawRect(box, paint(rad(x, y, r, [thin(color, s), thin(color, s * .5), thin(color, 0)], [0, half, 1]))..blendMode = BlendMode.plus);
    }
    more?.call(this);
    c.restore();
  }

  /// Light on the edge of [layer] that looks away from ([dx], [dy]), on top of the layer itself, which must be all that
  /// was painted so far. What [hidden] covers gets none.
  void rim(ui.Image layer, num dx, num dy, Object light, {ui.Image? hidden, Rect? box}) {
    final all = box ?? Rect.fromLTWH(0, 0, layer.width.toDouble(), layer.height.toDouble());
    c
      ..saveLayer(all, Paint()..blendMode = BlendMode.srcATop)
      ..drawRect(all, paint(light))
      ..drawImage(layer, Offset.zero, Paint()..blendMode = BlendMode.dstIn)
      ..drawImage(layer, Offset(dx.toDouble(), dy.toDouble()), Paint()..blendMode = BlendMode.dstOut);
    if (hidden != null) c.drawImage(hidden, Offset.zero, Paint()..blendMode = BlendMode.dstOut);
    c.restore();
  }
}

// ---------------------------------------------------------------- sprites

/// A picture written in letters, one for each pixel. A dot is nothing.
class Sprite {
  Sprite(this.rows, Map<String, int> colors) {
    final runs = <int, List<Rect>>{};
    for (final (y, row) in rows.indexed) {
      for (var x = 0, n = 0; x < row.length; x += n) {
        n = 1;
        while (x + n < row.length && row[x + n] == row[x]) {
          n++;
        }
        final color = colors[row[x]];
        if (color != null) (runs[color] ??= []).add(Rect.fromLTWH(x.toDouble(), y.toDouble(), n.toDouble(), 1));
      }
    }
    _runs = [for (final e in runs.entries) (Paint()..color = Color(e.key)..isAntiAlias = false, e.value)];
  }
  final List<String> rows;
  late final List<(Paint, List<Rect>)> _runs;
  late final int width = rows.map((r) => r.length).reduce(max);
  int get height => rows.length;

  /// Rows [from] up to [to], at whole pixels.
  void draw(Canvas c, num x, num y, {bool flip = false, int from = 0, int? to}) {
    final dx = x.round(), dy = y.round(), end = to ?? height;
    for (final (paint, runs) in _runs) {
      for (final r in runs) {
        if (r.top < from || r.top >= end) continue;
        c.drawRect(Rect.fromLTWH(dx + (flip ? width - r.right : r.left), dy + r.top, r.width, 1), paint);
      }
    }
  }
}

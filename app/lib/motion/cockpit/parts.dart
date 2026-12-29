// What several cockpit controls share beside paint.dart: painted parts that grow with their text, keys and frames of any
// width in the same paint, and the big reaction with its clock.
import 'dart:math';

import '../kit.dart';
import 'paint.dart';

const cream = Color(0xFFE6CCB3), _creamLight = Color(0xFFF7E6D3), _creamDeep = Color(0xFFB0927A);
const _violet = Color(0xFF3B2C66), _violetLight = Color(0xFF8273AE), _violetDeep = Color(0xFF241848);
const _slate = Color(0xFF34324A), _slateLight = Color(0xFF6D6A86), darkGlass = Color(0xFF110B22);

// Hard edges, or a hair of what lies below shows where two pieces meet.
Paint _dye(Art art, String name) {
  final d = art.drawing(name);
  return Paint()
    ..isAntiAlias = false
    ..filterQuality = FilterQuality.medium
    ..colorFilter = art.role == d.base ? null : d.tint[art.role];
}

final _under = Paint()
  ..isAntiAlias = false
  ..filterQuality = FilterQuality.low
  ..colorFilter = const ColorFilter.mode(Color(0x8C04060E), BlendMode.srcIn);

/// One region [from] of a picture, in parts of it, drawn into [to].
void piece(Canvas c, Art art, String name, Rect from, Rect to, {Paint? paint}) {
  final image = art.image(name);
  if (image == null) return;
  final w = image.width, h = image.height;
  c.drawImageRect(image, Rect.fromLTWH(from.left * w, from.top * h, from.width * w, from.height * h), to, paint ?? _dye(art, name));
}

/// How a picture is cut so that it can grow: the columns between [x] and the rows between [y] are the ones that stretch.
/// [sides] are parts with rows of their own, each from a column on, because something lies there that must keep its shape.
class Cut {
  const Cut({this.x, this.y, this.sides = const []});
  final (double, double)? x, y;
  final List<(double, (double, double)?)> sides;
  (double, double)? rows(double x) => sides.where((s) => s.$1 <= x + 1e-6).lastOrNull?.$2 ?? y;
}

/// Where [v] of a picture's own [whole] points comes to lie in a line that is [long].
double _grow(double v, (double, double)? band, double whole, double from, double long, double unit) {
  if (band == null || v <= band.$1) return from + v * whole * unit;
  if (v >= band.$2) return from + long - (1 - v) * whole * unit;
  final a = band.$1 * whole * unit, b = (1 - band.$2) * whole * unit;
  return from + a + (v - band.$1) / (band.$2 - band.$1) * (long - a - b);
}

/// Draws a picture into [to] with [unit] points for one of its own points; what [cut] says takes up the rest. [shadow] is
/// how far its hard shadow falls.
void stretch(Canvas c, Art art, String name, Rect to, double unit, Cut cut, {double shadow = 0}) {
  final size = art.drawing(name).size, columns = {0.0, 1.0, if (cut.x case (final a, final b)) ...[a, b], for (final (x, _) in cut.sides) x}.toList()..sort();
  final image = art.image(name);
  if (image == null) return;
  // On whole pixels on both sides, or the seams would show.
  double at(double v, int n) => (v * n).round() / n;
  double snap(double v) => (v * stage.dpr).roundToDouble() / stage.dpr;
  void draw(Offset by, Paint paint) {
    for (var i = 0; i + 1 < columns.length; i++) {
      final band = cut.rows(columns[i]), rows = [0.0, if (band case (final a, final b)) ...[a, b], 1.0];
      final l = snap(_grow(columns[i], cut.x, size.width, to.left, to.width, unit)), r = snap(_grow(columns[i + 1], cut.x, size.width, to.left, to.width, unit));
      for (var k = 0; k + 1 < rows.length; k++) {
        final t = snap(_grow(rows[k], band, size.height, to.top, to.height, unit)), b = snap(_grow(rows[k + 1], band, size.height, to.top, to.height, unit));
        piece(c, art, name, Rect.fromLTRB(at(columns[i], image.width), at(rows[k], image.height), at(columns[i + 1], image.width), at(rows[k + 1], image.height)), Rect.fromLTRB(l, t, r, b).shift(by), paint: paint);
      }
    }
  }

  if (shadow > 0) draw(Offset(0, shadow), _under);
  draw(Offset.zero, _dye(art, name));
}

/// Where a place of a picture lies after [stretch].
Rect grown(Art art, String name, Rect from, Rect to, double unit, Cut cut) {
  final size = art.drawing(name).size, rows = cut.rows(from.left);
  return Rect.fromLTRB(_grow(from.left, cut.x, size.width, to.left, to.width, unit), _grow(from.top, rows, size.height, to.top, to.height, unit), _grow(from.right, cut.x, size.width, to.left, to.width, unit), _grow(from.bottom, rows, size.height, to.top, to.height, unit));
}

// ---------------------------------------------------------------- in the same paint, at any width

Path _box(Rect r, double cut) => poly([Offset(r.left + cut, r.top), Offset(r.right - cut, r.top), Offset(r.right, r.top + cut), Offset(r.right, r.bottom - cut), Offset(r.right - cut, r.bottom), Offset(r.left + cut, r.bottom), Offset(r.left, r.bottom - cut), Offset(r.left, r.top + cut)]);

void screw(Canvas c, Offset at, double r, [double turn = .6]) {
  c
    ..drawCircle(at, r, flat(steelInk))
    ..drawCircle(at, r * .78, flat(const Color(0xFF8D7F74)))
    ..drawCircle(at - Offset(r * .12, r * .14), r * .58, flat(const Color(0xFFC9B9A8)))
    ..drawLine(at - polar(turn, r * .62), at + polar(turn, r * .62), pen(steelInk, r * .3, round: false));
}

/// A plate of violet steel with cut corners, worn along its upper edge.
void plate(Canvas c, Rect r, {double cut = 8, double shadow = 3, double seed = 1, bool slate = false}) {
  final all = _box(r, cut), face = _box(r.deflate(1.6), cut - .8), light = slate ? _slateLight : _violetLight, tone = slate ? _slate : _violet;
  if (shadow > 0) c.drawPath(all.shift(Offset(0, shadow)), flat(const Color(0x8C04060E)));
  c
    ..drawPath(all, flat(steelInk))
    ..drawPath(face, flat(light))
    ..save()
    ..clipPath(face)
    ..drawPath(_box(r.deflate(1.6).translate(1.1, 1.3), cut - .8), flat(slate ? const Color(0xFF1E1C30) : _violetDeep))
    ..drawPath(_box(r.deflate(2.8), cut - 1.4), flat(tone));
  // The paint is chipped here and there, always at the same places.
  for (var i = 0; i < r.width / 46; i++) {
    final x = r.left + cut + hash(seed + i * 3.1) * (r.width - cut * 2 - 14), w = 5 + hash(seed + i * 7.7) * 12, low = hash(seed + i) > .55, y = low ? r.bottom - 1.6 : r.top + 1.6, d = low ? -1.0 : 1.0;
    c.drawPath(poly([Offset(x, y), Offset(x + w, y), Offset(x + w * .8, y + d * 1.6), Offset(x + w * .5, y + d * 1.2), Offset(x + w * .3, y + d * 2.4)]), flat(const Color(0xFFD9C6B2)));
  }
  c.restore();
}

/// A window of dark glass in a cream frame, or [at] a place in it. Answers the glass.
Rect window(Canvas c, Rect r, {double frame = 6, double round = 7, bool gleam = true, Rect? at}) {
  final out = RRect.fromRectAndRadius(r, Radius.circular(round)), glass = at ?? r.deflate(frame), hole = RRect.fromRectAndRadius(glass, Radius.circular(max(2, round - frame * .45)));
  c
    ..drawRRect(out, flat(steelInk))
    ..drawRRect(out.deflate(1.4), flat(_creamDeep))
    ..save()
    ..clipRRect(out.deflate(1.4))
    ..drawRRect(out.deflate(1.4).shift(const Offset(.8, 1)), flat(cream))
    ..drawRRect(out.deflate(1.4).shift(const Offset(-.6, -1.2)), pen(_creamLight, 1.2));
  // Worn along both edges, always at the same places.
  for (var i = 0; i < r.width / 52; i++) {
    final low = hash(i * 2.3 + r.width) > .5, x = r.left + 16 + hash(i * 5.1 + r.width) * (r.width - 40), w = 1.4 + hash(i * 1.9) * 4;
    c.drawOval(Rect.fromLTWH(x, low ? r.bottom - 3.1 : r.top + 1.5, w, 1), flat(const Color(0xFF6B574C)));
    if (i.isOdd) c.drawCircle(Offset(x + w + 4, low ? r.bottom - 4.6 : r.top + 4), .55, flat(const Color(0xFF8A7365)));
  }
  c
    ..restore()
    ..drawRRect(hole.inflate(1.5), flat(_creamDeep))
    ..drawRRect(hole.inflate(.9), flat(steelInk))
    ..drawRRect(hole, flat(darkGlass));
  if (gleam) shine(c, glass);
  return glass;
}

/// Static on anything that shines, another one for each [f].
void noise(Canvas c, Rect r, Color light, int f, {double u = 1}) {
  final n = (r.width * r.height / (52 * u * u)).clamp(30, 420).toInt();
  for (var i = 0.0; i < n; i++) {
    c.drawRect(Rect.fromLTWH(r.left + hash(i * 1.7 + f) * r.width - 4 * u, r.top + hash(i * 2.9 + f * 5) * r.height, (3 + hash(i) * 14) * u, 1.8 * u), flat(light.withValues(alpha: hash(i * 7.1 + f * 3.3) > .5 ? 1 : .36)));
  }
}

/// The gleam in the corner of painted glass.
void shine(Canvas c, Rect glass) {
  final s = (glass.shortestSide * .26).clamp(3.0, 12.0), at = glass.topLeft + Offset(s * .45, s * .4);
  c.drawPath(
      Path()
        ..moveTo(at.dx, at.dy + s)
        ..quadraticBezierTo(at.dx - s * .06, at.dy, at.dx + s * .4, at.dy)
        ..lineTo(at.dx + s * 1.3, at.dy)
        ..quadraticBezierTo(at.dx + s * .35, at.dy + s * .25, at.dx, at.dy + s)
        ..close(),
      flat(const Color(0xCCF1E9F5)));
}

/// A cream key in its dark socket, or a [dark] one; [press] from 0 to 1 is how far it is down. With [light] it is lit from
/// inside. Answers the face, where the label goes.
Rect keycap(Canvas c, Rect r, {double press = 0, Color? light, double seed = 1, bool dark = false}) {
  final sink = 1 + press * 3.4, socket = RRect.fromRectAndRadius(Rect.fromLTRB(r.left, r.top + r.height * .34, r.right, r.bottom), const Radius.circular(5)), lean = (r.height * .07).clamp(1.5, 4.0);
  final face = Rect.fromLTRB(r.left + 4.5, r.top + sink, r.right - 4.5, r.bottom - 6.5 + sink * .5);
  Path cap(double by, [Offset at = Offset.zero]) {
    final f = face.inflate(by).shift(at), q = (6.0 + by).clamp(2.0, 10.0);
    return Path()
      ..moveTo(f.left, f.bottom - q * .7)
      ..lineTo(f.left + lean, f.top + q)
      ..quadraticBezierTo(f.left + lean, f.top, f.left + lean + q, f.top)
      ..lineTo(f.right - lean - q, f.top)
      ..quadraticBezierTo(f.right - lean, f.top, f.right - lean, f.top + q)
      ..lineTo(f.right, f.bottom - q * .7)
      ..quadraticBezierTo(f.right, f.bottom, f.right - q * .7, f.bottom)
      ..lineTo(f.left + q * .7, f.bottom)
      ..quadraticBezierTo(f.left, f.bottom, f.left, f.bottom - q * .7)
      ..close();
  }

  final (top, face0, low) = dark && light == null ? (const Color(0xFF8E89AD), const Color(0xFF45415F), const Color(0xFF2C2942)) : (_creamLight, cream, const Color(0xFFCDB097));
  Color tone(Color v) => light == null ? v : Color.lerp(Color.fromARGB(255, (v.r * light.r * 255).round(), (v.g * light.g * 255).round(), (v.b * light.b * 255).round()), light, .45)!;
  c
    ..drawRRect(socket, flat(steelInk))
    ..drawRRect(socket.deflate(1.5), flat(_slateLight))
    ..drawRRect(RRect.fromRectAndRadius(socket.outerRect.deflate(1.5).translate(.8, 1.2).intersect(socket.outerRect.deflate(1.5)), const Radius.circular(4)), flat(_slate));
  if (light != null) c.drawPath(cap(4), flat(light.withValues(alpha: .3)));
  c
    ..drawPath(cap(1.7), flat(steelInk))
    ..drawPath(cap(0), flat(tone(top)))
    ..save()
    ..clipPath(cap(0))
    ..drawPath(cap(0, const Offset(1.1, 1.5)), flat(tone(face0)))
    ..drawPath(poly([Offset(face.left, face.bottom - 3.4), Offset(face.right - 3, face.bottom - 3.4), Offset(face.right - 2.2 - lean, face.top), face.topRight, face.bottomRight, face.bottomLeft]), flat(tone(low)));
  for (var i = 0; i < 4; i++) {
    c.drawOval(Rect.fromLTWH(face.left + 6 + hash(seed * 1.7 + i) * (face.width - 14), face.bottom - 4.4 + hash(seed + i * 5.3) * 3, 1.5 + hash(seed + i) * 3, 1), flat(tone(const Color(0xFF5B4A40))));
  }
  c.restore();
  final s = (face.height * .26).clamp(3.0, 9.0), at = Offset(face.left + lean + 4, face.top + 3.4);
  c.drawPath(
      Path()
        ..moveTo(at.dx, at.dy + s)
        ..quadraticBezierTo(at.dx, at.dy, at.dx + s * .5, at.dy)
        ..lineTo(at.dx + s * 1.2, at.dy)
        ..quadraticBezierTo(at.dx + s * .3, at.dy + s * .25, at.dx, at.dy + s)
        ..close(),
      flat(dark && light == null ? const Color(0x80FFFFFF) : const Color(0xF2FFFFFF)));
  return Rect.fromLTRB(face.left + lean, face.top + 1, face.right - lean, face.bottom - 3);
}

/// The warning triangle, lit from behind and a little from the front. Dark without [light].
void beacon(Deck deck, Rect at, Color? light) {
  if (light != null) glow(deck.c, at.inflate(at.width * .42), light, strong: 1.5);
  deck.mount('tri', on: at);
  if (light == null) return;
  Offset on(double x, double y) => Offset(at.left + x * at.width, at.top + y * at.height);
  deck.c.drawPath(
      poly([on(.5, .22), on(.7, .76), on(.3, .76)]),
      Paint()
        ..color = light
        ..blendMode = BlendMode.multiply);
}

final _split = <(String, double, double, double), (List<(String, double)>, double)>{};

(List<(String, double)>, double) _lines(String text, double room, double high, double want) {
  final key = (text, room, high, want), had = _split.remove(key);
  if (had != null) return _split[key] = had;
  double wide(String s) {
    final p = TextPainter(textDirection: TextDirection.ltr, text: TextSpan(text: s, style: T.badge.copyWith(fontSize: 100, fontWeight: FontWeight.w800, letterSpacing: 3, fontFamilyFallback: const ['Reddit Sans', 'Literata', ...T.letters])))..layout();
    final w = p.width;
    p.dispose();
    return w / 70 + .01;
  }

  final whole = wide(text), words = text.split(' ');
  var lines = [(text, whole)], size = min(want, room / whole), best = double.infinity;
  final one = size;
  for (var i = 1; i < words.length; i++) {
    final a = words.take(i).join(' '), b = words.skip(i).join(' '), x = wide(a), y = wide(b), s = [want, room / max(x, y), high / 2.8].reduce(min);
    if (max(x, y) >= best || s < one * 1.12) continue;
    best = max(x, y);
    (lines, size) = ([(a, x), (b, y)], s);
  }
  if (_split.length > 30) _split.remove(_split.keys.first);
  return _split[key] = ([for (final (l, w) in lines) (l, w * size)], size);
}

/// Dots on a screen in one or two lines, as large as [at] allows and no larger than [want]. Only the first [shown] letters
/// are there, with the block of a cursor after them if [cursor].
void spell(Screen s, String text, Rect at, {required double want, int? shown, bool cursor = false, TextAlign align = TextAlign.left}) {
  final (lines, size) = _lines(text, at.width, at.height, want);
  final gap = min(at.height / 2, size * 1.45);
  var before = 0;
  for (final (i, (l, wide)) in lines.indexed) {
    final n = shown == null ? l.length : (shown - before).clamp(0, l.length), y = at.center.dy + (lines.length == 1 ? 0 : (i - .5) * gap), left = align == TextAlign.center ? at.center.dx - wide / 2 : at.left, end = left + wide * n / l.length;
    before += l.length;
    if (n == 0) continue;
    s.c.save();
    if (n < l.length) s.c.clipRect(Rect.fromLTRB(left - 3, 0, end, s.size.height));
    s.text(l, at.left, y, size: size, room: at.width + 1, align: align);
    s.c.restore();
    if (n < l.length && cursor) s.block(Rect.fromLTWH(end, y - size * .55, size * .6, size * 1.1));
  }
}

// ---------------------------------------------------------------- the big reaction

/// Two impact drawings, a word, and the band with the picture, on one clock. The band is shorter than that of the
/// original, because something has to be read under it, and the next touch takes it away.
mixin Climax<W extends StatefulWidget> on FxControl<W> {
  static const band = 1.15, long = .42 + band;

  /// Seconds since the hit, -1 when there was none or it is over.
  double hit = -1;
  VoidCallback? _word;

  /// Makes up for quick steps before it, which make all that follows smaller: `front.sized(swell)`.
  double swell = 1;

  /// [say] throws the word, .16 seconds after the hit.
  bool climax(VoidCallback say) {
    final power = strike();
    if (power == 0) return false;
    swell = 1 / power;
    hit = 0;
    _word = say;
    Haptic.beat();
    shout(box!.center(Offset.zero), true);
    wake();
    return true;
  }

  void calm() {
    hit = -1;
    _word = null;
  }

  /// Call it in [move]; true while something is left to show.
  bool climb(double dt) {
    if (!lively) calm();
    if (hit < 0) return false;
    hit += dt;
    if (hit >= .16) {
      _word?.call();
      _word = null;
    }
    if (hit >= long) hit = -1;
    return hit >= 0;
  }

  void bandOf(Canvas c, Art art, String name, Rect at) => hit < 0 ? null : cutIn(c, art, name, at, hit - .42, life: band, rail: role.light);
}

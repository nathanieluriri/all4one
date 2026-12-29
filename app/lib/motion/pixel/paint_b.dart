// What hoard, sage and raven share beside the canvas: how large an art pixel is, words in lines, and the ink capsule.
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' show PointMode;

import '../kit.dart';
import 'paint.dart';

/// One art pixel in points for something [width] wide: about 1.6 of them, always whole device pixels, and small enough
/// for [least] art pixels side by side.
double artSize(double width, {int least = 146}) {
  final dpr = stage.dpr, usual = (1.6 * dpr).round();
  return max(1, min(usual, (width / least * dpr + .001).floor())) / dpr;
}

/// How large the letters are in art pixels, for [points] at the reader's text size.
double letters(BuildContext context, double points, double px, {double least = 11, double most = 24}) => (MediaQuery.textScalerOf(context).scale(points) / px).clamp(least, most).roundToDouble();

final _wide = <(String, double, FontWeight), double>{};

/// How wide [text] will be as a [PixelWord].
double wordWidth(String text, double size, [FontWeight weight = FontWeight.w700]) {
  var x = 0.0;
  for (final ch in text.characters) {
    if (_wide.length > 2000) _wide.clear();
    x += _wide[(ch, size, weight)] ??= () {
      final p = TextPainter(text: TextSpan(text: ch, style: TextStyle(fontFamily: 'Reddit Sans', fontFamilyFallback: const ['Atkinson Hyperlegible', 'Literata', ...T.letters], fontWeight: weight, fontSize: size, height: 1.5)), textDirection: TextDirection.ltr, textScaler: TextScaler.noScaling)..layout();
      final w = (p.width + .35).roundToDouble();
      p.dispose();
      return w;
    }();
  }
  return x;
}

/// [text] in at most [most] lines that are no wider than [room]. What is too long ends in dots. Long words and
/// languages without spaces are cut where they have to be.
List<String> wrapped(String text, double size, double room, {int most = 2, FontWeight weight = FontWeight.w700}) {
  var best = _wrapped(text, size, room, most, weight);
  // Lines of about the same length, instead of one word alone in the last one.
  for (var r = room * .95; best.length > 1 && r > room * .5; r -= room * .05) {
    final next = _wrapped(text, size, r, 99, weight);
    if (next.length > best.length || next.join(' ') != text.trim().split(RegExp(r'\s+')).join(' ')) break;
    best = next;
  }
  return best;
}

List<String> _wrapped(String text, double size, double room, int most, FontWeight weight) {
  double wide(String s) => wordWidth(s, size, weight);
  String cut(String s) {
    var all = s.characters;
    while (all.isNotEmpty && wide('$all…') > room) {
      all = all.skipLast(1);
    }
    return '${'$all'.trimRight()}…';
  }

  final out = <String>[];
  var line = '';
  void put(String part, String gap) {
    if (line.isEmpty) {
      line = part;
    } else if (wide('$line$gap$part') <= room) {
      line = '$line$gap$part';
    } else {
      out.add(line);
      line = part;
    }
    while (wide(line) > room && line.characters.length > 1) {
      var head = line.characters;
      while (head.length > 1 && wide('$head') > room) {
        head = head.skipLast(1);
      }
      out.add('$head');
      line = '${line.characters.skip(head.length)}';
    }
  }

  for (final part in text.trim().split(RegExp(r'\s+'))) {
    put(part, ' ');
  }
  if (line.isNotEmpty) out.add(line);
  if (out.length <= most) return out;
  return [...out.take(most - 1), cut(out.skip(most - 1).join(' '))];
}

/// The outline of a button in whole art pixels: round ends in steps. [inset] pixels further in.
List<Rect> capsuleRows(int w, int h, {int inset = 0, int round = 22}) {
  final r = min(round, h ~/ 2).toDouble(), rr = r - inset;
  return [
    for (var y = inset; y < h - inset; y++)
      () {
        final dy = y < r ? r - y - .5 : max(0.0, y + .5 - (h - r)), x = (r - sqrt(max(0, rr * rr - dy * dy))).roundToDouble();
        return Rect.fromLTRB(x, y.toDouble(), w - x, y + 1.0);
      }(),
  ];
}

/// The button of the originals: ink with a hard shadow, sitting down on it when it is held. [ring] is the line round it
/// while the keyboard is on it.
void capsule(Canvas c, List<Rect> rows, Color ink, {required Color shade, bool down = false, int drop = 4, Color? ring}) {
  final line = flat(ink)..isAntiAlias = false, dark = flat(shade)..isAntiAlias = false, dy = down ? drop.toDouble() : 0.0;
  if (ring != null) {
    final light = flat(ring)..isAntiAlias = false;
    for (final (y, r) in rows.indexed) {
      c.drawRect(r.inflate(2).translate(0, dy), light);
      if (!down && y > rows.length - 8) c.drawRect(r.inflate(2).translate(0, drop.toDouble()), light);
    }
  }
  if (!down) {
    for (final r in rows) {
      c.drawRect(r.translate(0, drop.toDouble()), dark);
    }
  }
  for (final r in rows) {
    c.drawRect(r.translate(0, dy), line);
  }
}

Path rowsPath(Iterable<Rect> rows, [Offset by = Offset.zero]) {
  final p = Path();
  for (final r in rows) {
    p.addRect(r.shift(by));
  }
  return p;
}

/// Many single pixels at once, each colour in one call.
class Dots {
  final _all = <int, List<double>>{};
  void add(num x, num y, int color) => (_all[color] ??= [])
    ..add(x + .5)
    ..add(y + .5);
  void draw(Canvas c) {
    for (final e in _all.entries) {
      c.drawRawPoints(
          PointMode.points,
          Float32List.fromList(e.value),
          Paint()
            ..color = Color(e.key)
            ..strokeWidth = 1
            ..isAntiAlias = false);
    }
  }
}

const _bayer = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5];

/// The 4 by 4 pattern where two tones meet, from 0 to 1.
double bayer(int x, int y) => (_bayer[(y & 3) * 4 + (x & 3)] + .5) / 16;

/// Smoke without a blur: soft from the start.
void smoke(Soft s, num x, num y, num r, int color, double a) {
  if (a <= 0) return;
  s.glow(x, y, r * 1.5, color, min(1, a * 1.5));
}

/// [draw] with the light of [lamps] on it, and [rims] on its edges: which way they look, and the light there. [more] is
/// painted into the light itself.
void lit(Soft s, int w, int h, int ambient, List<Lamp> lamps, void Function(Soft s) draw, {List<(double dx, double dy, Lamp light)> rims = const [], void Function(Soft s)? more}) {
  final own = Soft.layer(w, h, draw), all = Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble());
  final done = Soft.layer(w, h, (s) {
    s
      ..show(own)
      ..shine(all, ambient, lamps, more: more);
    for (final (dx, dy, (x, y, r, color, a)) in rims) {
      if (a > 0) s.rim(own, dx, dy, s.rad(x, y, r, [Soft.thin(color, a), Soft.thin(color, a * .6), Soft.thin(color, 0)]));
    }
  });
  s.show(done);
  own.dispose();
  done.dispose();
}

/// Square chips of [px] that fly off [at] and fall, always on whole art pixels.
void chips(Fx fx, Offset at, double px, List<int> colors, {int n = 14, Offset v = const Offset(0, -110), double wide = 80, double grav = 210}) {
  for (var i = 0; i < fx.some(n); i++) {
    final way = v + Offset(rnd(-wide, wide), rnd(-50, 50)), a = i % 4 == 0 ? 2 : 1, from = at + Offset(rnd(-6, 6), rnd(-6, 6)) * px, tone = flat(Color(colors[i % colors.length]))..isAntiAlias = false;
    fx.add(rnd(.5, 1), (c, k, t) {
      final x = from.dx + way.dx * t, y = from.dy + way.dy * t + grav * t * t, s = px * (k > .75 ? 1 : a);
      c.drawRect(Rect.fromLTWH((x / px).round() * px, (y / px).round() * px, s, s), tone);
    }, loud: a == 1);
  }
}

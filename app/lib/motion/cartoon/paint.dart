// What the cartoon controls are drawn with: painted layers, limbs of ink and the marks round them.
//
// Ported from Rubber Hose UI, Copyright (c) 2026 Justin Finkelman, MIT licence. Names, arguments and numbers are those of
// its core.js, so its calls can be copied over. Its drawings are 300 wide; scale the canvas and use its numbers.
import 'dart:math';

import '../art.dart';
import '../kit.dart';

export '../art.dart';
export '../signs.dart';

/// The brown of the painted outlines. Lines drawn beside them have to be the same.
const toonInk = Color(0xFF251D16);

/// Film runs at 24 drawings a second. Words and effects count in twelfths.
const fps = 24;

/// Everything alive bounces to one beat, 2.1 to the second: 0, 1, 0. [ph] shifts somebody off it.
double beat(double t, [double ph = 0]) => sin(pi * (t * 2.1 + ph)).abs();

/// A spring that has just been let go: 1 at 0, ringing down to 0. [k] counts drawings.
double ringing(double k, [double life = 14, double w = .95, double d = 3.4]) => k < 0 || k > life ? 0 : exp(-k / d) * cos(k * w);

double easeInOut(double t) => t < .5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2;

/// The same number for the same [n], for what must not change between two frames.
double hash(double n) {
  final s = sin(n * 127.1 + 311.7) * 43758.5453;
  return s - s.floor();
}

/// The eyes of a painted face, in the pixels of its picture: middle, radii and lean of both, what lies in front of them
/// (nose and cheeks), how high they look in the painting, and the skin that a lid is made of.
class _Face {
  const _Face(this.white, this.skin, this.eyes, {this.over = const [], this.high = 0, this.amber});
  final Color white, skin;
  final Color? amber;
  final List<(double, double, double, double, double)> eyes;
  final List<(double, double, double, double)> over;
  final double high;
}

const _faces = {
  'bop-0': _Face(Color(0xFFFAE2BF), Color(0xFF9F80F8), [(198.7, 123.8, 32.5, 52.3, -.09), (270.3, 117.7, 26, 52.3, -.08)], over: [(253.7, 178.7, 29, 27.3)], high: .15),
  'box-0': _Face(Color(0xFFF8E5C7), Color(0xFFF8DDAE), [(102.5, 71.8, 20.7, 28.9, .12), (156, 68.4, 16.3, 26.3, -.16)], over: [(137.5, 94, 8.8, 6.8)], high: -.8),
  'radio-0': _Face(Color(0xFFF7E3C4), Color(0xFF9088C8), [(64.9, 63.8, 20.3, 30, .03), (104.2, 58.3, 17.3, 29.4, -.15)], over: [(96, 86.8, 10.7, 8.4), (60, 99.5, 14, 9.8)], high: -.55, amber: Color(0xFFDDA44A)),
  'tab-0': _Face(Color(0xFFFAEEDA), Color(0xFFF7DBA2), [(111.6, 35, 13.2, 17.6, -.14), (146.5, 34, 11.6, 16.6, -.12)], over: [(138.5, 49, 8, 6.7), (104, 58, 14, 11), (156, 56, 9.5, 10)], high: -.2),
  'toaster-0': _Face(Color(0xFFF8E4C9), Color(0xFFD2C4BC), [(154, 127.2, 26, 42.6, .19), (231.8, 127.8, 24.4, 41.4, .13)], over: [(195.3, 167.4, 19.3, 15.3), (142, 186, 25, 19.5), (245, 186, 25, 19.5)]),
  'trombone': _Face(Color(0xFFF8DFBD), Color(0xFFFDBC43), [(105, 163, 24, 33, -.3), (153, 152, 17.5, 29, -.33)], over: [(106, 218, 32.5, 32.5), (153.5, 187.5, 13.6, 13.6)]),
  'bulb-1': _Face(Color(0xFFF9E3BF), Color(0xFFFBE8AC), [(85.2, 87.7, 19.5, 31.3, -.04), (137.5, 86.4, 17.8, 31.6, -.13)], over: [(125, 114, 12.4, 9.5), (82, 124, 17, 10.8)]),
};

/// Where somebody looks: from -1 to 1 both ways, and [home] is how he was painted. It follows a finger or a mouse, comes
/// back by itself, and now and then the lids come down.
class Gaze {
  static const home = Offset(1, 0);
  final _x = Spring(1, 380, 27), _y = Spring(0, 380, 27), _lid = Spring(0, 1500, 60);
  double _shut = 0;

  Offset get at => Offset(_x.x, _y.x);
  double get lid => clamp01(_lid.x);
  bool get rests => _x.rests && _y.rests && _lid.rests && _shut <= 0;

  /// From a face at [from] to a point at [to]. Something [far] away or further is looked at from the corner of the eye.
  void watch(Offset from, Offset to, [double far = 90]) {
    final d = (to - from) / far, l = max(1.0, d.distance);
    _x.to = d.dx / l;
    _y.to = d.dy / l;
  }

  void rest() {
    _x.to = home.dx;
    _y.to = home.dy;
  }

  void blink([double seconds = .09]) => _shut = seconds;
  void step(double dt) {
    _shut = max(0, _shut - dt);
    _lid.to = _shut > 0 ? 1 : 0;
    for (final s in [_x, _y, _lid]) {
      s.step(dt);
    }
  }
}

/// How a drawing of [page] fits into the room there is, no wider than [most].
Size toonSize(BoxConstraints room, Size page, {double most = 260}) => page * min(min(room.maxWidth, most) / page.width, room.maxHeight / page.height);

/// How each glove is held, and whether it shows the inside of the hand.
const _gloves = {'palm': (Offset(.42, .9), true), 'glove': (Offset(.42, .9), false), 'fist': (Offset(.47, .9), true), 'knuckle': (Offset(.42, .9), false)};

/// One frame of a cartoon. On a dark page the whole of it is drawn twice: first the cream sticker that all parts lie on,
/// then the parts, so a limb never gets a rim where it goes behind a body. [Toon.draw] does that.
class Toon {
  Toon._(this.c, this.art, this.edge, this.dark);
  final Canvas c;
  final Art art;

  /// How far the sticker reaches out, while it is drawn. 0 for the picture itself.
  final double edge;
  final bool dark;
  bool get under => edge > 0;

  /// [draw] must draw the same both times. [edge] is in the units of the canvas, before its scale.
  static void draw(Canvas c, Art art, {required bool dark, double edge = 2.6, required void Function(Toon t) draw}) {
    if (!art.ready) return;
    if (dark) draw(Toon._(c, art, edge, dark));
    draw(Toon._(c, art, 0, dark));
  }

  /// For marks that stand on the page by themselves.
  Color get mark => dark ? Art.cream : toonInk;

  /// Runs [paint] only for the picture, not for the sticker.
  void over(void Function() paint) => under ? null : paint();

  /// A layer [width] wide with its anchor on [x], [y], turned and squashed about it.
  void place(String name, double x, double y, double width, {double rot = 0, double sx = 1, double sy = 1, double? ax, double? ay, bool flip = false, FxRole? role}) {
    final a = art.drawing(name).anchor;
    art.place(c, name, Offset(x, y), width, turn: rot, sx: sx, sy: sy, anchor: Offset(ax ?? a.dx, ay ?? a.dy), flip: flip, role: role, edge: edge);
  }

  static final _masks = <String, Path>{};

  /// Turns the eyes of a layer that was put down with [place] and the same numbers to where [gaze] looks.
  void eyes(String name, double x, double y, double width, Gaze gaze, {double rot = 0, double sx = 1, double sy = 1, double? ax, double? ay}) {
    final way = gaze.at, lid = gaze.lid;
    if (under || (lid < .02 && (way - Gaze.home).distance < .02)) return;
    final f = _faces[name]!, d = art.drawing(name), own = d.own.contains(art.role), tint = own ? null : d.tint[art.role], s = width / d.size.width;
    Paint fill(Color color) => flat(color)..colorFilter = tint;
    c
      ..save()
      ..translate(x, y)
      ..rotate(rot)
      ..scale(sx * s, sy * s)
      ..translate(-d.size.width * (ax ?? d.anchor.dx), -d.size.height * (ay ?? d.anchor.dy));
    if (f.over.isNotEmpty) {
      c.clipPath(_masks[name] ??= f.over.fold(Path()..addRect(Offset.zero & d.size), (all, o) => Path.combine(PathOperation.difference, all, Path()..addOval(Rect.fromCenter(center: Offset(o.$1, o.$2), width: o.$3 * 2, height: o.$4 * 2)))));
    }
    for (final (ex, ey, rx, ry, lean) in f.eyes) {
      final oval = Path()..addOval(Rect.fromCenter(center: Offset.zero, width: rx * 2, height: ry * 2)), px = rx * .6, py = ry * .74;
      c
        ..save()
        ..translate(ex, ey)
        ..rotate(lean)
        ..clipPath(oval)
        ..drawPath(oval, fill(f.white))
        ..save()
        ..translate(way.dx * rx * .5, (way.dy + (1 - way.dy.abs()) * f.high) * ry * .3)
        ..drawOval(Rect.fromCenter(center: Offset.zero, width: px * 2, height: py * 2), flat(toonInk))
        ..drawPath(poly([Offset(-px * 1.15, -py * .3), Offset(px * .08, py * .02), Offset(-px * 1.15, py * .4)]), fill(f.white))
        ..restore();
      if (lid > .02) {
        final low = lerp(-ry * 1.1, ry * .8, lid), edge = Path()
          ..moveTo(-rx * 1.1, low - ry * .26)
          ..quadraticBezierTo(0, low + ry * .3, rx * 1.1, low - ry * .26);
        c
          ..drawPath(Path.from(edge)..lineTo(rx * 1.1, -ry * 1.2)..lineTo(-rx * 1.1, -ry * 1.2)..close(), fill(own ? f.amber ?? f.skin : f.skin))
          ..drawPath(edge, pen(toonInk, rx * .2));
      }
      c.restore();
    }
    c.restore();
  }

  void line(Path path, double width) => c.drawPath(path, under ? pen(Art.cream, width + edge * 2) : pen(toonInk, width));

  /// A shape with an ink line round it.
  void shape(Path path, Color fill, {double lw = 2.4}) {
    if (under) return c.drawPath(path, pen(Art.cream, lw + edge * 2));
    c
      ..drawPath(path, flat(fill))
      ..drawPath(path, pen(toonInk, lw));
  }

  /// A limb: an ink line that sags sideways by [sag]. Answers the way it points where it arrives. With [to] it bends so
  /// that it arrives pointing that way, straight into a cuff.
  double hose(double x0, double y0, double x1, double y1, {double sag = 0, double w = 7, double? to}) {
    final dx = x1 - x0, dy = y1 - y0, l = max(.01, sqrt(dx * dx + dy * dy)), cx = (x0 + x1) / 2 - dy / l * sag, cy = (y0 + y1) / 2 + dx / l * sag;
    final a = to ?? atan2(y1 - cy, x1 - cx), k = max(12, l) * .36;
    line(Path()
      ..moveTo(x0, y0)
      ..cubicTo(x0 + (cx - x0) * .67, y0 + (cy - y0) * .67, x1 - cos(a) * k, y1 - sin(a) * k, x1, y1), w);
    return a;
  }

  /// A glove whose cuff is at [x], [y] and whose fingers point along [ang]. [inward] is 1 for the hand on the viewer's
  /// left and -1 for the one on the right, so the thumb is always where it belongs.
  void hand(String kind, double x, double y, double ang, {double w = 30, double inward = 1}) {
    final (at, inside) = _gloves[kind]!;
    place(kind, x, y, w, rot: ang + pi / 2, ax: at.dx, ay: at.dy, flip: (inward > 0) != inside);
  }

  /// An arm without its hand. Answers the way the hand should point. Draw it before the body, so that it comes out from
  /// behind; then the body, then [hand].
  double reach(double x0, double y0, double x1, double y1, {double sag = 0, double w = 30, double turn = 0, double? to, double? lw}) {
    final dx = x1 - x0, dy = y1 - y0, l = max(.01, sqrt(dx * dx + dy * dy)), cx = (x0 + x1) / 2 - dy / l * sag, cy = (y0 + y1) / 2 + dx / l * sag;
    return hose(x0, y0, x1, y1, sag: sag, w: lw ?? (w * .25).clamp(4.2, 11), to: to ?? atan2(y1 - cy, x1 - cx) + turn);
  }

  /// An arm and its hand. [turn] swings the hand away from the way the arm would arrive, and the arm bends after it.
  void arm(String kind, double x0, double y0, double x1, double y1, {double sag = 0, double w = 30, double turn = 0, double? to, double? lw, double? inward}) =>
      hand(kind, x1, y1, reach(x0, y0, x1, y1, sag: sag, w: w, turn: turn, to: to, lw: lw), w: w, inward: inward ?? (x0 >= x1 ? 1 : -1));

  /// A leg that goes into a shoe: in front of the back of its collar, behind the front. [dir] is 1 for a toe that points
  /// to the right.
  void leg(double x0, double y0, double x1, double y1, {double sag = 0, double w = 36, double dir = 1, double rot = 0, double? lw}) {
    final hy = y1 - 3, r = rot * dir, hole = art.drawing('shoe').spot('hole'), rx = w * hole.width, ry = w * hole.height;
    place('shoe', x1, hy, w, rot: r, flip: dir < 0);
    final mouth = Path()
      ..addRect(const Rect.fromLTRB(-400, -400, 400, 0))
      ..addOval(Rect.fromCenter(center: Offset.zero, width: rx * 2, height: ry * 2));
    c.save();
    if (!under) c.clipPath(mouth.transform((Matrix4.translationValues(x1, hy, 0)..rotateZ(r)).storage));
    hose(x0, y0, x1, hy + (under ? -2 : 1), sag: sag, w: min(lw ?? (w * .2).clamp(4.2, 9.0), rx * 2 - 1.6), to: pi / 2 + (x1 - x0) * .004);
    c.restore();
  }

  /// Short strokes round a point: this has just happened.
  void ticks(double x, double y, int n, double r0, double r1, {double a0 = 0, double a1 = tau, double lw = 2.4, double seed = 0, Color? color}) {
    if (under) return;
    final path = Path();
    for (var i = 0; i < n; i++) {
      final a = lerp(a0, a1, n == 1 ? .5 : i / (a1 - a0 >= tau - .01 ? n : n - 1)) + (hash(i * 3.7 + seed) - .5) * .12, k = .8 + hash(i * 9.1 + seed) * .4;
      final p = Offset(x + cos(a) * r0, y + sin(a) * r0), q = Offset(x + cos(a) * (r0 + (r1 - r0) * k), y + sin(a) * (r0 + (r1 - r0) * k));
      path
        ..moveTo(p.dx, p.dy)
        ..lineTo(q.dx, q.dy);
    }
    c.drawPath(path, pen(color ?? mark, lw));
  }

  /// [n] copies of a layer thrown out from a point, [k] from 0 to 1 over the life of the throw. They leave by shrinking.
  void burst(String name, double x, double y, double k, int n, {double r0 = 14, double r1 = 70, double size = 24, double a0 = -pi, double a1 = 0, double seed = 0, double spin = 1, double drop = 0}) {
    if (k < 0 || k >= 1) return;
    for (var j = 0; j < n; j++) {
      final a = lerp(a0, a1, (j + .5) / n) + (hash(j * 5.3 + seed) - .5) * .3, r = lerp(r0, r1 * (.75 + hash(j * 2.1 + seed) * .5), out(k));
      place(name, x + cos(a) * r, y + sin(a) * r + drop * k * k, size * (k < .5 ? 1 : 2 - 2 * k), rot: (hash(j + seed) - .5 + k * spin) * 1.2, ax: .5, ay: .5);
    }
  }

  /// Blots of ink that fly off a hit, [k] from 0 to 1.
  void blots(double x, double y, double k, {int n = 8, double r = 34, double far = 26, double seed = 0}) {
    if (under || k < 0 || k >= 1) return;
    for (var i = 0; i < n; i++) {
      final a = hash(i * 3.3 + seed) * tau, d = r + out(k) * (far + hash(i * 7.7 + seed) * far * 1.3), s = (2.2 + hash(i * 1.9 + seed) * 3.2) * (1 - k);
      c
        ..save()
        ..translate(x + cos(a) * d, y + sin(a) * d * .85 + k * k * 16)
        ..rotate(a)
        ..drawOval(Rect.fromCenter(center: Offset.zero, width: s * 2, height: s * 1.44), flat(mark))
        ..restore();
    }
  }

  /// Three z that rise from somebody asleep.
  void snore(double x, double y, double t, {int n = 3, double size = 13, double far = 22, bool still = false}) {
    if (under) return;
    for (var j = 0; j < n; j++) {
      final q = still ? j / n : (t * .5 + j / n) % 1, s = (size + q * size * .7) * (q > .8 ? (1 - q) * 5 : 1) * .5, at = Offset(x + q * far * 1.15 + sin(q * 6) * 1.2, y - q * far);
      if (s < .5) continue;
      c.drawPath(
          Path()
            ..moveTo(at.dx - s * .6, at.dy - s * .6)
            ..lineTo(at.dx + s * .6, at.dy - s * .6)
            ..lineTo(at.dx - s * .6, at.dy + s * .6)
            ..lineTo(at.dx + s * .6, at.dy + s * .6),
          pen(mark, s * .3));
    }
  }

  static final _hand = T.titleL.copyWith(fontWeight: FontWeight.w700, letterSpacing: 0);

  /// Letters in the slot of a layer that was put down with [place] and the same numbers.
  void write(String name, String key, String text, double x, double y, double width, {double rot = 0, double sx = 1, double sy = 1, double? ax, double? ay, Color? color, double least = 5}) {
    if (under) return;
    final d = art.drawing(name), h = width / d.aspect;
    c
      ..save()
      ..translate(x, y)
      ..rotate(rot)
      ..scale(sx, sy);
    art.write(c, name, key, text, Rect.fromLTWH(-width * (ax ?? d.anchor.dx), -h * (ay ?? d.anchor.dy), width, h), color: color, style: _hand, least: least);
    c.restore();
  }
}

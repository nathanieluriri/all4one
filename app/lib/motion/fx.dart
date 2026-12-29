// Flat two-tone drawings with a dark line, thrown onto sheets that one clock moves on.
//
// Ported from Sakuga VFX, Copyright (c) 2026 Justin Finkelman, MIT licence. Names, arguments and numbers are those of
// its core.js, so its calls can be copied over. All sizes and speeds of an [Fx] grow with its [Fx.scale].
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../theme/tokens.dart';
import 'stage.dart';
import 'words.dart';

export 'fx_big.dart';

// ---------------------------------------------------------------- colours

/// Two tones and a line: [fill] is the light tone, [shade] the other, [deep] the third face of a solid, [line] draws
/// around soft things and [ink] around hard ones, [accent] is for ticks, needles and stars.
class FxColors {
  const FxColors(this.fill, this.shade, this.deep, this.line, this.accent, this.ink, this.word, this.edge, {this.night = false});
  final Color fill, shade, deep, line, accent, ink, word, edge;
  final bool night;

  /// For strokes that stand on the page by themselves: ink would vanish on a dark one.
  Color get bare => night ? accent : ink;
}

enum FxRole {
  read(
    FxColors(Color(0xFFF2F1F6), Color(0xFFA98BFF), Color(0xFF6E48DB), Color(0xFF2F1D66), Color(0xFFC9B5FF), Color(0xFF1E1640), Color(0xFFF2F1F6), Color(0xFF6E48DB), night: true),
    FxColors(Color(0xFFFFFFFF), Color(0xFFD3C4FF), Color(0xFFA98BFF), Color(0xFF4A2BA8), Color(0xFF6E48DB), Color(0xFF1E1640), Color(0xFF1E1640), Color(0xFFFFFFFF)),
  ),
  listen(
    FxColors(Color(0xFFFFF6E3), Color(0xFFFFC15C), Color(0xFFC47F17), Color(0xFF3A2604), Color(0xFFFFD58A), Color(0xFF3A2604), Color(0xFFFFF6E3), Color(0xFFC47F17), night: true),
    FxColors(Color(0xFFFFFDF6), Color(0xFFFFD58A), Color(0xFFF5A524), Color(0xFF7A4E08), Color(0xFFC47F17), Color(0xFF3A2604), Color(0xFF3A2604), Color(0xFFFFFFFF)),
  ),
  danger(
    FxColors(Color(0xFFFFF1F0), Color(0xFFFF7A7A), Color(0xFFC22F3A), Color(0xFF4A0F16), Color(0xFFFFB0AE), Color(0xFF3A0B11), Color(0xFFFFF1F0), Color(0xFFC22F3A), night: true),
    FxColors(Color(0xFFFFFFFF), Color(0xFFFFC4C2), Color(0xFFFF7A7A), Color(0xFF8E1D26), Color(0xFFD93A40), Color(0xFF3A0B11), Color(0xFF3A0B11), Color(0xFFFFFFFF)),
  ),
  done(
    FxColors(Color(0xFFEFFFF6), Color(0xFF5BD69B), Color(0xFF1F9A62), Color(0xFF0B3B25), Color(0xFFA8F0CB), Color(0xFF0B3B25), Color(0xFFEFFFF6), Color(0xFF1F9A62), night: true),
    FxColors(Color(0xFFFFFFFF), Color(0xFFB5EFD0), Color(0xFF5BD69B), Color(0xFF125C3A), Color(0xFF1F9A62), Color(0xFF0B3B25), Color(0xFF0B3B25), Color(0xFFFFFFFF)),
  );

  const FxRole(this._night, this._day);
  final FxColors _night, _day;
  FxColors colors(A4Colors c) => c.dark ? _night : _day;

  /// The app's own colour for this role, for the parts of a control that stay.
  Color main(A4Colors c) => switch (this) { read => c.accent, listen => c.listen, danger => c.error, done => c.success };
  Color onMain(A4Colors c) => switch (this) { read => c.onAccent, listen => A4Colors.night.inverse, _ => c.dark ? A4Colors.night.inverse : const Color(0xFFFFFFFF) };
  Color box(A4Colors c) => switch (this) { read => c.accentBox, listen => c.listenBox, _ => Color.alphaBlend(main(c).withValues(alpha: .22), c.surface2) };
  Color onBox(A4Colors c) => switch (this) { read => c.onAccentBox, listen => c.onListenBox, _ => c.text };
}

// ---------------------------------------------------------------- numbers

const tau = pi * 2;
double rnd(double a, [double? b]) => b == null ? stage.random.nextDouble() * a : a + stage.random.nextDouble() * (b - a);
double clamp01(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);
double lerp(double a, double b, double t) => a + (b - a) * t;
double inn(double t) => t * t * t;
double out(double t) => 1 - inn(1 - t);
double back(double t) => 1 + 2.70158 * inn(t - 1) + 1.70158 * (t - 1) * (t - 1);

/// 1 until [from], then down to 0 at the end of its life.
double fall(double k, double from) => 1 - inn(clamp01((k - from) / (1 - from)));

/// How far [n] is from [a] to [b].
double span(double n, double a, double b) => clamp01((n - a) / (b - a));

// ---------------------------------------------------------------- flat shapes

Paint flat(Color color) => Paint()..color = color;

/// Never ask for a width of 0: a canvas on the web draws nothing then, but here it is a hairline.
Paint pen(Color color, double width, {bool round = true}) => Paint()
  ..color = color
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeCap = round ? StrokeCap.round : StrokeCap.butt
  ..strokeJoin = round ? StrokeJoin.round : StrokeJoin.miter;

Offset polar(double a, double r) => Offset.fromDirection(a, r);
Path poly(List<Offset> points) => Path()..addPolygon(points, true);

/// A two-tone shape: its line, its shade, and on top its light part, moved towards the light.
void cel(Canvas c, Path path, FxColors p, {double lw = 1.5, Offset light = const Offset(-2.1, -3), Color? fill, Color? shade, Color? line}) {
  c
    ..drawPath(path, pen(line ?? p.line, lw * 2))
    ..drawPath(path, flat(shade ?? p.shade))
    ..save()
    ..clipPath(path)
    ..translate(light.dx, light.dy)
    ..drawPath(path, flat(fill ?? p.fill))
    ..restore();
}

/// Circles melted into one cloud. [curls] says how many of them get a crease, and how big it is.
void cloud(Canvas c, List<(Offset, double)> lobes, FxColors p, {double lw = 1.5, required Offset light, Color? line, int curls = 0, double curl = 1, double from = -2.45, double sweep = 2, double pen2 = 1.4, double least = 5}) {
  final all = Path(), creases = Path();
  for (final (i, (at, r)) in lobes.indexed) {
    if (r <= .3) continue;
    all.addOval(Rect.fromCircle(center: at, radius: r));
    if (i < curls && r > least) creases.addArc(Rect.fromCircle(center: at, radius: r * curl), from, sweep);
  }
  cel(c, all, p, lw: lw, light: light, line: line);
  if (curls > 0) c.drawPath(creases, pen(p.line, pen2));
}

/// The cloud of the small puffs. The size of the first circle sets how far the light part is moved.
void blob(Canvas c, List<(Offset, double)> lobes, FxColors p, {double lw = 1.5, double lx = -1, bool arcs = false, double deep = 1}) {
  final r = lobes.first.$2 * deep;
  cloud(c, lobes, p, lw: lw, light: Offset(lx * r * .2, -r * .26), curls: arcs ? 99 : 0, from: -2.7, sweep: 2.2, pen2: lw * .75, least: 3);
}

/// A sparkle with four points round the origin.
Path spark(double r, {double wide = .72, double waist = .16}) {
  final q = r * waist, w = r * wide;
  return Path()
    ..moveTo(0, -r)
    ..quadraticBezierTo(q, -q, w, 0)
    ..quadraticBezierTo(q, q, 0, r)
    ..quadraticBezierTo(-q, q, -w, 0)
    ..quadraticBezierTo(-q, -q, 0, -r)
    ..close();
}

/// A star with [n] points, every second corner at [inner] of [r].
Path star(double r, {int n = 5, double inner = .44, double turn = -pi / 2}) => poly([for (var i = 0; i < n * 2; i++) polar(turn + i / (n * 2) * tau, i.isOdd ? r * inner : r)]);

/// A drop that flies along [angle]: a round head and a tail [tail] times as long.
void drop(Canvas c, Offset at, double angle, double r, FxColors p, {double lw = 1, double tail = 2.6, Color? line}) {
  final d = Path()
    ..moveTo(-r * tail, 0)
    ..quadraticBezierTo(-r * .6, -r * 1.05, r * .5, -r * .9)
    ..arcTo(Rect.fromCircle(center: Offset(r * .4, 0), radius: r * .95), -1.4, 2.8, false)
    ..quadraticBezierTo(-r * .6, r * 1.05, -r * tail, 0);
  c
    ..save()
    ..translate(at.dx, at.dy)
    ..rotate(angle);
  cel(c, d, p, lw: lw, light: Offset(-r * .33, -r * .47), line: line);
  c.restore();
}

/// The impact frame, for an [ImageFiltered]: only two colours are left, and light and dark have changed places.
ui.ImageFilter impact(FxColors p) {
  const gain = 3.0, grey = [.2126 * gain, .7152 * gain, .0722 * gain, 0.0, (.5 - gain / 2) * 255];
  List<double> row(double light, double dark) => [dark - light, 0, 0, 0, light * 255];
  return ui.ImageFilter.compose(
    outer: ColorFilter.matrix([...row(p.fill.r, p.ink.r), ...row(p.fill.g, p.ink.g), ...row(p.fill.b, p.ink.b), 0, 0, 0, 1, 0]),
    inner: const ColorFilter.matrix([...grey, ...grey, ...grey, 0, 0, 0, 1, 0]),
  );
}

// ---------------------------------------------------------------- solids

typedef P3 = (double, double, double);

class Mesh {
  const Mesh(this.points, this.faces);
  final List<P3> points;
  final List<List<int>> faces;
}

const cubeMesh = Mesh(
  [(-1, -1, -1), (1, -1, -1), (1, 1, -1), (-1, 1, -1), (-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1)],
  [[0, 1, 2, 3], [4, 7, 6, 5], [0, 4, 5, 1], [2, 6, 7, 3], [0, 3, 7, 4], [1, 5, 6, 2]],
);
const stumpMesh = Mesh(
  [(-.64, -.82, -.64), (.64, -.82, -.64), (.64, -.82, .64), (-.64, -.82, .64), (-1.04, .92, -1.04), (1.04, .92, -1.04), (1.04, .92, 1.04), (-1.04, .92, 1.04)],
  [[0, 1, 2, 3], [4, 7, 6, 5], [0, 4, 5, 1], [1, 5, 6, 2], [2, 6, 7, 3], [3, 7, 4, 0]],
);
const pyramidMesh = Mesh(
  [(.06, -1.25, .04), (-.98, .72, -.92), (.96, .72, -.92), (.96, .72, .94), (-.98, .72, .94)],
  [[1, 4, 3, 2], [0, 1, 2], [0, 2, 3], [0, 3, 4], [0, 4, 1]],
);

P3 _turned(P3 v, P3 by) {
  var (x, y, z) = v;
  var (s, c) = (sin(by.$1), cos(by.$1));
  (y, z) = (y * c - z * s, y * s + z * c);
  (s, c) = (sin(by.$2), cos(by.$2));
  (x, z) = (x * c + z * s, z * c - x * s);
  (s, c) = (sin(by.$3), cos(by.$3));
  return (x * c - y * s, x * s + y * c, z);
}

P3 _less(P3 a, P3 b) => (a.$1 - b.$1, a.$2 - b.$2, a.$3 - b.$3);
P3 _cross(P3 a, P3 b) => (a.$2 * b.$3 - a.$3 * b.$2, a.$3 * b.$1 - a.$1 * b.$3, a.$1 * b.$2 - a.$2 * b.$1);

/// A turn that never shows a face straight on.
double askew() => (stage.random.nextBool() ? 1 : -1) * rnd(.45, 1.05) + (stage.random.nextBool() ? 0 : pi);

/// A solid in flat tones, by how much light each face gets. [eye] is how far away the reader is, for solids that come
/// closer by [near].
void solid(Canvas c, Offset at, Mesh mesh, P3 size, P3 turn, FxColors p, double lw, {double eye = 0, double near = 0, bool accent = false}) {
  final v = [for (final q in mesh.points) _turned((q.$1 * size.$1, q.$2 * size.$2, q.$3 * size.$3), turn)];
  final seen = <(double, List<int>)>[];
  for (final f in mesh.faces) {
    final (nx, ny, nz) = _cross(_less(v[f[1]], v[f[0]]), _less(v[f[2]], v[f[0]]));
    var (mx, my, mz) = (0.0, 0.0, 0.0);
    for (final i in f) {
      mx += v[i].$1 / f.length;
      my += v[i].$2 / f.length;
      mz += v[i].$3 / f.length;
    }
    // The way the face looks: away from the middle of the solid.
    final l = sqrt(nx * nx + ny * ny + nz * nz) * (nx * mx + ny * my + nz * mz < 0 ? -1 : 1);
    if (l == 0) continue;
    final x = nx / l, y = ny / l, z = nz / l;
    // A solid without hollows needs no sorting by depth: the faces that look at the reader never overlap.
    if (eye > 0 ? z * (eye - mz - near) <= x * mx + y * my : z <= .04) continue;
    seen.add((-.52 * x - .68 * y + .52 * z, f));
  }
  if (seen.isEmpty) return;
  seen.sort((a, b) => b.$1.compareTo(a.$1));
  final n = seen.length, first = seen.first.$1, line = pen(p.ink, lw * (eye > 0 ? (eye / max(60, eye - near)).clamp(.72, 1.48) : 1));
  for (final (i, (light, f)) in seen.indexed) {
    final tone = accent
        ? (i == 0 ? p.fill : p.accent)
        : i == 0
            ? (light > (n == 1 ? .15 : n == 2 ? .05 : -.1) ? p.fill : p.shade)
            : n == 2
                ? (light < -.15 || first <= .05 ? p.deep : p.shade)
                : (i == n - 1 || light < -.25 ? p.deep : light > .36 ? p.fill : p.shade);
    final face = poly([for (final q in f) at + Offset(v[q].$1, v[q].$2) * (eye > 0 ? eye / max(46, eye - v[q].$3 - near) : 1)]);
    c
      ..drawPath(face, flat(tone))
      ..drawPath(face, line);
  }
}

/// Turning is drawn 16 times a second, like animation on paper, while the way through the air stays smooth.
double onTwos(double t, [double rate = 16]) => (t * rate).floor() / rate;
P3 spun(P3 from, P3 spin, double t) => (from.$1 + spin.$1 * t, from.$2 + spin.$2 * t, from.$3 + spin.$3 * t);

// ---------------------------------------------------------------- effects

/// Throws drawings onto a sheet in one set of colours. This class has the small pieces that every control uses,
/// fx_big.dart the big ones.
class Fx {
  const Fx(this.layer, this.p, [this.power = 1, this.calm = false]);
  final Sheet layer;
  final FxColors p;

  /// How big this reaction is, see [FxControl.strike].
  final double power;

  /// Whether it is inside a [Calm].
  final bool calm;

  /// What sizes and speeds are multiplied with.
  double get scale => power * stage.strength.size;
  bool get _loud => stage.strength.loud && !calm;

  /// How many of [n] are thrown now.
  int some(int n) => max(1, (n * stage.strength.count * (stage.half ? .5 : 1) * min(1, .4 + power * .6)).round());

  Fx sized(double by) => Fx(layer, p, power * by, calm);
  Fx dyed(FxColors colors) => Fx(layer, colors, power, calm);

  /// Your own piece. Big ones say [loud], so that Calm leaves them out.
  void add(double life, Draw draw, {bool loud = false}) {
    if (!loud || _loud) layer.add(life, draw);
  }

  /// A blade or a burst of your own: loud, and gone as soon as the next reaction has one.
  void cut(double life, Draw draw) {
    if (_loud) layer.cut(life, draw);
  }

  /// A little cloud that boils, drifts by [v] and shrinks away.
  void puff(Offset at, {int n = 5, double size = 13, Offset v = const Offset(0, -18), double life = .8, double spread = 1}) {
    size *= scale;
    final lobes = [
      (a: 0.0, d: 0.0, r: size, ph: 0.0, sp: 1.0),
      for (var i = 0; i < n; i++) (a: i / n * tau + rnd(.6), d: rnd(.25, .9) * size * spread, r: rnd(.55, 1) * size, ph: rnd(tau), sp: rnd(.6, 1.3)),
    ];
    add(life, (c, k, t) {
      final o = out(k), grow = back(clamp01(t / .22)) * fall(k, .55), mid = at + v * (o * life);
      if (grow <= .02) return;
      blob(c, [
        for (final l in lobes) (mid + polar(l.a + t * .9 * l.sp, l.d * (.5 + o * .9)) - Offset(0, o * 5 * l.sp), l.r * grow * (1 + sin(t * 9 + l.ph) * .05)),
      ], p, lw: size < 6 ? 1.1 : 1.5, lx: .5, arcs: size > 6.5, deep: 1.5);
    });
  }

  /// A star that jumps out and is eaten up from inside.
  void burst(Offset at, {double r = 44, int spikes = 13, double life = .34}) {
    r *= scale;
    final tips = [for (var i = 0; i < spikes * 2; i++) i.isOdd ? rnd(.34, .5) : rnd(.75, 1.15)], turn = rnd(tau);
    final pins = [for (var i = 0; i < 8; i++) (a: i / 8 * tau + rnd(.5), l: rnd(1.25, 1.75), w: rnd(.03, .055))];
    Path star(double r, double by, double inner) => poly([for (final (i, m) in tips.indexed) at + polar(turn + by + i / tips.length * tau, r * m * (i.isOdd ? inner : 1))]);
    cut(life, (c, k, t) {
      final R = r * out(clamp01(k / .3)), hollow = 1 + (1 - fall(k, .35)) * 1.3, from = R * .6 * min(1.9, hollow);
      final needles = Path(), big = star(R * 1.16, .19, hollow);
      for (final n in pins) {
        if (R * n.l > from) needles.addPolygon([at + polar(n.a - n.w, from), at + polar(n.a, R * n.l), at + polar(n.a + n.w, from)], true);
      }
      c
        ..drawPath(needles, flat(p.accent))
        ..drawPath(big, flat(p.shade))
        ..drawPath(big, pen(p.line, 1.2));
      cel(c, star(R * .84, 0, hollow), p, lw: 1.4);
    });
  }

  /// Chips of stone that tumble and fall.
  void shards(Offset at, {int n = 7, double speed = 190, double size = 5, double life = .75, double dir = -pi / 2, double arc = pi, double grav = 420}) {
    if (!_loud) return;
    size *= scale;
    speed *= .4 + scale * .6;
    for (var i = some(n); i > 0; i--) {
      final v = polar(dir + rnd(-arc, arc) / 2, speed * rnd(.5, 1.15)), s = size * rnd(.85, 1.38), pick = rnd(1);
      final mesh = pick < .45 ? pyramidMesh : (pick < .8 ? stumpMesh : cubeMesh), wide = pick < .45 ? (1.05, 1.15, .92) : (1.08, .88, .92);
      final from = (askew(), askew(), rnd(tau)), spin = (rnd(-6.2, 6.2), rnd(-6.2, 6.2), rnd(-5, 5));
      add(life * rnd(.72, 1.04), (c, k, t) {
        final q = s * back(clamp01(t / .1)) * fall(k, .58);
        if (q < 1.2) return;
        solid(c, at + v * t + Offset(0, grav * t * t), mesh, (q * wide.$1, q * wide.$2, q * wide.$3), spun(from, spin, onTwos(t)), p, (q * .21).clamp(1.1, 1.85));
      });
    }
  }

  void ring(Offset at, {double rx = 40, double ry = 12, double rot = 0, double life = .5, double w = 5, Color? color, Color? line}) {
    final by = scale;
    add(life, (c, k, t) {
      final s = (.28 + out(k)) * by, lw = w * by * fall(k, .25), oval = Rect.fromCenter(center: Offset.zero, width: rx * s * 2, height: ry * s * 2);
      if (lw < .3) return;
      c
        ..translate(at.dx, at.dy)
        ..rotate(rot)
        ..drawOval(oval, pen(line ?? p.ink, lw + 3.2))
        ..drawOval(oval, pen(color ?? p.fill, lw));
    });
  }

  /// Speed lines that run towards [dir].
  void lines(Offset at, {int n = 7, double dir = pi, double len = 46, double spread = 26, double life = .3, Color? color}) {
    final way = polar(dir, 1), side = polar(dir + pi / 2, 1), by = scale;
    final all = [for (var i = 0; i < n; i++) (from: at + side * rnd(-spread, spread), l: len * by * rnd(.5, 1.3), wait: rnd(.25), w: rnd(1.1, 2.6))];
    add(life, (c, k, t) {
      for (final (:from, :l, :wait, :w) in all) {
        final q = clamp01((k - wait) / (1 - wait)), lw = w * (1 - inn(q));
        if (q > 0 && lw > .2) c.drawLine(from + way * (l * inn(q) * 1.4), from + way * (l * (.2 + out(q) * 1.2)), pen(color ?? p.bare, lw));
      }
    });
  }

  /// Small wedges that point away from [at].
  void ticks(Offset at, {int n = 3, double r = 16, double len = 9, double dir = -.9, double life = .4, double fan = .42, Color? color}) {
    len *= scale;
    final jig = [for (var i = 0; i < n; i++) (rnd(-.05, .05), rnd(.88, 1.12))];
    add(life, (c, k, t) {
      final path = Path();
      for (var i = 0; i < n; i++) {
        final l = len * jig[i].$2, from = r + l * 1.25 * (1 - fall(k, .4)), to = r + l * 1.25 * out(clamp01(k / .5)), half = .07 + 2.2 / (to + 8), a = dir + jig[i].$1 + (i - (n - 1) / 2) * fan;
        if (to - from > .6) path.addPolygon([at + polar(a, from), at + polar(a - half, to), at + polar(a + half, to)], true);
      }
      c.drawPath(path, flat(color ?? p.accent));
    });
  }

  /// A ring of smoke that drifts by [v].
  void donut(Offset at, {double r = 20, Offset v = const Offset(30, -50), double life = 1, double tilt = -.25}) {
    r *= scale;
    final ph = rnd(tau);
    add(life, (c, k, t) {
      final s = r * back(clamp01(t / .22)) * fall(k, .6), mid = at + v * (out(k) * life);
      if (s < .03 * r) return;
      Offset edge(double a, double q) {
        final x = cos(a) * q, y = sin(a) * q * .52;
        return mid + Offset(x * cos(tilt) - y * sin(tilt), x * sin(tilt) + y * cos(tilt));
      }

      final path = Path()..fillType = PathFillType.evenOdd;
      for (final (part, bump) in [(1.0, .09), (.42 + .22 * k, .05)]) {
        path.addPolygon([for (var i = 0; i < 48; i++) edge(i / 48 * tau, s * part * (1 + bump * sin(i / 48 * tau * 9 + ph + t * 2)))], true);
      }
      cel(c, path, p, light: Offset(r * .06, -r * .2));
    }, loud: true);
  }

  /// Two arcs beside something that shakes. [dir] is 1 on its right and -1 on its left.
  void wob(Offset at, {double dir = 1, double r = 16, double life = .45, Color? color}) => add(life, (c, k, t) {
        final w = 2.2 * (1 - k), path = Path();
        if (w < .2) return;
        for (final d in const [0, 7]) {
          path.addArc(Rect.fromCircle(center: at - Offset(dir * r, 0), radius: r + d + out(k) * 8), (dir > 0 ? 0 : pi) - .45, .9);
        }
        c.drawPath(path, pen(color ?? p.bare, w));
      });

  /// A glint.
  void kira(Offset at, {double r = 9, double life = .6, Color? color, Color? edge}) {
    r *= scale;
    add(life, (c, k, t) {
      final s = r * pow(sin(k * pi), .6), path = spark(s.toDouble());
      if (s < .4) return;
      c
        ..translate(at.dx, at.dy)
        ..rotate(sin(t * 3) * .18)
        ..drawPath(path, flat(color ?? p.accent))
        ..drawPath(path, pen(edge ?? p.accent, 1.6));
    });
  }

  /// A curved cut with a white core, [flip] -1 bends it the other way.
  void slash(Offset at, {double len = 110, double ang = -.5, double life = .42, double thick = 15, Color? color, int flip = 1}) {
    len *= scale;
    thick *= scale;
    final r = len * .9, up = ang - pi / 2 * flip, mid = at - polar(up, r * .86), from = up - .66 * flip, sweep = 1.32 * flip;
    cut(life, (c, k, t) {
      final head = out(clamp01(k / .42)), tail = inn(clamp01((k - .22) / .78));
      if (head - tail < .01) return;
      Path moon(double thick) {
        const n = 28;
        double at(int i) => from + sweep * lerp(tail, head, i / n);
        return poly([
          for (var i = 0; i <= n; i++) mid + polar(at(i), r),
          for (var i = n; i >= 0; i--) mid + polar(at(i), r - thick * pow(sin(i / n * pi), .7)),
        ]);
      }

      final edge = moon(thick);
      c
        ..drawPath(edge, flat(color ?? p.accent))
        ..drawPath(moon(thick * .44), flat(p.fill))
        ..drawPath(edge, pen(p.ink, 1.8));
    });
  }

  /// Water that stands up from a line and falls back, with drops.
  void splash(Offset at, {double w = 34, double h = 26, double life = .7}) {
    w *= scale;
    h *= scale;
    const n = 7;
    final tongues = [for (var i = 0; i < n; i++) (u: i / (n - 1) - .5, h: h * rnd(.55, 1.1) * (1 - (i / (n - 1) - .5).abs() * .7), lean: rnd(-.4, .4), d: rnd(.14))];
    add(life, (c, k, t) {
      if (k < .03 || k > .92) return;
      final path = Path()..moveTo(at.dx - w * .62, at.dy), tips = <(Offset, double)>[];
      for (final s in tongues) {
        final q = clamp01((k - s.d) / .8), up = sin(q * pi) * s.h * (1 - q * .25), bx = at.dx + s.u * w, half = w / n * .62, tx = bx + (s.u * 1.6 + s.lean) * up * .5;
        tips.add((Offset(tx, at.dy - up), up));
        path
          ..quadraticBezierTo(bx - half, at.dy - up * .25, tx, at.dy - up)
          ..quadraticBezierTo(bx + half * .5, at.dy - up * .3, bx + half, at.dy);
      }
      path
        ..lineTo(at.dx + w * .62, at.dy)
        ..close();
      c
        ..drawPath(path, pen(p.line, 2.8))
        ..drawPath(path, flat(p.shade))
        ..clipPath(path);
      for (final (tip, up) in tips) {
        if (up > 4) c.drawOval(Rect.fromCenter(center: tip + Offset(0, up * .2), width: up * .4 + 2.8, height: up * .68), flat(p.fill));
      }
    });
    drops(at - const Offset(0, 6), n: 7, fan: 1.1, v: (100, 210), r: (2, 4), grav: 520, life: life);
  }

  /// Drops that fly up in a fan and fall.
  void drops(Offset at, {int n = 9, double dir = -pi / 2, double fan = 1.1, (double, double) v = (145, 250), (double, double) r = (3.2, 5.6), double grav = 540, double life = .68, double wide = 0, Color? line}) {
    final by = scale;
    for (var i = 0, m = some(n); i < m; i++) {
      final u = m == 1 ? 0.0 : i / (m - 1) - .5, a = dir + u * 2 * fan + rnd(-.14, .14), speed = rnd(v.$1, v.$2) * by, size = rnd(r.$1, r.$2) * by, from = at + Offset(u * wide, 0);
      add(life * rnd(.85, 1.15), (c, k, t) {
        final q = size * fall(k, .58), dx = cos(a) * speed, dy = sin(a) * speed;
        if (q > .6) drop(c, from + Offset(dx * t, dy * t + grav * t * t), atan2(dy + 2 * grav * t, dx), q, p, lw: 1.2, tail: 2.5, line: line);
      });
    }
  }

  /// A word that pops up and trembles, [size] wide as it was in Japanese. It keeps inside the screen by itself; when that
  /// would push it far from [at], it takes [or] instead, like the other side of the control.
  void sfx(String name, Offset at, {Offset? or, double size = 68, double rot = -.12, double life = .95, double shake = .8, WordLook look = WordLook.solid, String? lang}) {
    final word = Words.of(name, lang);
    if (word == null || !_loud || !layer.open) return;
    final lean = rot + rnd(-.035, .035);
    final o = layer.at;
    // The big fourth is for the picture round it; a word that large would only be cut off or cover what is beside it.
    final wide = size * min(power, 1.15) * stage.strength.size;
    var (width, mid) = word.fit(wide, at + o, lean);
    if (or != null && (mid - at - o).dy.abs() > 14) {
      final (_, other) = word.fit(wide, or + o, lean);
      if ((other - or - o).dy.abs() < (mid - at - o).dy.abs()) mid = other;
    }
    final from = mid - o;
    word.warm(width, p, look);
    layer.say(life, (c, k, t) {
      final s = Word.pop.x(t) * fall(k, .85);
      if (s < .01) return;
      c
        ..translate(from.dx + sin(t * 31) * shake, from.dy + cos(t * 27) * shake)
        ..rotate(lean + sin(t * 6) * .03);
      word.paint(c, width, s, p, look);
    });
  }
}

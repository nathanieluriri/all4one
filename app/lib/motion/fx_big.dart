// The big pieces of Sakuga VFX, Copyright (c) 2026 Justin Finkelman, MIT licence, under their old names.
import 'dart:math';

import 'package:flutter/widgets.dart';

import '../theme/tokens.dart';
import 'fx.dart';
import 'stage.dart';

typedef _Lobe = (double x, double y, double r);

/// A shape around a spine: [width] says how far it reaches to both sides at each point.
Path ribbon(List<Offset> spine, double Function(int i) width, {double Function(int i)? under}) {
  final top = <Offset>[], low = <Offset>[], n = spine.length;
  for (var i = 0; i < n; i++) {
    final d = spine[min(n - 1, i + 1)] - spine[max(0, i - 1)], l = max(.001, d.distance), side = Offset(-d.dy / l, d.dx / l);
    top.add(spine[i] + side * width(i));
    low.add(spine[i] - side * (under ?? width)(i));
  }
  return poly([...top, ...low.reversed]);
}

/// A long thin blade with a sharp point at both ends and its belly at [mid].
Path needle(Offset a, Offset b, double w, {double mid = .5}) {
  final d = b - a, l = max(.001, d.distance), side = Offset(-d.dy / l, d.dx / l) * (w / 2), m = Offset.lerp(a, b, mid)!;
  return poly([a, m + side, b, m - side]);
}

/// The same with a curved belly, for a dry brush.
Path wisp(Offset a, Offset b, double w, {double mid = .35, double under = 1}) {
  final d = b - a, l = max(.001, d.distance), side = Offset(-d.dy / l, d.dx / l) * w, m = Offset.lerp(a, b, mid)!;
  return Path()
    ..moveTo(a.dx, a.dy)
    ..quadraticBezierTo(m.dx + side.dx, m.dy + side.dy, b.dx, b.dy)
    ..quadraticBezierTo(m.dx - side.dx * under, m.dy - side.dy * under, a.dx, a.dy)
    ..close();
}

/// A crystal with two faces round the origin, or a splinter in the accent colour.
void crystal(Canvas c, double l, double w, FxColors p, {double lw = 2, bool chip = false}) {
  if (chip) {
    final tri = poly([Offset(0, -l * .65), Offset(w * .55, l * .45), Offset(-w * .55, l * .45)]);
    c
      ..drawPath(tri, flat(p.accent))
      ..drawPath(tri, pen(p.ink, 1.8));
    return;
  }
  final top = Offset(0, -l), low = Offset(0, l), right = Offset(w, -l * .1), all = poly([top, right, low, Offset(-w, -l * .1)]);
  c
    ..drawPath(all, flat(p.fill))
    ..drawPath(poly([top, right, low]), flat(p.shade))
    ..drawPath(all, pen(p.ink, lw));
}

List<Offset> _boltLine(Random r, Offset a, Offset b, int n, double jag) {
  final d = b - a, l = max(1.0, d.distance), side = Offset(-d.dy / l, d.dx / l);
  return [
    a,
    for (var i = 1; i < n; i++) a + d * (i / n) + side * ((i.isOdd ? 1 : -1) * (.35 + r.nextDouble() * .65) * jag * sin(i / n * pi)),
    b,
  ];
}

/// Lightning along [line], thin at both ends.
void drawBolt(Canvas c, List<Offset> line, double w, Color fill, Color edge) {
  if (w < .3) return;
  final n = line.length, path = ribbon(line, (i) => w * (.2 + .8 * pow(sin(i / (n - 1) * pi), .55)) * (i == 0 || i == n - 1 ? .08 : 1));
  c
    ..drawPath(path, pen(edge, max(1.6, w * .62), round: false)..strokeMiterLimit = 3)
    ..drawPath(path, flat(fill));
}

/// How far a paper scroll is open at [k] of [FxBig.scrollUnfurl], and of [FxBig.scrollRollShut].
double unfurled(double k, [double from = 0]) => lerp(from, 1, out(clamp01(k / .84)));
double rolledShut(double k, [double from = 1]) => lerp(from, 0, .5 - .5 * cos(clamp01(k / .52) * pi));

extension FxBig on Fx {
  Color get _needle => p.night ? p.deep : p.ink;

  /// Blocks thrown at the reader: every fourth one is big and comes close. With [deep] they all fly away from the reader.
  void yutaponCubes(Offset at, {int n = 12, double speed = 260, double size = 16, double life = .88, double grav = 380, double spread = 32, double dir = -pi / 2, double arc = tau, double focal = 200, bool deep = false}) {
    if (!stage.strength.loud) return;
    const kinds = [(cubeMesh, (1.0, 1.0, 1.0)), (cubeMesh, (1.38, .76, .86)), (cubeMesh, (.76, 1.35, .88)), (stumpMesh, (1.05, .96, 1.02)), (pyramidMesh, (.95, 1.15, .92))];
    size *= scale;
    speed *= .4 + scale * .6;
    final m = some(n);
    for (var i = 0; i < m; i++) {
      final big = !deep && i % 4 == 0, tiny = deep || i % 4 == 3;
      final (mesh, wide) = kinds[big ? 0 : (tiny ? 4 : i % 5)];
      final way = polar(arc >= tau - .01 ? i / m * tau + rnd(-.24, .24) : dir + rnd(-arc / 2, arc / 2), 1), off = rnd(8, spread);
      final s = size * (big ? rnd(1.18, 1.56) : (tiny ? rnd(.46, .72) : rnd(.76, 1.08))) * .56;
      final v = speed * (big ? rnd(.75, 1.12) : (tiny ? rnd(1.05, 1.48) : rnd(.58, 1.12))), vz = deep ? -rnd(45, 95) : (big ? rnd(55, 92) : (tiny ? rnd(-25, 25) : rnd(-10, 42)));
      final from = (askew(), askew(), rnd(tau)), spin = (rnd(-5.8, 5.8), rnd(-5.8, 5.8), rnd(-4.6, 4.6));
      final lasts = life * (big ? rnd(.88, 1.08) : rnd(.72, 1)), accent = !deep && i % 8 == 7;
      add(lasts, (c, k, t) {
        final g = back(clamp01(t / .1)) * fall(k, .62), q = s * g, near = vz * out(k);
        if (g < .08) return;
        final to = at + way * ((off + v * out(k) * lasts * .62) * (.72 + .28 * focal / max(70, focal - near))) + Offset(0, grav * t * t * .44);
        solid(c, to, mesh, (q * wide.$1, q * wide.$2, q * wide.$3), spun(from, spin, onTwos(t)), p, max(1.25, 2.1 * min(1, g)), eye: focal, near: near, accent: accent);
      });
    }
  }

  /// A stone that floats up.
  void pebble(Offset at, {double size = 7.5, double vy = -44, double life = .85, double drift = 10}) {
    size *= scale;
    final pick = rnd(1), mesh = pick < .52 ? cubeMesh : (pick < .82 ? stumpMesh : pyramidMesh), s = (size * rnd(.84, 1.12) * .86, size * rnd(.82, 1.1) * .86, size * rnd(.82, 1.08) * .86);
    final from = (askew(), askew(), rnd(-.55, .55)), spin = (rnd(-2.2, 2.2), rnd(-2.6, 2.6), rnd(-1.6, 1.6)), vx = rnd(-drift, drift);
    add(life, (c, k, t) {
      final g = back(clamp01(t / .16)) * fall(k, .64);
      if (g < .12) return;
      solid(c, at + Offset(vx * t, vy * out(k) * life), mesh, (s.$1 * g, s.$2 * g, s.$3 * g), spun(from, spin, onTwos(t, 14)), p, (size * .19 * g).clamp(1.2, 2.0));
    });
  }

  /// A column of smoke that shoots out from a rim [startR] away and ends in a crown.
  void smokePlume(Offset at, {double ang = -.76, double startR = 62, double len = 136, double headR = 34, double life = .78}) {
    len = startR + (len - startR) * scale;
    headR *= scale;
    final seed = rnd(tau), way = polar(ang, 1), side = polar(ang + pi / 2, 1);
    const lobes = <_Lobe>[(0, 0, .96), (.54, -.46, .76), (.48, .52, .66), (-.36, -.48, .58), (-.42, .44, .62), (.9, -.06, .5), (.76, .34, .44)];
    add(life, (c, k, t) {
      final enter = out(clamp01(k / .28)), exit = inn(clamp01((k - .52) / .48)), s = back(clamp01(t / .12)) * (1 - exit);
      if (s < .08) return;
      final l = startR + (len - startR) * (.34 + .74 * enter), r = headR * (.48 + .6 * enter) * (1 - exit * .85), stalk = 1 - inn(clamp01((k - .14) / .34));
      cloud(c, [
        for (final (u, v, q) in lobes) (at + way * (l + u * r * .74) + side * (v * r * .74), r * q * (1 + .06 * sin(t * 7 + u * 4 + seed))),
        if (stalk > .08)
          for (var i = 0; i < 3; i++)
            if ((i + .35) / 3 case final f) (at + way * lerp(startR * (1 + (1 - stalk) * .45), l - r * .4, f) + side * (sin(f * 5 + seed) * r * .16), r * lerp(.24, .54, f) * stalk),
      ], p, lw: 2.1 * min(1, s + .2), line: p.ink, light: Offset(-r * .24, -r * .3), curls: 5, curl: .78);
    }, loud: true);
  }

  /// Wedges and needles that shoot out from a rim.
  void impactRays(Offset at, {double innerR = 64, double outerR = 196, double life = .44}) {
    outerR = innerR + (outerR - innerR) * scale;
    const wedges = [(-2.42, .085, 1.06), (-.72, .095, 1.14), (.68, .09, 1.1), (2.36, .082, 1.02), (1.62, .068, .96)];
    final turn = rnd(-.12, .12), spikes = [for (var i = 0; i < 22; i++) (a: i / 22 * tau + rnd(-.07, .07), r0: innerR * rnd(.84, 1.1), r1: outerR * rnd(.86, 1.28), w: rnd(.012, .034), hot: i % 3 == 0)];
    add(life, (c, k, t) {
      final enter = out(clamp01(k / .22)), exit = inn(clamp01((k - .34) / .66));
      if (exit > .96) return;
      for (final (a, w, l) in wedges) {
        final r0 = innerR * (.76 + .65 * exit), r1 = outerR * l * (.42 + .68 * enter), h = w * (1 - exit * .82), q = a + turn;
        if (r1 - r0 < 12) continue;
        final path = poly([at + polar(q - h, r0), at + polar(q, r1), at + polar(q + h, r0)]);
        c
          ..drawPath(path, flat(p.fill))
          ..drawPath(path, pen(p.ink, 1.65 * (1 - exit * .6)));
      }
      final hot = Path(), cold = Path();
      for (final s in spikes) {
        final r0 = s.r0 + (s.r1 - s.r0) * exit * .85, r1 = s.r0 + (s.r1 - s.r0) * enter, h = s.w * (1 - exit * .75);
        if (r1 - r0 >= 6) (s.hot ? hot : cold).addPolygon([at + polar(s.a, r1), at + polar(s.a - h, r0), at + polar(s.a + h, r0)], true);
      }
      c
        ..drawPath(cold, flat(_needle))
        ..drawPath(hot, flat(p.accent));
    }, loud: true);
  }

  /// Lightning that jumps to a new shape 14 times a second.
  void kutsunaBolt(Offset from, Offset to, {double width = 9, double jag = 22, int branches = 2, double life = .42, double stepHz = 14, bool sparks = true}) {
    width *= scale;
    jag *= scale;
    final seed = stage.random.nextInt(1 << 30), d = to - from;
    add(life, (c, k, t) {
      final w = width * back(clamp01(t / .06)) * fall(k, .35);
      if (w < .4) return;
      final r = Random(seed + (t * stepHz).floor()), main = _boltLine(r, from, to, 6, jag);
      c
        ..save()
        ..translate(2.5, 2.5);
      drawBolt(c, main, w * 1.08, p.shade, p.line);
      c.restore();
      drawBolt(c, main, w, p.fill, p.line);
      for (var i = 0; i < branches; i++) {
        final b = main[1 + r.nextInt(main.length - 2)], a = d.direction + (i.isOdd ? 1 : -1) * (.45 + r.nextDouble() * .6), l = d.distance * (.26 + r.nextDouble() * .22);
        drawBolt(c, _boltLine(r, b, b + polar(a, l), 4, jag * .55), w * .62, sparks ? p.fill : p.shade, sparks ? p.accent : p.line);
      }
    }, loud: true);
  }

  /// A bolt with three hard bends. [hot] gives it an edge in the accent colour.
  void animeBolt(Offset from, Offset to, {double width = 13, bool hot = false, double life = .34}) {
    width *= scale;
    const zig = [(0.0, 0.0, .22), (.34, -.22, .95), (.28, .14, .65), (.64, -.18, .8), (.56, .16, .5), (1.0, 0.0, 0.0)];
    final d = to - from, side = Offset(-d.dy, d.dx) / max(1, d.distance), flip = stage.random.nextBool() ? 1 : -1;
    add(life, (c, k, t) {
      final s = back(clamp01(t / .06)) * fall(k, .56);
      if (s < .08) return;
      Offset edge((double, double, double) z, int way) => from + d * z.$1 + side * (d.distance * z.$2 * .45 * flip + way * width * z.$3 * .5 * s);
      final path = poly([for (final z in zig) edge(z, 1), for (final z in zig.reversed) edge(z, -1)]);
      c.drawPath(path, pen(hot ? p.accent : p.ink, (hot ? 5.4 : 4.2) * s, round: false));
      if (hot) {
        c.drawPath(path, flat(p.fill));
        return;
      }
      c
        ..drawPath(path, flat(p.shade))
        ..clipPath(path)
        ..translate(-2 * scale, -2 * scale)
        ..drawPath(path, flat(p.fill));
    }, loud: true);
  }

  /// Lines that all point at an empty oval round [at].
  void focusLines(Offset at, {double rx = 180, double ry = 120, double outer = 520, int n = 48, double life = .46, double stepHz = 12}) {
    final seed = stage.random.nextInt(1 << 30);
    outer = max(outer * scale, max(rx, ry) * 1.6);
    add(life, (c, k, t) {
      final r = Random(seed + (t * stepHz).floor()), enter = out(clamp01(k / .22)), exit = inn(clamp01((k - .42) / .58)), tones = [Path(), Path(), Path()];
      double pick(double a, double b) => a + r.nextDouble() * (b - a);
      for (var i = 0; i < n; i++) {
        final a = i / n * tau + pick(-.04, .04), near = Offset(rx * cos(a), ry * sin(a)).distance * pick(.88, 1.24), h = pick(.008, .026) * (1 - exit * .7), tone = r.nextDouble();
        final r0 = lerp(outer * .85, near, enter) + (outer - near) * exit, r1 = outer * (1 + exit * .25);
        if (r1 - r0 >= 4) tones[tone < .1 ? 0 : (tone < .55 ? 1 : 2)].addPolygon([at + polar(a, r0), at + polar(a - h, r1), at + polar(a + h, r1)], true);
      }
      for (final (i, path) in tones.indexed) {
        c.drawPath(path, flat([p.accent, _needle, p.line][i]));
      }
    }, loud: true);
  }

  /// Air that is sucked in towards the control.
  void suctionLines(Offset at, {double rx = 86, double ry = 32, int n = 16, double len = 44, double life = .22}) {
    final rays = [for (var i = 0; i < n; i++) (a: i / n * tau + rnd(-.07, .07), l: len * rnd(.74, 1.24) * scale, w: rnd(1.4, 2.3))], by = scale;
    add(life, (c, k, t) {
      final pull = out(k), fade = fall(k, .55), shift = (1 - pull) * 26 * by;
      if (fade < .08) return;
      for (final r in rays) {
        final way = polar(r.a, 1), rim = at + Offset(way.dx * (rx + 10 * by), way.dy * (ry + 10 * by));
        c.drawLine(rim + way * (shift + r.l * (1 - .25 * pull)), rim + way * shift, pen(p.bare, r.w * fade));
      }
    });
  }

  /// A curling band of wind.
  void windRibbon(Offset at, {double len = 135, double ang = 0, double curl = 1, double thick = 11, double life = .48}) {
    len *= scale;
    thick *= scale;
    final by = scale;
    add(life, (c, k, t) {
      final head = out(clamp01(k / .46)), tail = inn(clamp01((k - .18) / .82));
      if (head - tail < .02) return;
      const n = 26;
      final line = [
        for (var i = 0; i <= n; i++)
          if (lerp(tail, head, i / n) case final u) Offset((u - .45) * len, (sin(u * pi * 1.45) * 20 * curl + (u > .72 ? -pow((u - .72) / .28, 2) * 26 * curl : 0)) * by),
      ];
      double wide(int i) => pow(sin(i / n * pi), .65) * thick * (1 - tail * .4);
      final outer = ribbon(line, wide), inner = ribbon(line, (i) => wide(i) * .45).shift(Offset(0, -thick * .22));
      c
        ..translate(at.dx, at.dy)
        ..rotate(ang)
        ..drawPath(outer, flat(p.shade))
        ..drawPath(inner, flat(p.fill))
        ..drawPath(outer, pen(p.ink, 2));
    }, loud: true);
  }

  /// One long blade of wind to the left or the right.
  void windSpear(Offset at, {double dir = 1, double len = 112, double thick = 7.5, double life = .28}) {
    len *= scale;
    thick *= scale;
    add(life, (c, k, t) {
      final head = out(clamp01(k / .34)), tail = inn(clamp01((k - .16) / .84));
      if (head - tail < .03) return;
      final a = at + Offset(dir * len * tail * .65, 0), b = at + Offset(dir * len * (.28 + .82 * head), 0), low = Offset(0, 9 * scale);
      cel(c, wisp(a, b, thick * (1 - tail * .85), mid: .38, under: .85), p, lw: 1.25, light: const Offset(-1.5, -2.2), line: p.ink);
      if ((b - a).distance > 30) c.drawPath(needle(a + low + Offset(dir * 10, 0), b + low - Offset(dir * 12, 0), 2.8 * (1 - tail)), flat(p.bare));
    });
  }

  /// Dry brush strokes behind something of size [box] that flew by. [vertical] for a fall or a leap.
  void smearTrail(Offset at, Size box, {double dir = 1, double tail = 130, double travel = 110, double life = .34, bool vertical = false}) {
    tail *= scale;
    travel *= scale;
    const rows = [(-.44, 1.05, 5.5, .05, true), (-.32, .72, 3.2, .14, false), (-.2, 1.18, 7.5, .0, true), (-.06, .85, 4.5, .12, true), (.08, .62, 2.8, .2, false), (.22, 1.12, 7.0, .02, true), (.34, .78, 3.6, .1, false), (.44, .96, 5.0, .06, true)];
    final long = [for (final r in rows) r.$2 * rnd(.86, 1.14)], along = vertical ? box.height : box.width, across = vertical ? box.width : box.height;
    add(life, (c, k, t) {
      final head = out(clamp01(k / .34)), end = inn(clamp01((k - .18) / .82)), shift = dir * travel * out(clamp01(k / .65));
      if (head - end < .02) return;
      Offset to(double a, double b) => at + (vertical ? Offset(b, a) : Offset(a, b));
      for (final (i, (u, _, th, off, solid)) in rows.indexed) {
        final l = tail * long[i] * (head - end), w = th * scale * (1 - end * .85) * out(clamp01(k / .16)), lead = shift + dir * (along * .12 - off * along * .25), y = u * across * .88;
        if (l < 4 || w < .35) continue;
        if (!solid) {
          c.drawPath(wisp(to(lead, y), to(lead - dir * l, y), w * .55), flat(p.bare));
          continue;
        }
        final path = wisp(to(lead + dir * w * 1.4, y), to(lead - dir * l, y), w, under: .95);
        cel(c, path, p, lw: max(.6, .9 * (1 - end * .6)), light: vertical ? Offset(-w * .38, 0) : Offset(0, -w * .38), line: p.ink);
      }
    }, loud: true);
  }

  /// Dry brush wisps at the trailing edge of a thrown card of height [h].
  void dryBrushFangs(Offset at, {double h = 148, double dir = 1, double len = 138, double life = .24}) {
    const rows = [(-.45, 1.08, 7.2, 14.0, true), (-.33, .92, 4.5, -8.0, false), (-.21, 1.04, 9.2, 20.0, true), (-.07, .8, 5.8, -4.0, true), (.07, .98, 9.8, 16.0, true), (.21, .72, 4.2, -12.0, false), (.33, .9, 8.4, 10.0, true), (.45, .68, 3.8, -6.0, false)];
    final by = scale;
    add(life, (c, k, t) {
      final head = out(clamp01(k / .26)), tail = inn(clamp01((k - .3) / .7)), shift = dir * 105 * out(clamp01(k / .65));
      if (head - tail < .04) return;
      for (final (u, m, w, off, solid) in rows) {
        final th = w * by * (1 - tail * .85), lead = at + Offset(shift + dir * off * by, u * h * .94);
        final path = wisp(lead + Offset(dir * th * 1.3, 0), lead - Offset(dir * len * by * m * (head - tail), 0), th * .62, mid: .28);
        solid ? cel(c, path, p, lw: .9 * (1 - tail * .5), light: Offset(0, -th * .34), line: p.ink) : c.drawPath(path, flat(p.bare));
      }
    }, loud: true);
  }

  /// Water that is thrown up like a crown, with drops and two sparks.
  void splashCrown(Offset at, {double w = 132, double h = 58, double life = .68}) {
    w *= scale;
    h *= scale;
    final by = scale, tongues = [for (final (u, m, l) in const [(-.5, .95, -.55), (-.32, .65, -.25), (-.14, .88, -.1), (.08, .55, .08), (.28, .92, .24), (.48, 1.0, .52)]) (u, m * rnd(.86, 1.12), l + rnd(-.06, .06))];
    add(life, (c, k, t) {
      final rise = back(clamp01(k / .28)) * fall(k, .58), half = w * .5 * (.72 + .34 * out(k)), x = at.dx, y = at.dy;
      if (rise < .04) return;
      final tips = [for (final (u, m, l) in tongues) Offset(x + u * w + l * h * .55 * rise, y - m * h * rise)];
      final path = Path()
        ..moveTo(x - half * .72, y)
        ..quadraticBezierTo(x - half * 1.02, y - h * .35 * rise, tips.first.dx, tips.first.dy);
      for (var i = 0; i < tips.length - 1; i++) {
        path.quadraticBezierTo((tips[i].dx + tips[i + 1].dx) / 2, y - h * .22 * rise, tips[i + 1].dx, tips[i + 1].dy);
      }
      path
        ..quadraticBezierTo(x + half * 1.02, y - h * .35 * rise, x + half * .72, y)
        ..quadraticBezierTo(x, y + 11 * rise, x - half * .72, y)
        ..close();
      c.drawOval(Rect.fromCenter(center: at + const Offset(0, 4), width: half * 1.4, height: 11 * rise), pen(p.line, 1.6));
      cel(c, path, p, lw: 1.6, light: Offset(0, -h * .14 * rise), line: p.ink);
    }, loud: true);
    drops(at - const Offset(0, 16), fan: 1.075, life: life, wide: w * .75, line: p.ink);
    for (final side in const [-1.0, 1.0]) {
      add(life * .7, (c, k, t) {
        final s = out(clamp01(k / .25)) * fall(k, .45) * by;
        if (s < .08) return;
        c
          ..translate(at.dx + side * w * .34, at.dy - h * .75)
          ..scale(side * s, s)
          ..drawPath(poly(const [Offset(0, 10), Offset(14, -14), Offset(6, -10), Offset(22, -26), Offset(14, 0), Offset(8, -4)]), flat(p.accent));
      }, loud: true);
    }
  }

  /// Plumes of water that leave a box to both sides and its upper corners. [halfW] and [topH] are its size from [at].
  void liquidBurst(Offset at, {double halfW = 128, double topH = 46, double life = .72}) {
    final by = scale;
    void plume(double x, double y, double ang, double bend, double len, double thick, double delay, double dur, double lw) {
      len *= by;
      thick *= by * rnd(.9, 1.1);
      ang += rnd(-.05, .05);
      add(delay + dur, (c, _, t) {
        if (t < delay) return;
        final k = clamp01((t - delay) / dur), to = .22 + .88 * out(clamp01(k / .56)), from = .02 + .94 * inn(clamp01((k - .1) / .9)), left = back(clamp01(k / .2)) * fall(k, .38);
        if (to - from < .04 || thick * left < .7) return;
        const n = 20;
        final way = polar(ang, 1), side = Offset(-way.dy, way.dx), sign = bend >= 0 ? -1 : 1;
        final line = [for (var i = 0; i <= n; i++) if (lerp(from, to, i / n) case final u) at + Offset(x, y) + way * (len * u) + side * (bend * len * u * u)];
        double wide(int i) => thick * pow(i / n, 1.05) * pow(1 - i / n, .78) * 3.25 * left;
        double crest(int i) => wide(i) * 1.15 * (1 + .08 * sin(i / n * pi * 3 - .5));
        double belly(int i) => wide(i) * .62 * (1 - .24 * sin(i / n * pi));
        final light = min(2.8, thick * left * .28);
        cel(c, sign > 0 ? ribbon(line, crest, under: belly) : ribbon(line, belly, under: crest), p, lw: lw, light: Offset(-light * .7, -light), line: p.ink);
      }, loud: true);
    }

    plume(-halfW - 6, 2, pi + .28, -.34, 74, 11.5, 0, .48, 1.35);
    plume(-halfW - 7, 15, pi - .24, -.26, 50, 7.8, .02, .44, 1.25);
    plume(-halfW - 10, -12, pi + .52, -.22, 56, 3.8, .01, .38, 1.05);
    plume(halfW + 6, 0, -.24, .36, 78, 12, .01, .49, 1.35);
    plume(halfW + 7, 14, .26, .24, 48, 7.6, .03, .43, 1.25);
    plume(halfW + 10, -13, -.48, .2, 58, 3.9, .02, .39, 1.05);
    plume(-halfW + 6, -topH - 11, -2.28, -.35, 54, 5.8, .02, .42, 1.2);
    plume(halfW - 6, -topH - 11, -.84, .37, 56, 6, .02, .43, 1.2);
    for (final side in const [-1.0, 1.0]) {
      for (final (x, y, a, v, r) in [(14.0, -28.0, -.66, 216.0, 4.5), (12.0, -42.0, -.96, 200.0, 3.8), (14.0, 28.0, .48, 205.0, 4.8), (10.0, 48.0, .76, 160.0, 3.6), (2.0, -topH - 14, -.84, 215.0, 3.8)]) {
        final speed = v * rnd(.88, 1.12) * by, r0 = r * rnd(.86, 1.14) * by, way = a + rnd(-.07, .07), from = at + Offset(side * (halfW + x), y), dx = side * cos(way) * speed, dy = sin(way) * speed;
        add(life * rnd(.84, 1.08), (c, k, t) {
          final q = r0 * back(clamp01(t / .08)) * fall(k, .56), vy = dy + 760 * t;
          if (q > .6) drop(c, from + Offset(dx * t, dy * t + 380 * t * t), atan2(vy, dx), q, p, lw: 1.3, tail: lerp(1.5, 2.8, clamp01(Offset(dx, vy).distance / 240)), line: p.ink);
        });
      }
      ticks(at + Offset(side * (halfW + 14), -4), dir: side < 0 ? pi + .14 : -.14, r: 9, len: 13, fan: .78, life: .28);
    }
  }

  /// A text that shoots up ([dir] -1) or down and leaves five echoes, with the new one on top.
  void afterimageRoll(Offset at, String from, String to, TextStyle style, {double dir = -1, double dist = 94, double life = .46}) {
    dist *= scale;
    TextPainter set(String s, Paint? stroke, Color? color) => TextPainter(textDirection: TextDirection.ltr, text: TextSpan(text: s, style: stroke == null ? style.copyWith(color: color) : style.merge(TextStyle(foreground: stroke))))..layout();
    final tones = [for (final u in const [.18, .36, .55, .75, 1.0]) Color.lerp(p.night ? p.line : p.fill, p.shade, u)!], ghosts = [for (final tone in tones) set(from, null, tone)], edge = set(to, pen(p.fill, 5), null), top = set(to, null, p.ink), half = ghosts.first.width / 2 + 14;
    add(life, (c, k, t) {
      final q = out(clamp01(k / .38)), fade = fall(k, .56);
      if (fade < .06) return;
      if (dist * .95 * q * fade > 12) {
        for (final (x, a, b, w) in [(-half, .08, .96, 1.8), (-half - 6, .24, .84, 1.15), (half, .06, .94, 1.8), (half + 6, .22, .8, 1.15)]) {
          c.drawLine(at + Offset(x, dir * dist * a * q), at + Offset(x, dir * dist * b * q), pen(p.bare, w * fade));
        }
      }
      void put(TextPainter text, double y, double sx, double sy) {
        c
          ..save()
          ..translate(at.dx, at.dy + y)
          ..scale(sx, sy);
        text.paint(c, Offset(-text.width / 2, -text.height / 2));
        c.restore();
      }

      for (final (i, u) in const [.14, .34, .54, .74, .92].indexed) {
        final s = (.84 + i * .0475) * fade;
        if (q >= u * .38) put(ghosts[i], dir * dist * u * q, s, s * (1 + (1 - q) * .14));
      }
      final s = back(clamp01(k / .22)) * fall(k, .66) * 1.06;
      if (s > .1) {
        put(edge, dir * dist * (1.2 * q + .14), s, s);
        put(top, dir * dist * (1.2 * q + .14), s, s);
      }
    });
  }

  /// The two frames of a flash: a ragged star and slashes across it.
  void impactFlash(Offset at, {double r = 92, double life = .34}) {
    r *= scale;
    final tips = [for (var i = 0; i < 24; i++) (a: i / 24 * tau + (i.isOdd ? 0 : rnd(-.06, .06)), m: i.isOdd ? rnd(.32, .46) : rnd(.82, 1.24))], turn = -.78 + rnd(-.1, .1);
    add(life, (c, k, t) {
      final exit = inn(clamp01((k - .38) / .62)), R = r * back(clamp01(k / .24)) * (1 - exit * .92);
      if (R < 4) return;
      c.drawPath(poly([for (final (i, q) in tips.indexed) if (R * (i.isOdd ? q.m * (1 + exit * .85) : q.m) case final m) at + Offset(cos(q.a) * m * 1.15, sin(q.a) * m * .86)]), flat(p.accent));
      for (final (flip, off, len, w) in const [(0, -16.0, 1.55, 4.5), (0, 0.0, 1.75, 6.2), (0, 14.0, 1.38, 3.4), (1, -12.0, 1.48, 4.2), (1, 6.0, 1.65, 5.5), (1, 18.0, 1.25, 2.8)]) {
        final way = polar(turn + flip * pi, 1), side = Offset(-way.dy, way.dx), r0 = R * (.28 + .85 * exit), r1 = R * len * (.65 + .45 * out(k)), b = at + side * off;
        if (r1 - r0 > 6) c.drawPath(needle(b + way * r0, b + way * r1, w * (1 - exit * .85), mid: .35), flat(p.night ? p.fill : p.ink));
      }
    }, loud: true);
  }

  /// A pill of [size] that dashes from [x0] to [x1] and leaves [steps] images, needles and fins.
  void afterimageDash(double x0, double x1, double y, {Size size = const Size(68, 34), double r = 17, int steps = 3, double life = .32}) {
    final dir = x1 >= x0 ? 1.0 : -1.0, h = size.height, by = scale, tones = [for (final u in const [.2, .5, .9]) Color.lerp(p.night ? p.line : p.fill, p.shade, u)!];
    add(life, (c, k, t) {
      final head = out(clamp01(k / .34)), tail = inn(clamp01((k - .14) / .86)), left = fall(k, .44);
      if (head - tail < .03) return;
      for (var i = 0; i < steps; i++) {
        final u = (i + .35) / (steps + .35), cw = size.width * (1 + .28 * (1 - tail)) * left, ch = h * (.78 + .18 * i / steps) * left;
        if (head < u * .6 || tail > u + .18 || cw < 4 || ch < 3) continue;
        c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(lerp(x0, x1, u), y), width: cw, height: ch), Radius.circular(min(r * left, min(ch, cw) / 2))), flat(tones[min(2, i)]));
      }
      final long = max(120.0, (x1 - x0).abs() + 74) * .56, mid = (x0 + x1) / 2, a = lerp(mid - dir * long, mid + dir * long, tail), b = lerp(mid - dir * long, mid + dir * long, head);
      if ((b - a).abs() < 10) return;
      for (final side in const [-1.0, 1.0]) {
        for (final (dy, w, lead) in [(h * .5 + 9 * by, 2.8, 12.0), (h * .5 + 15 * by, 1.9, -8.0)]) {
          c.drawPath(needle(Offset(a - dir * 10, y + side * dy), Offset(b + dir * lead, y + side * dy), w * (1 - tail * .82), mid: .72), flat(p.bare));
        }
        final fy = y + side * (h * .5 + 22 * by), fin = 11.5 * by * (1 - tail * .78);
        for (final (u0, u1) in const [(.06, .56), (.46, .96)]) {
          final f0 = lerp(a, b, u0), f1 = lerp(a, b, u1);
          if ((f1 - f0).abs() >= 8) c.drawPath(poly([Offset(f0, fy + side * 1.5), Offset(f0 + dir * 4, fy + side * fin), Offset(f1 + dir * 16, fy)]), flat(p.accent));
        }
      }
    }, loud: true);
  }

  /// Wind that curls away from a corner and rolls into a cloud on the floor. [dir] is the side it leaves to.
  void capeVortex(Offset at, {double dir = 1, double size = 1, double life = .3}) {
    final sc = size * scale, x = at.dx, y = at.dy;
    const lobes = <_Lobe>[(0, 0, .96), (.56, -.34, .76), (.62, .34, .66), (-.48, .22, .68), (-.34, -.44, .58)];
    add(life, (c, k, t) {
      final enter = out(clamp01(k / .22)), exit = inn(clamp01((k - .54) / .46)), s = back(clamp01(t / .06)) * (1 - exit);
      if (s < .08) return;
      final cx = x + dir * (46 + 26 * enter) * sc, cy = y + (40 + 20 * enter) * sc;
      if ((1 - exit * .9) * out(clamp01(k / .18)) > .1) {
        final a = Offset(x - dir * 18 * sc, y - 10 * sc), b = Offset(cx - dir * 8 * sc, cy - 6 * sc), m = Offset(lerp(a.dx, b.dx, .48) - dir * 4 * sc, lerp(a.dy, b.dy, .52) + 8 * sc);
        cel(c, Path()
          ..moveTo(a.dx, a.dy)
          ..quadraticBezierTo(m.dx - dir * 5 * sc, m.dy - 7 * sc, b.dx + dir * 5 * sc, b.dy - 9 * sc)
          ..lineTo(b.dx - dir * 9 * sc, b.dy + 9 * sc)
          ..quadraticBezierTo(m.dx + dir * 9 * sc, m.dy + 7 * sc, a.dx - dir * 2 * sc, a.dy + 4 * sc)
          ..close(), p, lw: 1.4, light: const Offset(-2, -2.8), line: p.ink);
      }
      final head = out(clamp01(k / .26)), tail = inn(clamp01((k - .34) / .66));
      if (head - tail > .04) {
        const n = 48;
        Offset spot(double u) {
          if (u < .46) return Offset(x + dir * (-8 + 56 * u / .46) * sc, y + (-8 + 20 * pow(u / .46, 1.05)) * sc);
          final q = (u - .46) / .54, a = pi * .5 - q * pi * 1.62, r = lerp(26, 8, q) * sc;
          return Offset(x + dir * (50 * sc + cos(a) * r), y - 14 * sc + sin(a) * r);
        }

        cel(c, ribbon([for (var i = 0; i <= n; i++) spot(lerp(tail, head, i / n))], (i) => 13 * sc * pow(i / n, .65) * pow(1 - i / n, .6) * 3.1 * (1 - exit * .85)), p, light: const Offset(-2.2, -3.2), line: p.ink);
      }
      final r = 26 * sc * (.54 + .54 * enter) * (1 - exit * .85);
      cloud(c, [for (final (ox, oy, q) in lobes) (Offset(cx + dir * ox * r * .78, cy + oy * r * .78), r * q * (1 + .05 * sin(t * 8 + ox * 4)))], p, lw: 2.1 * min(1, s + .2), line: p.ink, light: Offset(-dir * r * .18, -r * .3), curls: 4, curl: .75, from: -2.4, sweep: 1.95, pen2: 1.3);
    }, loud: true);
  }

  /// Dust behind something that brakes while it moves towards [dir].
  void brakeDust(Offset at, {double dir = 1, double size = 1, double life = .52}) {
    final sc = size * scale, b = -dir;
    const lobes = <_Lobe>[(0, 0, .95), (.68, .16, .78), (1.22, .24, .56), (.42, -.52, .72), (.94, -.34, .58), (-.45, .2, .62)];
    add(life, (c, k, t) {
      final enter = out(clamp01(k / .18)), exit = inn(clamp01((k - .54) / .46)), s = back(clamp01(t / .05)) * (1 - exit);
      if (s < .08) return;
      final r = 21 * sc * (.62 + .46 * enter) * (1 - exit * .85), mid = at + Offset(b * (18 + 18 * enter) * sc, 3 * sc);
      for (final dy in const [-2, 4]) {
        c.drawLine(at + Offset(dir * 10 * sc, (11 + dy) * sc), at + Offset(b * (44 + 28 * enter) * sc, (11 + dy) * sc), pen(p.bare, 2.1 * (1 - exit * .85)));
      }
      cloud(c, [for (final (ox, oy, q) in lobes) (mid + Offset(b * ox * r * .92, oy * r * .82 - enter * 4 * sc), r * q * (1 + .05 * sin(t * 8 + ox * 5)))], p, lw: 1.9 * min(1, s + .2), line: p.ink, light: Offset(dir * r * .18, -r * .36));
      final eye = mid + Offset(b * r * .98, r * .04);
      c.drawPath(Path()..addPolygon([for (var i = 0; i <= 18; i++) if (r * (.38 - .3 * i / 18) case final q) eye + Offset(b * cos(i / 18 * pi * 2.15) * q, sin(i / 18 * pi * 2.15) * q)], false), pen(p.ink, 1.85 * min(1, sc + .2)));
    });
  }

  /// A star with eight points that blazes where something is about to start.
  void ignitionFlare(Offset at, {double r = 74, double life = .22}) {
    r *= scale;
    final rays = [for (var i = 0; i < 14; i++) (a: i / 14 * tau + rnd(-.08, .08), r0: r * rnd(.54, .72), r1: r * rnd(.95, 1.32), w: rnd(1.8, 3))];
    Path flare(double r, double inner) => poly([for (var i = 0; i < 16; i++) at + polar(i / 16 * tau, i.isOdd ? inner : (i % 4 == 0 ? r : r * .84))]);
    add(life, (c, k, t) {
      final exit = inn(clamp01((k - .56) / .44)), s = back(clamp01(k / .34)) * (1 - exit * .9);
      if (s < .08) return;
      for (final n in rays) {
        c.drawPath(needle(at + polar(n.a, n.r0 * (1.1 - .25 * out(k))), at + polar(n.a, n.r1 * (1.08 - .22 * out(k))), n.w * .9 * (1 - exit * .8)), flat(p.bare));
      }
      c
        ..drawPath(flare(r * s, r * .16 * s), flat(p.accent))
        ..drawPath(flare(r * .42 * s, r * .1 * s), flat(p.fill));
    }, loud: true);
  }

  /// A beam that leaves the ground at [at] with clouds round its foot, a ring round its middle and a round button on top.
  void beamJet(Offset at, {double height = 148, double width = 34, double life = .46, bool orb = true}) {
    height *= scale;
    width *= scale;
    final sc = scale, x = at.dx;
    const lobes = <_Lobe>[(.42, .08, .78), (.88, -.1, .96), (1.32, .04, .74), (1.12, -.44, .64), (.68, -.42, .58)];
    add(life, (c, k, t) {
      final shoot = out(clamp01(k / .28)), exit = inn(clamp01((k - .36) / .64)), W = width * back(clamp01(t / .08)) * (1 - exit * .95), low = at.dy + 8, top = at.dy - height * (.3 + .78 * shoot);
      if (W < 1.4) return;
      final r = 23 * sc * (.5 + .56 * shoot) * (1 - exit * .85), pad = 11 * sc * (1 - exit * .85);
      for (final side in const [-1.0, 1.0]) {
        cloud(c, [for (final (ox, oy, q) in lobes) (Offset(x + side * (W * .42 + ox * 52 * sc * (.55 + .52 * shoot)), low + oy * 38 * sc * (.45 + .62 * shoot)), r * q * (1 + .05 * sin(t * 7 + ox * 5)))], p, lw: 2 * (1 - exit * .5), line: p.ink, light: Offset(-side * r * .16, -r * .28), curls: 4, curl: .75, from: -2.4, sweep: 1.95, pen2: 1.3);
      }
      Rect oval(double y, double w, double h) => Rect.fromCenter(center: Offset(x, y), width: w * 2, height: h * 2);
      c
        ..drawOval(oval(low + 4, W * .96, pad), flat(p.deep))
        ..drawOval(oval(low + 4, W * .96, pad), pen(p.ink, 2.6 * (1 - exit * .5)))
        ..drawOval(oval(low - 2, W * .88, pad * .82), flat(p.shade))
        ..drawOval(oval(low - 2, W * .88, pad * .82), pen(p.ink, 2.2 * (1 - exit * .5)));
      final hoop = oval(lerp(low, top, .52), 78 * sc * (.42 + .68 * shoot), 18 * sc * (.42 + .68 * shoot)), lw = 6.5 * sc * (1 - exit * .9);
      if (lw > .5) {
        c
          ..drawArc(hoop, pi, pi, false, pen(p.ink, lw + 3.2))
          ..drawArc(hoop, pi, pi, false, pen(p.shade, lw));
      }
      final beam = Path()
        ..moveTo(x - W * .78, low - 2)
        ..lineTo(x - W * .3, top)
        ..lineTo(x + W * .3, top)
        ..lineTo(x + W * .78, low - 2)
        ..quadraticBezierTo(x, low + pad * .55, x - W * .78, low - 2)
        ..close();
      c
        ..drawPath(beam, pen(p.ink, 3.4 * (1 - exit * .5)))
        ..drawPath(beam, flat(p.shade))
        ..save()
        ..clipPath(beam)
        ..drawPath(poly([Offset(x - W * .46, low + 4), Offset(x - W * .16, top), Offset(x + W * .16, top), Offset(x + W * .46, low + 4)]), flat(p.fill))
        ..drawLine(Offset(x - W * .22, low - 6), Offset(x - W * .08, top + 18), pen(p.line, 1.3))
        ..drawLine(Offset(x + W * .24, low - 12), Offset(x + W * .1, top + 26), pen(p.line, 1.3))
        ..restore();
      if (lw > .5) {
        c
          ..drawArc(hoop, 0, pi, false, pen(p.ink, lw + 3.2))
          ..drawArc(hoop, 0, pi, false, pen(p.fill, lw));
      }
      if (exit < .74) {
        final s = (1 - exit / .74) * back(clamp01(t / .07)), y = top + 4;
        Offset to(double u, double v) => Offset(x + W * u * s, y + v * s * sc);
        c
          ..drawPath(poly([to(-.96, 22), to(-.48, -4), to(-.34, 32), to(-.14, 4), to(0, 42), to(.14, 4), to(.34, 32), to(.48, -4), to(.96, 22), to(.54, -14), to(-.54, -14)]), flat(p.accent))
          ..drawPath(poly([to(-.36, 10), to(0, 24), to(.36, 10), to(0, -8)]), flat(p.fill));
      }
      final ball = 19 * sc * fall(k, .56);
      if (orb && exit < .8 && ball > 3) {
        final o = Offset(x, top - ball * .82), q = ball * .46, line = pen(p.fill, max(1.6, ball * .16));
        c
          ..drawCircle(o, ball, flat(p.ink))
          ..drawCircle(o, ball, pen(p.fill, 2.8 * min(1, sc + .2)))
          ..drawLine(o + Offset(0, q), o - Offset(0, q), line)
          ..drawLine(o + Offset(-q * .85, -q * .15), o - Offset(0, q), line)
          ..drawLine(o + Offset(q * .85, -q * .15), o - Offset(0, q), line);
      }
    }, loud: true);
  }

  /// A ring of smoke on a curling tail.
  void smokeRingWisp(Offset at, {double r = 28, double life = .96}) {
    r *= scale;
    final ph = rnd(tau), sc = scale, x = at.dx, y = at.dy;
    add(life, (c, k, t) {
      final enter = out(clamp01(k / .32)), s = back(clamp01(t / .18)) * fall(k, .58);
      if (s < .06) return;
      final mid = Offset(x - 14 * enter * sc, y - (24 + 34 * enter) * sc), left = 1 - inn(clamp01((k - .24) / .56));
      if (left > .08) {
        final y0 = y - 6 * (1 - left), y1 = mid.dy + r * .36, w0 = 2 * left, w1 = 9.5 * left * s * sc;
        cel(c, Path()
          ..moveTo(x + 6 * sc, y0)
          ..cubicTo(x + 22 * sc, lerp(y0, y1, .35), mid.dx - 22 * sc, lerp(y0, y1, .68), mid.dx + w1, y1)
          ..lineTo(mid.dx - w1 * .6, y1)
          ..cubicTo(mid.dx - 30 * sc, lerp(y0, y1, .68), x + 12 * sc, lerp(y0, y1, .35), x + 6 * sc - w0, y0)
          ..close(), p, lw: 1.15, light: const Offset(-1.5, -2.2));
      }
      final path = Path()..fillType = PathFillType.evenOdd;
      for (final (m, bump) in [(1.0, .11), (.44 + .18 * k, .06)]) {
        path.addPolygon([for (var i = 0; i < 48; i++) if (r * s * m * (1 + bump * sin(i / 48 * tau * 6 + ph + t * 2)) case final q) mid + Offset(cos(i / 48 * tau) * q * 1.15, sin(i / 48 * tau) * q * .48)], true);
      }
      cel(c, path, p, lw: 1.4, light: Offset(-r * .08, -r * .22));
    });
  }

  /// Smoke that rolls out from under something heavy of half width [halfW] and towers up beside it.
  void groundSlamSmoke(Offset at, {double halfW = 128, double height = 112, double life = .66, bool bolts = true}) {
    height *= scale;
    final sc = scale, x = at.dx, y = at.dy;
    const lobes = <_Lobe>[(.36, .02, .72), (.74, -.06, .92), (1.14, -.02, .78), (1.34, -.26, .68), (1.06, -.52, 1.04), (.86, -.92, .96), (.56, -1.1, .76), (.34, -.82, .58)];
    for (final side in const [-1.0, 1.0]) {
      final off = [for (final _ in lobes) (rnd(-.05, .05), rnd(.92, 1.08))];
      add(life, (c, k, t) {
        final roll = out(clamp01(k / .24)), exit = inn(clamp01((k - .56) / .44)), s = back(clamp01(t / .07)) * (1 - exit);
        if (s < .08) return;
        final r = 35 * sc * (.58 + .54 * roll) * (1 - exit * .85);
        cloud(c, [
          for (final (i, (ox, oy, q)) in lobes.indexed) (Offset(x + side * (halfW * .24 + (ox + off[i].$1) * halfW * (.48 + .52 * roll)), y + oy * height * (.42 + .74 * roll) - exit * 12), r * q * off[i].$2 * (1 + .05 * sin(t * 7 + ox * 5))),
        ], p, lw: 2.2 * min(1, s + .2), line: p.ink, light: Offset(-side * r * .22, -r * .34), curls: 6, curl: .76, sweep: 2.05, least: 7);
        if (!bolts || exit >= .55) return;
        final b = (1 - exit / .55) * back(clamp01(t / .08)) * sc;
        for (final (dx, dy, points) in [
          (.22, -height * .44, const [Offset(-4, 6), Offset(14, -36), Offset(2, -30), Offset(26, -86), Offset(0, -18), Offset(12, -22)]),
          (.34, 8.0, const [Offset(0, 0), Offset(48, 22), Offset(26, 6), Offset(62, 12), Offset(14, -4)]),
        ]) {
          c
            ..save()
            ..translate(x + side * halfW * dx, y + dy)
            ..scale(side * b, b)
            ..drawPath(poly(points), flat(p.accent))
            ..restore();
        }
      }, loud: true);
    }
  }

  /// A tail that something leaves behind when it zips up, and the ring of smoke where it stood.
  void zipTail(Offset at, {double height = 175, double width = 34, double life = .38}) {
    height *= scale;
    width *= scale;
    final sc = scale, x = at.dx, y = at.dy, lobes = [for (var i = 0; i < 9; i++) (cos(i / 9 * tau) * 52 * sc, sin(i / 9 * tau) * 16 * sc, rnd(15, 22) * sc)];
    add(life, (c, k, t) {
      final zip = out(clamp01(k / .34)), exit = inn(clamp01((k - .34) / .66)), s = back(clamp01(t / .08)) * (1 - exit), wide = .58 + .56 * zip;
      if (s < .06) return;
      cloud(c, [for (final (ox, oy, r) in lobes) (Offset(x + ox * wide, y + 48 * sc + oy * wide), r * s)], p, lw: 1.9 * min(1, s + .2), line: p.ink, light: const Offset(-4, -8));
      final low = y + 46 * sc, top = low - height * (.35 + .85 * zip), w = width * (1 - exit * .92);
      if (w > 1.5) {
        cel(c, Path()
          ..moveTo(x - w * .68, top)
          ..quadraticBezierTo(x - w * .22, lerp(top, low, .52), x, low)
          ..quadraticBezierTo(x + w * .22, lerp(top, low, .52), x + w * .68, top)
          ..close(), p, lw: 1.4, light: const Offset(-2.2, -3.2), line: p.ink);
      }
      for (final side in const [-1.0, 1.0]) {
        final foot = Offset(x + side * 68 * sc, y + 32 * sc), line = pen(p.bare, 2 * (1 - exit));
        c
          ..drawLine(foot, foot + Offset(side * 6, -20 * sc), line)
          ..drawLine(foot + Offset(side * 12, 8 * sc), foot + Offset(side * 18, -6 * sc), line);
      }
    }, loud: true);
  }

  /// A card that turns into a blade and leaves upwards, melting into a tail, over a hollow ring of smoke.
  void dialogZipDismiss(Offset at, {double bladeW = 54, double bladeH = 128, double tailH = 148, double life = .4}) {
    final sc = scale, x = at.dx;
    const lobes = [(-.05, 1.0, .96, 24.0), (.48, 1.04, 1.02, 22.0), (1.05, .98, 1.08, 25.0), (1.62, .96, 1.12, 26.0), (2.2, 1.02, 1.04, 23.0), (2.76, 1.05, .96, 24.0), (3.32, 1.02, .94, 22.0), (3.96, .96, .92, 20.0), (4.68, .92, .9, 19.0), (5.38, .98, .92, 21.0)];
    add(life, (c, k, t) {
      final zip = out(clamp01(k / .34)), exit = inn(clamp01((k - .42) / .58)), s = back(clamp01(t / .06)) * (1 - exit), edge = min(1.0, s + .2);
      if (s < .06) return;
      final y = at.dy + 54 * sc, rx = 56 * sc * (.64 + .44 * zip), ry = 21 * sc * (.64 + .44 * zip);
      cloud(c, [for (final (a, u, v, r) in lobes) (Offset(x + cos(a) * rx * u, y + sin(a) * ry * v), r * sc * s)], p, lw: 2.3 * edge, line: p.ink, light: Offset(-4 * sc, -9 * sc));
      final hole = poly([for (var i = 0; i < 36; i++) if (1 + .09 * sin(i / 36 * tau * 7 + .6) case final q) Offset(x + cos(i / 36 * tau) * rx * .6 * q, y - 2 * sc + sin(i / 36 * tau) * ry * .64 * q)]);
      c
        ..drawPath(hole, flat(p.night ? p.line : p.fill))
        ..drawPath(hole, pen(p.ink, 2.6 * edge));
      for (final (x0, y0, x1, y1, w) in const [(-64, -16, -78, -38, 2.4), (-52, -22, -60, -34, 1.8), (-74, -4, -84, -12, 1.6), (48, -22, 58, -42, 2.5), (60, -18, 72, -32, 1.9), (72, -10, 82, -18, 1.5)]) {
        c.drawLine(Offset(x + x0 * sc, y + y0 * sc), Offset(x + x1 * sc, y + y1 * sc), pen(p.bare, w * (1 - exit * .85)));
      }
      final tip = y - 4 * sc, h = bladeH * sc * (.82 + .22 * zip), w = bladeW * sc * (1 - exit * .72), low = tip - tailH * sc * (.64 + .36 * zip), top = low - h, slant = 16 * sc, thick = 10 * sc * (1 - exit * .65);
      if (w <= 3) return;
      final l = x - w / 2, r = x + w / 2, tl = x - w * .34, tr = x + w * .34, q = 10 * sc;
      final side = Path()
        ..moveTo(r - 3, top - slant)
        ..lineTo(r + thick, top - slant + 4 * sc)
        ..quadraticBezierTo(r + thick + 2, top - slant + 12 * sc, r + thick, top - slant + 22 * sc)
        ..lineTo(r + thick, low - slant * .55)
        ..quadraticBezierTo(r + thick, low - slant * .55 + 12 * sc, r - 2, low - slant * .25)
        ..close();
      final body = Path()
        ..moveTo(l, top + q)
        ..quadraticBezierTo(l, top, l + q, top - slant * .25)
        ..lineTo(r - q * .7, top - slant)
        ..quadraticBezierTo(r, top - slant - 2, r, top - slant + q)
        ..lineTo(r, low - slant * .35)
        ..quadraticBezierTo(r, low - slant * .1, tr, low + 2 * sc)
        ..quadraticBezierTo(lerp(tr, x, .38), lerp(low, tip, .55), x, tip)
        ..quadraticBezierTo(lerp(tl, x, .38), lerp(low, tip, .55), tl, low + 8 * sc)
        ..quadraticBezierTo(l, low + 6 * sc, l, low - 4 * sc)
        ..close();
      final dark = Path()
        ..moveTo(tl - 4, low - 8 * sc)
        ..quadraticBezierTo(x - w * .04, lerp(low, tip, .46), x, tip)
        ..lineTo(x + 6 * sc, tip)
        ..quadraticBezierTo(tr + 2, lerp(low, tip, .6), tl - 4, low - 8 * sc)
        ..close();
      c
        ..drawPath(side, flat(p.shade))
        ..drawPath(side, pen(p.ink, 2.8 * (1 - exit * .45)))
        ..drawPath(body, flat(p.fill))
        ..save()
        ..clipPath(body)
        ..drawPath(dark, flat(p.shade))
        ..drawPath(poly([Offset(x - w * .16, low - 22 * sc), Offset(x + w * .16, low - 26 * sc), Offset(x + 1.5 * sc, tip - 8 * sc)]), flat(p.fill))
        ..drawPath(poly([Offset(x + w * .08, top - slant * .55), Offset(x + w * .16, top - slant * .65), Offset(x + w * .06, top + h * .42)]), flat(p.shade));
      for (final (u, a, b, lw) in [(-.22, low - 12 * sc, lerp(low, tip, .72), 1.6), (.24, low - 20 * sc, lerp(low, tip, .68), 1.7), (.04, low + 14 * sc, lerp(low, tip, .92), 1.5)]) {
        c.drawLine(Offset(x + w * u, a), Offset(x + w * u * .22, b), pen(p.ink, lw * (1 - exit * .6)));
      }
      c
        ..restore()
        ..drawPath(body, pen(p.ink, 3 * (1 - exit * .45)));
    }, loud: true);
  }

  /// A cut that goes all the way round a box: its back half onto [behind], its front half onto this sheet. Its splinters
  /// stay out of [clear], where there is something to read.
  void slashWrap(Offset at, Size box, {double life = .36, Fx? behind, Rect? clear}) {
    final sc = scale, rx = box.width * .62, ry = box.height * .38, w = box.width, h = box.height;
    if (!stage.strength.loud) return;
    (behind ?? this).layer.cut(life, (c, k, t) {
      final head = out(clamp01(k / .34)), tail = inn(clamp01((k - .22) / .78));
      if (head - tail < .04) return;
      const n = 22;
      Offset spot(int i, double by) {
        final a = lerp(lerp(-.95, .38, tail), lerp(-.95, .38, head), i / n), th = sin(i / n * pi) * by * sc * (1 - tail * .7);
        return at + Offset(cos(a) * (rx + th) - sin(a) * 16, sin(a) * (ry + th) - 10);
      }

      final path = poly([for (var i = 0; i <= n; i++) spot(i, 14), for (var i = n; i >= 0; i--) spot(i, -6)]);
      c
        ..drawPath(path, flat(p.accent))
        ..drawPath(path, pen(p.ink, 2.6));
    });
    layer.cut(life, (c, k, t) {
      final head = out(clamp01(k / .32)), tail = inn(clamp01((k - .22) / .78));
      if (head - tail < .04) return;
      const n = 26;
      Offset spot(int i, double bx, double by) {
        final a = lerp(lerp(.18, 2.95, tail), lerp(.18, 2.95, head), i / n), e = pow(sin(i / n * pi), .78) * (1 - tail * .72) * sc;
        return at + Offset(cos(a) * (rx + bx * e), 8 + sin(a) * (ry + by * e) - cos(a) * 18);
      }

      final path = poly([for (var i = 0; i <= n; i++) spot(i, 14, 12), for (var i = n; i >= 0; i--) spot(i, -9, -7)]);
      c
        ..drawPath(path, flat(p.accent))
        ..drawPath(Path()..addPolygon([for (var i = 0; i <= n; i++) spot(i, 5, 4)], false), pen(p.fill, 3.2 * (1 - tail * .7)))
        ..drawPath(path, pen(p.ink, 2.6 * (1 - tail * .5)));
    });
    final splinters = <(double, double, double, double, double, double, double, bool)>[
      (-w * .3, -h * .62, -58, -82, 30, 13, -.68, false), (w * .36, h * .44, 72, 46, 24, 10, .52, false), (w * .16, h * .66, 36, 78, 28, 12, 1.15, false), (-w * .56, -h * .24, -84, -32, 18, 8, -.95, false), //
      (-w * .16, -h * .74, -24, -76, 16, 7, -.35, true), (w * .5, h * .62, 68, 64, 15, 6, .75, true), (-w * .42, h * .66, -62, 68, 16, 6, -1.1, true),
    ];
    crystals(at, life: life * 1.15, [
      for (final (x, y, vx, vy, l, wide, turn, chip) in splinters)
        (x, clear == null || !clear.inflate(l * .5).contains(at + Offset(x, y)) ? y : (y < 0 ? clear.top - l * .6 : clear.bottom + l * .6) - at.dy, vx, vy, l, wide, turn, chip),
    ]);
  }

  /// Crystals that drift apart: place, speed, length, width, turn, and whether it is only a chip.
  void crystals(Offset at, List<(double x, double y, double vx, double vy, double l, double w, double turn, bool chip)> all, {double life = .4}) {
    final sc = scale;
    for (final (x, y, vx, vy, l, w, turn, chip) in all) {
      add(life, (c, k, t) {
        final s = back(clamp01(t / .08)) * fall(k, .52) * sc;
        if (s < .1) return;
        c
          ..translate(at.dx + x + vx * out(k) * .45 * sc, at.dy + y + vy * out(k) * .45 * sc)
          ..rotate(turn + k * .35);
        crystal(c, l * s, w * s, p, chip: chip);
      }, loud: true);
    }
  }

  /// A star with heavy ink. [twice] lays a second one in the accent colour on it.
  void inkBurst(Offset at, {double r = 138, int spikes = 16, double life = .38, bool twice = false}) {
    if (!stage.strength.loud) return;
    r *= scale;
    final n = spikes * 2, turn = rnd(.2), tips = [for (var i = 0; i < n; i++) (a: turn + i / n * tau + (i.isOdd ? 0 : rnd(-.04, .04)), m: i.isOdd ? rnd(.42, .54) : rnd(.84, 1.18))], inner = [for (var i = 0; i < n; i++) (a: turn + i / n * tau + .14, m: i.isOdd ? rnd(.3, .4) : rnd(.62, .84))];
    layer.cut(life, (c, k, t) {
      final s = r * back(clamp01(t / .07)) * fall(k, .52);
      if (s < r * .08) return;
      Offset to(({double a, double m}) q, double flat) => at + Offset(cos(q.a) * s * q.m, sin(q.a) * s * q.m * flat);
      if (twice) {
        c
          ..drawPath(poly([for (final q in tips) to(q, .92)]), flat(p.shade))
          ..drawPath(poly([for (final q in inner) to(q, .88)]), flat(p.accent));
        return;
      }
      final line = pen(p.ink, 2.6 * min(1, s / r + .2), round: false);
      for (var i = 0; i < spikes; i++) {
        final path = poly([at, to(tips[(i * 2 + n - 1) % n], .82), to(tips[i * 2], .82), to(tips[i * 2 + 1], .82)]);
        c
          ..drawPath(path, flat(i.isEven ? p.accent : p.shade))
          ..drawPath(path, line);
      }
    });
  }

  /// Smoke that sweeps round the foot of a control that is thinking hard.
  void auraSwirl(Offset at, {double halfW = 92, double life = .72}) {
    final sc = scale, x = at.dx, y = at.dy;
    const right = <_Lobe>[(.78, .14, 19), (1.02, .02, 16), (.94, .34, 14), (.56, .36, 13)], left = <_Lobe>[(-.92, .04, 18), (-1.06, -.14, 14), (-.78, .26, 14)];
    add(life, (c, k, t) {
      final enter = out(clamp01(k / .24)), s = back(clamp01(t / .1)) * fall(k, .58);
      if (s < .08) return;
      Offset to(double u, double v) => Offset(x + halfW * u, y + v * sc);
      void sweep(List<Offset> q) => cel(c, Path()
        ..moveTo(q[0].dx, q[0].dy)
        ..cubicTo(q[1].dx, q[1].dy, q[2].dx, q[2].dy, q[3].dx, q[3].dy)
        ..quadraticBezierTo(q[4].dx, q[4].dy, q[5].dx, q[5].dy)
        ..close(), p, lw: 1.4, light: const Offset(-2, -2.8), line: p.ink);
      sweep([to(-1.02, -4), to(-1.15, 36), to(-.1, 48), to(.28, 34), to(-.34, 34), to(-.74, 10)]);
      sweep([to(.98, 8), to(.92, 44), to(.14, 48), to(-.18, 38), to(.42, 34), to(.68, 12)]);
      for (final (lobes, side) in const [(left, -1.0), (right, 1.0)]) {
        cloud(c, [for (final (ox, oy, r) in lobes) (Offset(x + ox * halfW * (.86 + .16 * enter), y + oy * 36 * sc), r * sc * s)], p, lw: 1.9 * min(1, s + .2), line: p.ink, light: Offset(-side * 4 * sc, -7 * sc));
      }
    }, loud: true);
  }

  /// A cut along the lower edge of something [w] wide.
  void seamSlash(Offset at, {double w = 200, double life = .16}) {
    final sc = scale, x = at.dx, y = at.dy;
    add(life, (c, k, t) {
      final head = out(clamp01(k / .34)), tail = inn(clamp01((k - .32) / .68)), s = back(clamp01(t / .05)) * (1 - tail * .85);
      if (head - tail < .04) return;
      final belly = Path()
        ..moveTo(x - w * .46, y - 10 * sc)
        ..quadraticBezierTo(x, y + 30 * sc * s, x + w * .46, y - 10 * sc)
        ..quadraticBezierTo(x, y + 10 * sc * s, x - w * .46, y - 10 * sc)
        ..close();
      final blade = Path()
        ..moveTo(x - w * .68, y + 46 * sc)
        ..quadraticBezierTo(x + w * .14, y + 66 * sc, x + w * .66, y - 28 * sc)
        ..quadraticBezierTo(x + w * .04, y + 36 * sc, x - w * .68, y + 46 * sc)
        ..close();
      c
        ..drawPath(belly, flat(p.accent))
        ..drawPath(belly, pen(p.ink, 2.6 * s))
        ..drawPath(blade.shift(Offset(0, 4.5 * sc * s)), flat(p.accent))
        ..drawPath(blade, flat(p.shade))
        ..save()
        ..clipPath(blade)
        ..drawPath(blade.shift(Offset(-4 * sc, -6 * sc)), flat(p.fill))
        ..restore()
        ..drawPath(blade, pen(p.ink, 2.8 * s));
    }, loud: true);
  }

  /// A cut in the shape of a Z over a box of [w] by [h], with crystals.
  void zSlash(Offset at, {double w = 196, double h = 54, double life = .24}) {
    final sc = scale, a = w * .52, b = h * .88, z = [at + Offset(-a * 1.1, -b * .42), at + Offset(a * 1.06, -b * 1.28), at + Offset(-a * 1.02, b * 1.26), at + Offset(a * 1.14, b * .36)];
    Path cut(double q) => poly([z[0], z[1] + Offset(q * 1.4, -q * .9), z[2] + Offset(q * 1.6, -q * .5), z[3], z[2] + Offset(-q * 1.4, q * .9), z[1] + Offset(-q * 1.6, q * .5)]);
    add(life, (c, k, t) {
      final s = back(clamp01(t / .05)) * fall(k, .52);
      if (s < .08) return;
      c
        ..drawPath(cut(8.2 * sc * s), pen(p.ink, 2.8 * s, round: false))
        ..drawPath(cut(8.2 * sc * s), flat(p.accent))
        ..drawPath(cut(3.4 * sc * s), flat(p.fill));
      for (final (x, y, l, wide, turn) in const [(-.82, -1.05, 24.0, 9.5, -.72), (-.24, -.82, 18.0, 7.5, -.28), (.96, -.88, 26.0, 10.5, .65), (-.92, .84, 18.0, 7.5, -1.15), (.28, 1.05, 20.0, 8.0, .12), (.84, .92, 24.0, 9.5, .88)]) {
        c
          ..save()
          ..translate(at.dx + a * x * (.84 + .28 * out(k)), at.dy + b * y * (.84 + .28 * out(k)))
          ..rotate(turn);
        crystal(c, l * sc * s, wide * sc * s, p, lw: 2 * s);
        c.restore();
      }
    }, loud: true);
  }

  /// A gleam in the shape of a cross, with two small stars.
  void starNova(Offset at, {double r = 84, double life = .34}) {
    final sc = scale;
    Path cross(double v, double h, double d, double w) => poly([
          for (final (x, y) in [(0.0, -v), (w, -w), (d, -d), (w * 1.15, -w * .45), (h, 0.0), (w * 1.15, w * .45), (d, d), (w, w), (0.0, v), (-w, w), (-d, d), (-w * 1.15, w * .45), (-h, 0.0), (-w * 1.15, -w * .45), (-d, -d), (-w, -w)]) at + Offset(x, y),
        ]);
    add(life, (c, k, t) {
      final s = back(clamp01(t / .06)) * fall(k, .54), R = r * sc * s;
      if (s < .08) return;
      final big = cross(R * 1.12, R * .9, R * .46, R * .16);
      c
        ..drawPath(big, pen(p.ink, 3 * s, round: false))
        ..drawPath(big, flat(p.accent))
        ..drawPath(cross(R * .68, R * .54, R * .24, R * .09), flat(p.fill));
      for (final (x, y, q) in const [(-36.0, -54.0, 9.5), (-98.0, 52.0, 10.5)]) {
        final small = star(q * sc * s).shift(at + Offset(x, y) * (sc * (.88 + .24 * out(k))));
        c
          ..drawPath(small, flat(p.accent))
          ..drawPath(small, pen(p.ink, 2 * s));
      }
    }, loud: true);
  }

  /// The trail of something that flies along [way], a curve from 0 to 1. It has arrived at [arrive] of its [life]; see
  /// [flight] for where the thing itself is and how it leans.
  void itanoContrail(Offset Function(double u) way, {double width = 16, double life = .56, double arrive = .62, bool flames = false, double body = 90}) {
    final sc = scale;
    add(life, (c, k, t) {
      final head = _ease(clamp01(k / arrive)), tail = inn(clamp01((k - .16) / .84)), exit = inn(clamp01((k - arrive) / max(.01, 1 - arrive)));
      if (head - tail < .025 || exit > .96) return;
      const n = 46;
      cel(c, ribbon([for (var i = 0; i <= n; i++) way(lerp(tail, head, i / n))], (i) => width * sc * pow(i / n, .45) * (.4 + .65 * sin(i / n * pi * .88)) * (1 - exit * .94) * (1 + .22 * sin(i / n * 20 + t * 6)) * .52), p, lw: 1.45, light: Offset(-2 * (1 - exit * .5), -2.8 * (1 - exit * .5)), line: p.ink);
      if (!flames || k >= arrive) return;
      final to = way(min(1, head + .005)) - way(max(0, head - .005)), s = out(clamp01(k / arrive / .16)) * sc, l = 38 * s;
      c
        ..translate(way(head).dx, way(head).dy)
        ..rotate(to.direction)
        ..translate(-body * .44, 0)
        ..drawPath(poly([const Offset(4, 0), Offset(-l * .68, -11.5 * s), Offset(-l * .36, -3.8 * s), Offset(-l * 1.08, 0), Offset(-l * .36, 3.8 * s), Offset(-l * .68, 11.5 * s)]), flat(p.accent));
    }, loud: true);
  }

  /// The roller at the lower edge of a scroll of [w] by [h] that opens below [at], with wind on both sides. The paper
  /// itself is [unfurled] of its height at the same moment.
  void scrollUnfurl(Offset at, {double w = 164, double h = 128, double life = .34, double from = 0}) {
    final sc = scale, x = at.dx;
    add(life, (c, k, t) {
      final open = unfurled(k, from), tuck = inn(clamp01((k - .8) / .2)), s = back(clamp01(t / .055)) * (1 - tuck);
      if (s > .06) _roller(c, Offset(x, at.dy + h * open + tuck * 5 * sc), (w + 14) * s, (18 - 4.5 * open) * sc * s, (open * 3.4) % 1, s);
      final wind = out(clamp01((k - .08) / .24)) * fall(k, .62);
      if (wind < .06) return;
      for (final side in const [-1.0, 1.0]) {
        final b = Offset(x + side * (w * .5 + 2), at.dy + h * open * .44), r = (18 + 32 * open) * sc * wind;
        cel(c, Path()
          ..moveTo(b.dx, b.dy)
          ..cubicTo(b.dx + side * r * .9, b.dy + 10 * sc, b.dx + side * r * .25, b.dy + 40 * sc, b.dx + side * r * 1.12, b.dy + 30 * sc)
          ..quadraticBezierTo(b.dx + side * r * 1.38, b.dy + 20 * sc, b.dx + side * r * 1.15, b.dy + 11 * sc)
          ..quadraticBezierTo(b.dx + side * r * .92, b.dy + 20 * sc, b.dx + side * r * .72, b.dy + 24 * sc)
          ..cubicTo(b.dx + side * r * .12, b.dy + 28 * sc, b.dx + side * r * .6, b.dy + 10 * sc, b.dx, b.dy + 6.5 * sc)
          ..close(), p, lw: 1.3, light: Offset(-1.5 * wind, -2.1 * wind), line: p.ink);
      }
    });
  }

  void _roller(Canvas c, Offset at, double w, double h, double band, double s) {
    final body = RRect.fromRectAndRadius(Rect.fromCenter(center: at, width: w, height: h), Radius.circular(h / 2)), y = at.dy + (band - .5) * h * .9;
    c
      ..drawRRect(body, flat(p.shade))
      ..save()
      ..clipRRect(body)
      ..drawRect(Rect.fromLTWH(at.dx - w / 2, at.dy - h / 2, w, h * .44), flat(p.fill))
      ..drawLine(Offset(at.dx - w * .42, y), Offset(at.dx + w * .42, y), pen(p.line, 1.4 * s))
      ..restore()
      ..drawRRect(body, pen(p.ink, 2.8 * s));
    for (final side in const [-1, 1]) {
      final cap = at + Offset(side * w * .45, 0);
      c
        ..drawOval(Rect.fromCenter(center: cap, width: 10.4 * scale * s, height: h * .92), flat(p.ink))
        ..drawCircle(cap, 2 * scale * s, flat(p.fill));
    }
  }

  /// The scroll rolls up, thickens and pops into a ring of smoke. The paper is [rolledShut] at the same moment.
  void scrollRollShut(Offset at, {double w = 164, double h = 128, double life = .4, double from = 1}) {
    final sc = scale, x = at.dx, y = at.dy;
    add(life, (c, k, t) {
      final open = rolledShut(k, from), poof = clamp01((k - .44) / .56), bloom = out(clamp01(poof / .36)), s = bloom * fall(poof, .48);
      if (s > .06) {
        final wide = (.5 + .72 * out(poof)) * sc, mid = Offset(x, y + (44 + 14 * out(poof)) * sc), hole = (.42 + .85 * out(poof)) * sc * min(1, bloom * 1.2);
        cloud(c, [for (var i = 0; i < 8; i++) (mid + Offset(cos(i / 8 * tau) * 34, sin(i / 8 * tau) * 21) * wide, (i.isOdd ? 18 : 15) * sc * s)], p, lw: 2 * min(1, s + .15), line: p.ink, light: Offset(-4 * sc, -7 * sc));
        final eye = Rect.fromCenter(center: mid - Offset(0, 2 * sc), width: 42 * hole, height: 26 * hole);
        c
          ..drawOval(eye, flat(p.night ? p.line : p.fill))
          ..drawOval(eye, pen(p.ink, 2.3 * s));
      }
      final gone = inn(clamp01((k - .56) / .22)), g = back(clamp01(t / .045)) * (k > .48 && k < .62 ? 1 + .1 * sin((k - .48) / .14 * pi) : 1) * (1 - gone), rolled = 1 - open, rw = lerp(w + 10, min(108, w * .7), rolled) * g, rh = lerp(14, 32, rolled) * sc * g;
      if (g < .06 || rw < 6 || rh < 3) return;
      final mid = Offset(x, y + h * open + 6 * sc - gone * 10 * sc), body = RRect.fromRectAndRadius(Rect.fromCenter(center: mid, width: rw, height: rh), Radius.circular(rh * .48)), band = mid.dy + (.5 - (rolled * 3.8) % 1) * rh * .85, cap = mid - Offset(rw * .38, 0);
      Rect oval(double u, double v) => Rect.fromCenter(center: cap, width: rh * u * 2, height: rh * v * 2);
      c
        ..drawRRect(body, flat(p.shade))
        ..save()
        ..clipRRect(body)
        ..drawRect(Rect.fromLTWH(x - rw / 2, mid.dy - rh / 2, rw, rh * .46), flat(p.fill))
        ..drawLine(Offset(x - rw * .26, band), Offset(x + rw * .44, band), pen(p.line, 1.4 * g))
        ..restore()
        ..drawRRect(body, pen(p.ink, 2.8 * g))
        ..drawOval(oval(.34, .48), flat(p.shade))
        ..drawOval(oval(.34, .48), pen(p.ink, 2.4 * g))
        ..drawOval(oval(.2, .28), flat(p.ink))
        ..drawOval(oval(.08, .11), flat(p.fill));
      if (rolled > .14) {
        c
          ..drawArc(Rect.fromCircle(center: mid - Offset(rw / 2 + 5 * sc, 0), radius: rh * .7), 2.55, 1.15, false, pen(p.bare, 2 * g))
          ..drawArc(Rect.fromCircle(center: mid + Offset(rw / 2 + 5 * sc, 0), radius: rh * .66), -.55, 1.1, false, pen(p.bare, 2 * g));
      }
    });
  }

  /// Steam that shoots out of both ends of a row of half width [halfW], with wedges at its corners.
  void mechaExhaust(Offset at, {double halfW = 108, double halfH = 20, double life = .34}) {
    final sc = scale;
    const lobes = <_Lobe>[(0, 0, 1), (.46, -.4, .72), (.54, .34, .68), (-.25, -.32, .58)];
    add(life, (c, k, t) {
      final shoot = out(clamp01(k / .28)), exit = inn(clamp01((k - .5) / .5)), s = back(clamp01(t / .06)) * (1 - exit) * sc;
      if (s < .08) return;
      for (final sx in const [-1.0, 1.0]) {
        for (final sy in const [-1.0, 1.0]) {
          final corner = at + Offset(sx * (halfW - 6), sy * halfH);
          for (final (da, l, w) in const [(-.22, 42.0, 11.0), (.16, 30.0, 8.5)]) {
            final way = polar(atan2(sy * .85, sx * .9) + da, 1), side = Offset(-way.dy, way.dx) * (w * .5 * s);
            c.drawPath(poly([corner, corner + way * (l * s) + side, corner + way * (l * s) - side]), flat(p.accent));
          }
        }
        for (final oy in const [-10.0, 12.0]) {
          final a = at + Offset(sx * (halfW - 2), oy * sc), b = a + Offset(sx * (34 + 30 * shoot) * sc, 0), r = 13 * sc * (.55 + .52 * shoot) * (1 - exit * .85);
          cel(c, poly([a - Offset(0, 4 * s), b - Offset(0, 11 * s), b + Offset(0, 11 * s), a + Offset(0, 4 * s)]), p, lw: 1.3, light: const Offset(-1.5, -2.2), line: p.ink);
          cloud(c, [for (final (ox, y, q) in lobes) (b + Offset(sx * ox * r * .72, y * r * .72), r * q)], p, lw: 1.6 * min(1, s + .2), line: p.ink, light: Offset(-sx * 3 * sc, -5 * sc));
        }
      }
    }, loud: true);
  }

  /// An engine at its limit: smoke, flames and bolts out of a dial of radius [rx].
  void dialBackfire(Offset at, {double rx = 74, double life = .42, bool big = true}) {
    final sc = scale * (big ? 1.18 : 1), up = big ? 1.1 : 1.0;
    for (final side in const [-1.0, 1.0]) {
      smokePlume(at + Offset(side * rx * .28, -6), ang: side < 0 ? -2.26 : -.88, startR: 16, len: 142 * up, headR: 34 * up, life: life);
      if (!big) continue;
      smokePlume(at + Offset(side * rx * .62, 18), ang: side < 0 ? 2.86 : .28, startR: 10, len: 92, headR: 22, life: life * .88);
      animeBolt(at + Offset(side * rx * .72, -rx * .48), at + Offset(side * rx * 1.55, -rx * 1.18), hot: true, life: life * .76);
      animeBolt(at + Offset(side * rx * .24, -rx * .84), at + Offset(side * rx * .57, -rx * 1.64), width: 11, life: life * .72);
    }
    if (big) {
      add(life * .8, (c, k, t) {
        final r = rx * (.98 + 1.05 * out(k)), lw = 7.5 * (1 - inn(k));
        if (lw < .7) return;
        c
          ..drawCircle(at, r, pen(p.accent, lw + 2.4))
          ..drawCircle(at, r * .92, pen(_needle, max(1.2, lw * .45)));
      }, loud: true);
    }
    add(life * .88, (c, k, t) {
      final s = back(clamp01(t / .055)) * fall(k, .46) * sc;
      if (s < .08) return;
      final flame = poly(const [Offset(-4, -14), Offset(44, -36), Offset(22, -11), Offset(66, -13), Offset(28, 7), Offset(56, 25), Offset(16, 16), Offset(32, 40), Offset(-4, 18)]);
      for (final side in const [-1.0, 1.0]) {
        c
          ..save()
          ..translate(at.dx + side * rx * .88, at.dy + 18 * scale)
          ..scale(side * s, s)
          ..drawPath(flame, flat(p.accent))
          ..drawPath(flame, pen(p.ink, 2, round: false))
          ..drawPath(poly(const [Offset(0, -5), Offset(26, -14), Offset(14, 2), Offset(32, 9), Offset(0, 9)]), flat(p.fill))
          ..restore();
      }
    }, loud: true);
  }
}

double _ease(double t) => .5 - .5 * cos(t * pi);

/// Where something is at [k] of its flight along [way], and how it leans, never upside down. It is level at the end.
({Offset at, double lean}) flight(Offset Function(double u) way, double k, {double bank = .56, bool levelStart = false, bool levelEnd = true}) {
  final u = _ease(clamp01(k)), d = way(min(1, u + .005)) - way(max(0, u - .005)), l = max(.001, d.distance);
  var a = (d.dx / l * d.dy / l * 1.48).clamp(-bank, bank);
  if (levelStart) a *= out(clamp01(k / .28));
  if (levelEnd) a *= fall(k, .56);
  return (at: way(u), lean: a);
}

/// The look of the originals, for parts that stay: a card with a thick line and a hard shadow. At rest it is calm.
BoxDecoration mangaCard(A4Colors c, FxColors p, {double radius = 14, double line = 2, Offset shadow = const Offset(3, 3.5), Color? fill, Color? edge, bool flat = false}) => BoxDecoration(
      color: fill ?? (c.dark ? c.surface3 : c.surface),
      border: Border.all(color: edge ?? mangaInk(c, p), width: line),
      borderRadius: BorderRadius.circular(radius),
      boxShadow: flat ? null : [BoxShadow(color: c.dark ? p.deep : p.shade, offset: shadow)],
    );

/// The line round what stays: light on a dark page, ink on a light one.
Color mangaInk(A4Colors c, FxColors p) => c.dark ? c.text : p.ink;

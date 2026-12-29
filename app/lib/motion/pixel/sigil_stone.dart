// The summoning circle of Sigil, from Pixel Worlds, Copyright (c) 2026 Justin Finkelman, MIT licence: a height map of
// stone, lit pixel by pixel by one will-o'-wisp, and crushed to a fixed palette. Its page is 97 by 97; other sizes are
// cut anew into the same stone, with fewer strokes when they get small.
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../kit.dart';
import 'paint.dart';

const _c = 48.0, _disc = 47.6, _runeR = 33.0, sigilRunes = 16;

const _stone = [0xFF020307, 0xFF05060B, 0xFF090B13, 0xFF0E111C, 0xFF141928, 0xFF1B2236, 0xFF242D46, 0xFF2F3B5A, 0xFF3D4D72, 0xFF516590, 0xFF6C83AD, 0xFF0A0813, 0xFF110D20, 0xFFA6B0D2, 0xFFC6CDE4];
const _lit = [0xFF04100F, 0xFF071A1B, 0xFF0B2628, 0xFF103639, 0xFF16494C, 0xFF1F6064, 0xFF2C7C7E, 0xFF40999A, 0xFF5FB8B4, 0xFF8ADBD0, 0xFF2A4A5C, 0xFF386478, 0xFF4C8296, 0xFF68A2B2];
const _wisp = [0xFF0F4A4A, 0xFF14706A, 0xFF1F9A88, 0xFF38C4A6, 0xFF7AECCC, 0xFFC4FFF0, 0xFFF4FFFA];
const _ember = [0xFF3A0A08, 0xFF7C1E12, 0xFFB8421A, 0xFFE0641E, 0xFFF89A38, 0xFFFBE88A];
const _rest = [0xFF030206, 0xFF08060E, 0xFF4A4038, 0xFF8A7C68, 0xFF140A08, 0xFF24100C, 0xFF3A1C14, 0xFF5A2C1C, 0xFF7A4228];

final sigilColors = PixelPalette([..._stone, ..._lit, ..._wisp, ..._ember, ..._rest], spread: 8, swap: (color, role, c) {
  final p = role.colors(A4Colors.night), light = p.shade;
  if (_stone.contains(color)) return turned(color, const Color(0xFF6E48DB), by: .45);
  final lit = _lit.indexOf(color);
  // Dim light only warms the stone. Full of colour it would lie on it in patches.
  if (lit >= 0) return between(turned(color, const Color(0xFF6E48DB), by: .55), turned(color, light, strong: 1.15), const [.3, .3, .35, .4, .5, .6, .75, .9, 1.0, 1.0, .35, .45, .55, .7][lit]);
  // Red, so that a circle that failed is not taken for an amber one at work.
  if (_ember.contains(color) || _rest.indexOf(color) > 3) return turned(color, FxRole.danger.colors(A4Colors.night).deep, by: .6);
  final i = _wisp.indexOf(color);
  if (i < 0) return color;
  // The wisp itself burns in the very colours of the role.
  return [between(p.line.toARGB32(), p.deep.toARGB32(), .5), p.deep.toARGB32(), between(p.deep.toARGB32(), light.toARGB32(), .6), light.toARGB32(), p.accent.toARGB32(), between(p.accent.toARGB32(), p.fill.toARGB32(), .6), p.fill.toARGB32()][i];
});

double _mix(double a, double b, double t) => a + (b - a) * t;

/// Sixteen signs of a few straight strokes on 5 by 7. They are made up: none is a letter.
const _signs = <List<List<(double, double)>>>[
  [[(1, 0), (1, 7)], [(1, 2), (4, 0)], [(1, 4), (4, 2)]], //
  [[(0, 7), (0, 0), (3, 2), (3, 7)]],
  [[(1, 0), (1, 7)], [(1, 2), (4, 3.5), (1, 5)]],
  [[(1, 0), (1, 7)], [(1, 1), (4, 3)], [(1, 3), (4, 5)]],
  [[(1, 0), (1, 7)], [(1, 0), (4, 2), (1, 4)], [(1, 4), (4, 7)]],
  [[(4, 1), (1, 3.5), (4, 6)]],
  [[(0, 1), (4, 6)], [(4, 1), (0, 6)]],
  [[(1, 0), (1, 7)], [(1, 0), (4, 2), (1, 4)]],
  [[(0, 0), (0, 7)], [(4, 0), (4, 7)], [(0, 2), (4, 5)]],
  [[(2, 0), (2, 7)], [(0, 2.5), (4, 4.5)]],
  [[(2, 0), (0, 2), (2, 4)], [(2, 3), (4, 5), (2, 7)]],
  [[(2, 0), (2, 7)], [(2, 0), (0, 2)], [(2, 7), (4, 5)]],
  [[(2, 0), (2, 7)], [(2, 3.5), (0, .5)], [(2, 3.5), (4, .5)]],
  [[(3.5, 0), (.5, 2.3), (3.5, 4.7), (.5, 7)]],
  [[(2, 0), (2, 7)], [(2, 0), (0, 2.5)], [(2, 0), (4, 2.5)]],
  [[(1, 0), (1, 7)], [(1, 0), (4, 1.7), (1, 3.5), (4, 5.2), (1, 7)]],
];

/// The crack that opens when it fails: from rim to rim, with two branches.
const _crack = <List<(double, double)>>[
  [(8, 31), (20, 37), (26, 34), (37, 43), (46, 45), (53, 54), (62, 57), (69, 66), (80, 68), (90, 77)], //
  [(46, 45), (44, 56), (38, 64), (39, 74)],
  [(62, 57), (66, 47), (64, 38), (70, 30)],
];
const _old = <List<(double, double)>>[
  [(8, 61), (12, 65), (13, 70), (18, 74), (19, 79)], //
  [(13, 70), (9, 74), (10, 78)],
  [(88, 24), (83, 28), (82, 34), (76, 38), (75, 44)],
  [(82, 34), (87, 37)],
  [(62, 88), (60, 82), (63, 77), (61, 72)],
  [(33, 8), (36, 12), (34, 17), (38, 20)],
];

Float32List _soft(Float32List a, int w, int h, int r) {
  final t = Float32List(a.length), o = Float32List(a.length), n = 2 * r + 1;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      var s = 0.0;
      for (var k = -r; k <= r; k++) {
        s += a[y * w + (x + k).clamp(0, w - 1)];
      }
      t[y * w + x] = s / n;
    }
  }
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      var s = 0.0;
      for (var k = -r; k <= r; k++) {
        s += t[(y + k).clamp(0, h - 1) * w + x];
      }
      o[y * w + x] = s / n;
    }
  }
  return o;
}

/// What is cut into the stone for one size: [n] pixels across, [s] of them for a unit of the page.
class _Slab {
  _Slab(this.n) : s = n / 97 {
    _bake();
  }
  static final _all = <int, _Slab>{};
  static _Slab of(int n) {
    if (_all.length > 3 && !_all.containsKey(n)) _all.remove(_all.keys.first);
    return _all[n] ??= _Slab(n);
  }

  final int n;
  final double s;
  late final int all = n * n;
  double unit(int x) => _c + (x - (n - 1) / 2) / s;
  double pixel(double u) => (u - _c) * s + (n - 1) / 2;

  late final Float32List high, nx, ny, nz, red, green, blue, shine, runeW, runeHalo, ringW, starW, turn, crackW, crackHalo, far;
  late final inside = Uint8List(all);
  late final rune = Int8List(all)..fillRange(0, all, -1), near = Int8List(all)..fillRange(0, all, -1), star = Int8List(all)..fillRange(0, all, -1);

  /// How much of each pixel a line covers that is [w] units wide, but never thinner than most of a pixel.
  void _line(Float32List m, (double, double) a, (double, double) b, double w) {
    final half = max(w * s, .85) / 2, ax = pixel(a.$1), ay = pixel(a.$2), bx = pixel(b.$1), by = pixel(b.$2), dx = bx - ax, dy = by - ay, l2 = max(1e-6, dx * dx + dy * dy), edge = half + 1;
    for (var y = max(0, (min(ay, by) - edge).floor()); y <= min(n - 1, (max(ay, by) + edge).ceil()); y++) {
      for (var x = max(0, (min(ax, bx) - edge).floor()); x <= min(n - 1, (max(ax, bx) + edge).ceil()); x++) {
        final t = clamp01(((x - ax) * dx + (y - ay) * dy) / l2), ex = x - ax - dx * t, ey = y - ay - dy * t, v = clamp01(half + .5 - sqrt(ex * ex + ey * ey));
        final p = y * n + x;
        if (v > m[p]) m[p] = v;
      }
    }
  }

  void _path(Float32List m, List<(double, double)> points, double w) {
    for (var i = 1; i < points.length; i++) {
      _line(m, points[i - 1], points[i], w);
    }
  }

  void _ring(Float32List m, double r, double w, [double cx = _c, double cy = _c]) {
    final half = max(w * s, .85) / 2;
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        final dx = unit(x) - cx, dy = unit(y) - cy, v = clamp01(half + .5 - (sqrt(dx * dx + dy * dy) - r).abs() * s), p = y * n + x;
        if (v > m[p]) m[p] = v;
      }
    }
  }

  static (double, double) _at(double a, double r) => (_c + r * sin(a), _c - r * cos(a));

  void _bake() {
    Float32List map() => Float32List(all);
    // The circle: rings with a dial of ticks between them, the signs, an inner ring, a star with five points, and a well.
    final cut = map(), fine = s > .66;
    _ring(cut, 42.6, 1.7);
    if (fine) {
      _ring(cut, 40, 1);
      for (var k = 0; k < 48; k++) {
        final a = k * tau / 48;
        _line(cut, _at(a, 40.5), _at(a, k % 4 == 0 ? 42.2 : 41.4), .9);
      }
      _ring(cut, 25.2, 1);
      _ring(cut, 6.4, .8);
    }
    _ring(cut, 27, 1.7);
    _ring(cut, 9, 1.4);
    ringW = map();
    _ring(ringW, 42.6, 1.7);
    starW = map();
    final tips = [for (var k = 0; k < 5; k++) _at(k * tau / 5, 24.2)];
    for (var k = 0; k < 5; k++) {
      final one = map();
      _line(one, tips[k], tips[(k + 2) % 5], 1.15);
      if (fine) _ring(one, 2.4, .9, tips[k].$1, tips[k].$2);
      for (var i = 0; i < all; i++) {
        if (one[i] > cut[i]) cut[i] = one[i];
        if (one[i] <= starW[i]) continue;
        starW[i] = one[i];
        star[i] = k;
      }
    }
    runeW = map();
    for (var i = 0; i < sigilRunes; i++) {
      final one = map(), a = i * tau / sigilRunes;
      // Where a sign has no room for its strokes it becomes a notch.
      if (s < .5) {
        _line(one, _at(a, 30.4), _at(a, 36.6), 2.2);
      } else {
        for (final stroke in _signs[i]) {
          _path(one, [
            for (final (x, y) in stroke) (_c + (x - 2) * 1.25 * cos(a) - ((y - 3.5) * 1.25 - _runeR) * sin(a), _c + (x - 2) * 1.25 * sin(a) + ((y - 3.5) * 1.25 - _runeR) * cos(a)),
          ], 1.45);
        }
      }
      for (var p = 0; p < all; p++) {
        if (one[p] > cut[p]) cut[p] = one[p];
        if (one[p] <= runeW[p]) continue;
        runeW[p] = one[p];
        rune[p] = i;
      }
    }
    runeHalo = _soft(runeW, n, n, max(1, (2 * s).round()));
    final reach = max(1, (3 * s).round());
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        var best = 0.0;
        for (var dy = -reach; dy <= reach; dy++) {
          for (var dx = -reach; dx <= reach; dx++) {
            final j = (y + dy).clamp(0, n - 1) * n + (x + dx).clamp(0, n - 1);
            if (runeW[j] <= best) continue;
            best = runeW[j];
            near[y * n + x] = rune[j];
          }
        }
      }
    }
    crackW = map();
    for (final (i, c) in _crack.indexed) {
      _path(crackW, c, i > 0 ? .9 : 1.3);
    }
    crackHalo = _soft(crackW, n, n, max(1, (2 * s).round()));

    // Old cracks and pits.
    final worn = map(), pits = map();
    for (final c in _old) {
      _path(worn, c, .8);
    }
    for (var k = 0; k < 16; k++) {
      final (x, y) = _at(hash(k, 5) * tau, 13 + hash(k, 6) * 29);
      _line(pits, (x, y), (x + hash(k, 9), y), 1.2 + hash(k, 7) * 2);
    }
    final cutS = _soft(cut, n, n, 1), wornS = _soft(worn, n, n, 1), pitS = _soft(pits, n, n, 1);
    final h = map();
    red = map();
    green = map();
    blue = map();
    shine = map();
    turn = map();
    far = map();
    // Slabs in a bond that wanders, each a little domed, with a joint round it, and a raised lip round the edge.
    for (var j = 0; j < n; j++) {
      for (var i = 0; i < n; i++) {
        final p = j * n + i, x = unit(i), y = unit(j), d = sqrt((x - _c) * (x - _c) + (y - _c) * (y - _c));
        far[p] = d;
        inside[p] = d <= _disc ? 1 : 0;
        final a = atan2(x - _c, _c - y);
        turn[p] = a < 0 ? a + tau : a;
        final wx = x + 1.6 * sin(y * .09 + 1), wy = y + 1.4 * sin(x * .075), gx = (wx / 34).floor(), gyf = wy / 26 + (gx.isOdd ? .5 : 0), gy = gyf.floor();
        final fx = wx / 34 - gx, fy = gyf - gy, dj = min(min(fx, 1 - fx) * 34, min(fy, 1 - fy) * 26), joint = 1 - smooth(.2, 1.2, dj), tint = hash(gx, gy) - .5;
        h[p] = .45 * smooth(0, 7, dj) + .22 * (vnoise(x * .07, y * .07) - .5) - .8 * joint - 2.5 * cutS[p] - 1.5 * wornS[p] - 1.2 * pitS[p] + 1.5 * smooth(43.4, 45.4, d) - 4.5 * smooth(46, 47.6, d);
        final dark = (.82 + .3 * vnoise(x * .05 + 9, y * .05)) * (1 - .4 * joint) * (1 - .8 * cut[p]) * (1 - .7 * wornS[p]) * (1 - .5 * pitS[p]) * (1 + .5 * smooth(43.2, 44.6, d) * (1 - smooth(45.6, 46.4, d))) * (1 - .7 * smooth(46.3, 47.5, d));
        red[p] = (108 + tint * 22) * dark;
        green[p] = (118 + tint * 14) * dark;
        blue[p] = (146 - tint * 10) * dark;
        shine[p] = .22 + .5 * vnoise(x * .06 + 3, y * .06 + 11);
      }
    }
    high = _soft(h, n, n, 1);
    final normals = _normals(high, n, n, min(1, s));
    nx = normals.$1;
    ny = normals.$2;
    nz = normals.$3;
  }

  static (Float32List, Float32List, Float32List) _normals(Float32List h, int w, int t, double steep) {
    final x = Float32List(h.length), y = Float32List(h.length), z = Float32List(h.length);
    for (var j = 0; j < t; j++) {
      for (var i = 0; i < w; i++) {
        final p = j * w + i, dx = (h[j * w + max(0, i - 1)] - h[j * w + min(w - 1, i + 1)]) * steep, dy = (h[max(0, j - 1) * w + i] - h[min(t - 1, j + 1) * w + i]) * steep, l = 1 / sqrt(dx * dx + dy * dy + 1);
        x[p] = dx * l;
        y[p] = dy * l;
        z[p] = l;
      }
    }
    return (x, y, z);
  }

  late final guest = _Guest(s);
}

/// The hooded one with horns who answers, painted once with a height, so that light can find its edges.
class _Guest {
  _Guest(double s) : w = (36 * s).ceil(), h = (40 * s).ceil() {
    final folds = Float32List(w * h), arms = Float32List(w * h), hollow = Float32List(w * h);
    void ink(Float32List? into, List<(double, double)> shape, int Function(double y) color) => _fill(shape, w, h, s, (p, y, v) {
          if (into != null) into[p] = max(into[p], v);
          final c = color(y);
          if (c == 0) return;
          red[p] = _mix(red[p], (c >> 16 & 255) * 1.0, v);
          green[p] = _mix(green[p], (c >> 8 & 255) * 1.0, v);
          blue[p] = _mix(blue[p], (c & 255) * 1.0, v);
          solid[p] = max(solid[p], v);
        });
    int Function(double) flat(int c) => (_) => c;
    int Function(double) run(int a, int b, double from, double to) => (y) => _blend(a, b, clamp01((y - from) / (to - from)));
    for (final d in const [-1.0, 1.0]) {
      ink(null, _curve((18 + d * 6, 11), [((18 + d * 13, 11), (18 + d * 17, 7), (18 + d * 16.5, .3)), ((18 + d * 14, 5), (18 + d * 9, 7), (18 + d * 4.5, 7))]), flat(0xFFD8C8A4));
    }
    ink(null, const [(11.5, 14.5), (24.5, 14.5), (29, 17), (30, 24), (31, 32), (34, 39.5), (31, 38), (28, 40), (25, 38.5), (22, 40), (18.5, 38.5), (15, 40), (11.5, 38.5), (8, 40), (6, 38), (4.5, 39.5), (5, 32), (6, 24), (8, 17)], run(0xFF2A2240, 0xFF120E1C, 14, 40));
    for (final d in const [-1.0, 1.0]) {
      ink(arms, _limb((18 + d * 9.5, 18), (18 + d * 10, 25), 1.7), flat(0xFF3A2F52));
      ink(arms, _limb((18 + d * 10, 25), (18 + d * 5.5, 29.5), 1.7), flat(0xFF3A2F52));
      ink(arms, _oval(18 + d * 4, 30.6, 3.2, 1.7), flat(0xFF4A3E66));
      for (final (x, y) in const [(1.5, -1.6), (3.0, -1.2), (4.5, .2)]) {
        ink(null, _limb((18 + d * x, 30), (18 + d * (x - .8), 28.1 + y * .3), .5), flat(0xFF4A3E66));
      }
    }
    ink(null, _curve((18, 3), [((23.7, 6.3), (26.2, 10.7), (25.5, 16)), ((20, 16), (15, 16), (10.5, 16)), ((9.8, 10.7), (12.3, 6.3), (18, 3))]), run(0xFF32284A, 0xFF1C1630, 4, 15));
    ink(hollow, _oval(18, 11.4, 4.8, 5.4), flat(0xFF030206));
    for (final (a, b) in const [((14.0, 18.0), (12.0, 38.0)), ((18.0, 17.0), (18.0, 39.0)), ((22.0, 18.0), (25.0, 38.0)), ((10.0, 22.0), (8.0, 36.0)), ((27.0, 24.0), (30.0, 37.0))]) {
      ink(folds, _limb(a, b, .45), flat(0));
    }
    final r = max(1, (2 * s).round()), body = _soft(_soft(solid, w, h, r), w, h, r);
    for (var i = 0; i < high.length; i++) {
      high[i] = body[i] * 7 + .8 * folds[i] - 1.6 * hollow[i] + 2.2 * arms[i];
    }
    final normals = _Slab._normals(high, w, h, .8 * min(1, s));
    nx = normals.$1;
    ny = normals.$2;
    nz = normals.$3;
  }
  final int w, h;
  late final red = Float32List(w * h), green = Float32List(w * h), blue = Float32List(w * h), solid = Float32List(w * h), high = Float32List(w * h);
  late final Float32List nx, ny, nz;
}

int _blend(int a, int b, double t) => 0xFF000000 | _mix((a >> 16 & 255) * 1.0, (b >> 16 & 255) * 1.0, t).round() << 16 | _mix((a >> 8 & 255) * 1.0, (b >> 8 & 255) * 1.0, t).round() << 8 | _mix((a & 255) * 1.0, (b & 255) * 1.0, t).round();

typedef _Dot = (double, double);
List<_Dot> _oval(double x, double y, double rx, double ry) => [for (var i = 0; i < 20; i++) (x + rx * cos(i * tau / 20), y + ry * sin(i * tau / 20))];
List<_Dot> _limb(_Dot a, _Dot b, double r) {
  final t = atan2(b.$2 - a.$2, b.$1 - a.$1);
  return [for (var i = 0; i <= 6; i++) (b.$1 + r * cos(t - pi / 2 + i * pi / 6), b.$2 + r * sin(t - pi / 2 + i * pi / 6)), for (var i = 0; i <= 6; i++) (a.$1 + r * cos(t + pi / 2 + i * pi / 6), a.$2 + r * sin(t + pi / 2 + i * pi / 6))];
}

List<_Dot> _curve(_Dot from, List<(_Dot, _Dot, _Dot)> parts) {
  final out = [from];
  for (final (b, c, d) in parts) {
    final a = out.last;
    for (var i = 1; i <= 8; i++) {
      final t = i / 8, u = 1 - t, k0 = u * u * u, k1 = 3 * u * u * t, k2 = 3 * u * t * t, k3 = t * t * t;
      out.add((a.$1 * k0 + b.$1 * k1 + c.$1 * k2 + d.$1 * k3, a.$2 * k0 + b.$2 * k1 + c.$2 * k2 + d.$2 * k3));
    }
  }
  return out;
}

/// Tells [put] how much of each pixel a shape covers. The shape is in units, [s] pixels each, pixel 0 from 0 to 1.
void _fill(List<_Dot> shape, int w, int h, double s, void Function(int p, double y, double v) put) {
  final xs = [for (final d in shape) d.$1 * s], ys = [for (final d in shape) d.$2 * s];
  final x0 = max(0, xs.reduce(min).floor()), x1 = min(w - 1, xs.reduce(max).ceil()), y0 = max(0, ys.reduce(min).floor()), y1 = min(h - 1, ys.reduce(max).ceil());
  for (var y = y0; y <= y1; y++) {
    for (var x = x0; x <= x1; x++) {
      var hits = 0;
      for (var q = 0; q < 9; q++) {
        final px = x + (q % 3 + .5) / 3, py = y + (q ~/ 3 + .5) / 3;
        var odd = false;
        for (var i = 0, j = xs.length - 1; i < xs.length; j = i++) {
          if (ys[i] > py != ys[j] > py && px < (xs[j] - xs[i]) * (py - ys[i]) / (ys[j] - ys[i]) + xs[i]) odd = !odd;
        }
        if (odd) hits++;
      }
      if (hits > 0) put(y * w + x, (y + .5) / s, hits / 9);
    }
  }
}

// ---------------------------------------------------------------- what the circle does

/// The state of a circle and its clock. Without a [want] the wisp goes round by itself. With one it is the head of an arc
/// that fills from the top. At 1 the circle is answered, and [fail] cracks it.
class SigilState {
  double time = rnd(9), p = 0, vel = 0, idle = 0, stall = 0, _dm = 0, _mark = 0, ta = 0, tf = 0, _fx = _c, _fy = _c;
  double? want;
  bool done = false, failed = false;
  final heat = Float64List(sigilRunes);

  static const turnTime = 1.6, ring = .5, dive = 1.2, blast = 1.4, up0 = 1.55, up1 = 3.0, hand1 = 3.9, settled = 4.5;

  /// The answer runs faster than in the original, which had nobody waiting for it.
  static const hurry = 1.55;
  bool get led => want != null;

  void reset() {
    p = vel = idle = stall = _dm = _mark = ta = tf = 0;
    done = failed = false;
    heat.fillRange(0, sigilRunes, 0);
  }

  void fail() {
    if (failed) return;
    final w = _where();
    _fx = w.x;
    _fy = w.y;
    failed = true;
    done = false;
    tf = 0;
  }

  /// Where it ends, for a circle that may not move.
  void settle({required bool broken}) {
    time = 1.05;
    if (broken) {
      reset();
      p = want ?? 0;
      final (x, y) = _Slab._at(p * tau, _runeR);
      _fx = x;
      _fy = y;
      failed = true;
      tf = 4;
      heat.fillRange(0, sigilRunes, .45);
      return;
    }
    failed = false;
    done = (want ?? 0) >= 1;
    ta = done ? settled + 1 : 0;
    p = want ?? 0;
    _dm = led ? 1 : 0;
    stall = vel = 0;
    final a = _where().a;
    for (var i = 0; i < sigilRunes; i++) {
      heat[i] = _warm(i, a);
    }
  }

  double _warm(int i, double a) {
    if (done) return 1;
    if (led) return clamp01(p * sigilRunes - i);
    final behind = (a - i * tau / sigilRunes) % tau;
    return behind < 4.4 ? pow(1 - behind / 4.4, 1.3).toDouble() : 0;
  }

  void step(double dt) {
    time += dt;
    if (failed) {
      tf += dt;
      for (var i = 0; i < sigilRunes; i++) {
        heat[i] += (.45 - heat[i]).clamp(-dt * 1.1, dt * .6);
      }
      return;
    }
    if (done) {
      ta += dt * hurry;
    } else {
      final was = p, to = want ?? 0;
      p += (to - p).clamp(-dt * 3, dt * (to >= 1 ? 3 : 1.6));
      vel += ((dt > 0 ? (p - was).abs() / dt : 0) - vel) * min(1, dt * 8);
      if (!led || to >= 1 || (p - _mark).abs() > .004) {
        _mark = p;
        idle = 0;
      } else {
        idle += dt;
      }
      stall += (smooth(.5, 1.2, idle) - stall) * min(1, dt * 4);
      _dm += ((led ? 1 : 0) - _dm) * min(1, dt * 7);
      if (led && to >= 1 && p >= .999) {
        done = true;
        p = 1;
        ta = 0;
      }
    }
    final a = _where().a;
    for (var i = 0; i < sigilRunes; i++) {
      heat[i] += (_warm(i, a) - heat[i]).clamp(-dt * 7, dt * 14);
    }
  }

  double get flash => done ? smooth(blast - .02, blast + .05, ta) * (1 - smooth(blast + .04, blast + .5, ta)) : 0;
  double get dim => done ? smooth(dive, dive + .1, ta) * (1 - smooth(blast - .03, blast, ta)) : 0;

  static (double, double, double) _dive(double ta) {
    final u = clamp01((ta - ring) / (dive - ring)), at = _Slab._at(4.6 * u * u, _runeR * pow(1 - u, 1.6));
    return (at.$1, at.$2, u);
  }

  /// Where the light is, how high over the floor, how bright, and how far round the ring.
  ({double x, double y, double z, double i, double a}) _where() {
    final t = time, fl = .9 + .1 * vnoise(t * 9, 4), bob = sin(t * 5.3);
    var z = 11 + sin(t * 4.1) * 1.1, i = fl, x = _c, y = _c, a = t / turnTime * tau;
    if (failed) {
      // It falls, stutters and goes out, and what is left is a coal.
      final g = smooth(.1, 1.3, tf);
      return (x: _fx, y: _fy + 2.5 * g, z: _mix(z, 2.5, g), i: fl * (tf < .3 ? 1.5 : _mix(1.2, .26, smooth(.3, 1.7, tf)) * (.6 + .4 * vnoise(t * 22, 5))) + (tf > 1.7 ? .05 * sin(t * 1.3) : 0), a: a);
    }
    if (!done) {
      (x, y) = _Slab._at(a, _runeR + bob * 1.2);
      if (led || _dm > .01) {
        // At the front of the arc, and restless in its place while it waits. It crosses the floor instead of jumping.
        final w = stall, m = _dm * _dm * (3 - 2 * _dm);
        final (xd, yd) = _Slab._at(p * tau, _runeR + bob * 1.2 * (1 - .6 * w));
        x = _mix(x, xd + w * 1.8 * sin(t * 2.3), m);
        y = _mix(y, yd + w * 1.4 * cos(t * 1.9), m);
        i = fl * _mix(1, _mix(1, .74 + .26 * sin(t * 2.8), w), m);
        z += w * 1.5 * sin(t * 2.8) * m;
        if (led) a = p * tau;
      }
      return (x: x, y: y, z: z, i: i, a: a);
    }
    final settle = smooth(up1, settled, ta);
    if (ta < dive) {
      double u;
      (x, y, u) = _dive(ta);
      z += 3 * u;
      i = fl * (1.2 + 1.5 * u) * (ta < ring ? .9 + .5 * smooth(0, ring, ta) : 1);
    } else {
      final v = smooth(up1, hand1, ta);
      y = _mix(_c + 3, 43, v) + (ta > hand1 ? bob * .6 : 0);
      z = _mix(14, 9, v) + sin(t * 3) * .5;
      i = fl * _mix(1.7, 1.2, settle) * (1 + .1 * settle * sin(t * 1.7));
    }
    return (x: x, y: y, z: z, i: i * (1 - .9 * dim) + 1.6 * flash * fl, a: a);
  }
}

// ---------------------------------------------------------------- the picture

/// Paints a circle of [n] art pixels. It is all counted here and handed over as coloured runs, so it needs no picture.
class SigilPainter {
  SigilPainter(this.n) : _slab = _Slab.of(n);
  final int n;
  final _Slab _slab;
  late final Float32List _r = Float32List(n * n), _g = Float32List(n * n), _b = Float32List(n * n);
  double _s = 1;

  static const _ambient = (.36, .40, .54), _onGuest = (.054, .0675, .117), _shadow = [.07, .15, .27, .42, .6];
  static final _motes = [for (var k = 0; k < 26; k++) (hash(k, 1) * 70 + 13, hash(k, 2) * 60 + 18, .6 + hash(k, 3) * 1.1, hash(k, 4) * tau)];
  static const _feet = 60.0, _guestX = _c - 18, _guestY = _feet - 40;

  /// The runs of colour, in art pixels.
  ui.Vertices? paint(SigilState st, FxRole role, A4Colors look) {
    _scene(st);
    _air(st);
    return _runs(role, look);
  }

  void _scene(SigilState st) {
    final m = _slab, t = st.time, ta = st.ta, done = st.done, failed = st.failed, tf = st.tf, w = st._where(), wx = w.x, wy = w.y, wz = w.z, light = w.i, flash = st.flash, dim = st.dim, stall = done || failed ? 0.0 : st.stall;
    _s = m.s;
    final fm = failed ? smooth(0, .4, tf) : 0.0, crack = failed ? smooth(.15, .6, tf) : 0.0, crackFlash = failed ? exp(-pow((tf - .35) / .12, 2)) : 0.0;
    final settle = done ? smooth(SigilState.up1, SigilState.settled, ta) : 0.0, charge = done ? _mix(1 + .9 * flash, .55, settle) * (1 - .7 * dim) : 1.0;
    final arc = st.p * tau, tb = ta - SigilState.blast;
    final ring1 = done && tb > 0 ? tb * 78 : -50.0, ring1a = done ? clamp01(1 - tb / .85) : 0.0, ring2 = done && tb > .2 ? (tb - .2) * 78 : -50.0, ring2a = done ? clamp01(1 - (tb - .2) / .85) * .6 : 0.0;
    final beam = done ? smooth(SigilState.blast, SigilState.blast + .12, ta) * (1 - smooth(SigilState.up1 - .5, SigilState.up1 + .5, ta)) * (.85 + .15 * sin(t * 20)) : 0.0;
    final ringLv = done ? (max(.34 * (1 + .22 * settle * sin(t * .9)), 1.3 * (1 - smooth(.3, SigilState.ring + .2, ta))) * (.7 + .3 * smooth(0, .15, ta)) + .8 * flash) * (1 - .85 * dim) : 0.0;
    // A flash runs round the runes, and the star is drawn a stroke at a time.
    final flare = [for (var i = 0; i < sigilRunes; i++) done && ta < .8 ? 1.1 * exp(-pow((ta - .04 - i * .027) / .07, 2)) : 0.0];
    final star = [
      for (var k = 0; k < 5; k++)
        failed
            ? .2 * smooth(.2, 1, tf) * (.8 + .2 * sin(t * 1.1 + k))
            : done
                ? smooth(SigilState.ring + .1 + k * .12, SigilState.ring + .3 + k * .12, ta) * (_mix(1, .3 + .1 * sin(t * 1.5 + k * 1.3), settle) + .9 * flash) * (1 - .85 * dim)
                : 0.0,
    ];
    final hue = clamp01(flash * 1.6), af = 1 - .6 * dim - .3 * flash - .3 * fm, a0 = _ambient.$1 * af, a1 = _ambient.$2 * af, a2 = _ambient.$3 * af, amp = 2.1 * light, ping = t % 2.1 / 2.1, pingA = stall * (1 - ping) * (1 - ping);
    final heat = st.heat, led = st.led || st.p > 0;
    var er = 0.0, eg = 0.0, eb = 0.0;
    void emit(double gl, double by) {
      final hot = max(0.0, gl - .62) * 2.6, tw = min(1.0, gl * 1.5);
      er += by * (.08 * tw + .5 * hot) * 1.35;
      eg += by * (.85 * tw + .5 * hot) * 1.35;
      eb += by * (.7 * tw + .5 * hot) * 1.35;
    }

    for (var j = 0; j < n; j++) {
      final y = m.unit(j);
      for (var i = 0; i < n; i++) {
        final p = j * n + i;
        if (m.inside[p] == 0) continue;
        final x = m.unit(i), hh = m.high[p], dx = wx - x, dy = wy - y, dz = wz - hh, flat = dx * dx + dy * dy, d2 = flat + dz * dz, inv = 1 / sqrt(d2), lx = dx * inv, ly = dy * inv, lz = dz * inv;
        final nl = m.nx[p] * lx + m.ny[p] * ly + m.nz[p] * lz, win = 1 - min(1.0, d2 / 3844), att = win * win / (1 + d2 / 441);
        var diff = 0.0, spec = 0.0;
        if (nl > 0 && att > .002) {
          // A groove or a lip in the way throws a shadow.
          var occ = 0.0;
          for (final f in _shadow) {
            final sx = (i + dx * f * _s + .5).floor().clamp(0, n - 1), sy = (j + dy * f * _s + .5).floor().clamp(0, n - 1);
            if (m.high[sy * n + sx] > hh + dz * f - .1) occ += .1;
          }
          final sh = 1 - min(.4, occ);
          diff = nl * att * amp * sh;
          final hz = lz + 1, hl = 1 / sqrt(lx * lx + ly * ly + hz * hz), nh = max(0.0, (m.nx[p] * lx + m.ny[p] * ly + m.nz[p] * hz) * hl), n2 = nh * nh, n4 = n2 * n2, n8 = n4 * n4, n16 = n8 * n8;
          spec = n16 * n16 * m.shine[p] * att * amp * sh * .55;
        }
        final hot = min(1.0, att * light * .9), lr = _mix(_mix(.32, .72, hot), 1, fm), lg = _mix(1, .42, fm), lb = _mix(_mix(.82, .95, hot), .16, fm), haze = .09 * light / (1 + flat / 60);
        final char = crack > 0 ? 1 - .55 * crack * m.crackHalo[p] : 1.0;
        var r = char * m.red[p] * (a0 + lr * diff) / 255 + lr * (spec + haze * .4), g = char * m.green[p] * (a1 + lg * diff) / 255 + lg * (spec + haze), b = char * m.blue[p] * (a2 + lb * diff) / 255 + lb * (spec + haze * .85);
        er = eg = eb = 0;
        final id = m.rune[p], near = m.near[p];
        if (id >= 0 || near >= 0 && m.runeHalo[p] > .02) {
          final k = id >= 0 ? id : near;
          var e = heat[k] * charge * (1 + .2 * settle * sin(t * 1.1 - k * .5) + (failed ? .25 * sin(t * 1.3 + k * .6) : 0)) + flare[k];
          if (st.led && !done && heat[k] > .02 && heat[k] < .98) e *= 1 - .3 * stall * (.5 + .5 * sin(t * 4.2));
          if (e > .01) emit(e * (failed ? 1 : .34 + .66 / (1 + flat / 150)), id >= 0 ? m.runeW[p] : m.runeHalo[p] * .16);
        }
        final rg = m.ringW[p];
        if (rg > .02) {
          final at = m.turn[p];
          var e = 0.0;
          if (done) {
            e = ringLv;
          } else if (failed) {
            e = (.3 + .07 * sin(t * 1.2 + at * 2)) * smooth(.1, .7, tf);
            if (led && at <= arc) e += .26 * smooth(.1, .7, tf);
          } else if (st.led) {
            if (at <= arc) {
              final q = arc - at;
              e = (.42 + .55 * exp(-q * q / .03)) * (1 + .5 * stall * sin(t * 2.8));
            }
          } else {
            final behind = (w.a - at) % tau;
            if (behind < 2.1) e = pow(1 - behind / 2.1, 1.5) * .9;
          }
          if (e > .01) emit(e, rg);
        }
        final sid = m.star[p];
        if (sid >= 0 && star[sid] > .01) emit(star[sid] * (.5 + .5 / (1 + flat / 400)), m.starW[p]);
        if (crack > .01 && m.crackHalo[p] > .01) {
          final ce = (m.crackW[p] * (.75 + .25 * sin(t * 1.6 - x * .12)) * crack + m.crackW[p] * crackFlash * .9) * 1.15;
          if (ce > .01) emit(ce, 1);
        }
        if (eg > 0) {
          if (fm > 0) {
            er = _mix(er, eg * 1.1, fm);
            eb = _mix(eb, eg * .1, fm);
            eg = _mix(eg, eg * .38, fm);
          }
          r += er;
          g += eg;
          b += eb;
        }
        if (failed && tf < .9) {
          final q = (m.far[p] - tf * 60) / 2.4, v = exp(-q * q) * (1 - tf / .9) * .55;
          r += v;
          g += v * .38;
          b += v * .1;
        }
        if (ring1a > 0 || ring2a > 0) {
          final q1 = (m.far[p] - ring1) / 2.2, q2 = (m.far[p] - ring2) / 2.2, v = (exp(-q1 * q1) * ring1a + exp(-q2 * q2) * ring2a) * 1.3;
          r += v * .5;
          g += v;
          b += v * .9;
        }
        if (beam > .01) {
          final q = (x - _c) / 5.5, v = exp(-q * q) * smooth(6, 26, y) * (1 - smooth(_c + 6, _c + 14, y)) * beam * .55;
          r += v * .6;
          g += v;
          b += v * .9;
        }
        if (pingA > .01) {
          final q = (sqrt(flat) - ping * 26) / (1.6 + ping * 1.4), v = exp(-q * q) * pingA * .5;
          r += v * .3;
          g += v;
          b += v * .8;
        }
        _tone(p, r, g, b, hue);
      }
    }
    if (done && ta > SigilState.up0 - .05) _guest(st, w, amp, fm);
  }

  /// Light to colour. In the flare it keeps its hue, so the blast stays in the colour of the wisp.
  void _tone(int p, double r, double g, double b, double hue, [double a = 1]) {
    var pr = 1 - exp(-1.25 * r), pg = 1 - exp(-1.25 * g), pb = 1 - exp(-1.25 * b);
    if (hue > 0) {
      final m = max(r, max(g, b));
      if (m > 1e-4) {
        final k = (1 - exp(-1.25 * m)) / m * .9;
        pr = _mix(pr, r * k, hue);
        pg = _mix(pg, g * k, hue);
        pb = _mix(pb, b * k, hue);
      }
    }
    _r[p] = _mix(_r[p], 255 * pr, a);
    _g[p] = _mix(_g[p], 255 * pg, a);
    _b[p] = _mix(_b[p], 255 * pb, a);
  }

  double _rise(double ta) => _guestY + 40 * pow(1 - clamp01((ta - SigilState.up0) / (SigilState.up1 - SigilState.up0)), 3);

  void _guest(SigilState st, ({double x, double y, double z, double i, double a}) w, double amp, double fm) {
    final f = _slab.guest, t = st.time, sway = smooth(SigilState.up1, SigilState.settled, st.ta), left = (_slab.pixel(_guestX) + .5).round(), top = (_slab.pixel(_rise(st.ta)) + .5).round(), floor = _slab.pixel(_feet).round();
    for (var sy = 0; sy < f.h; sy++) {
      final j = top + sy;
      if (j > floor || j < 0 || j >= n) continue;
      final y = _slab.unit(j), u = sy / _s, shift = (sin(t * 1.3 + u * .35) * max(0, u - 24) / 16 * 1.1 * sway * _s).round();
      for (var sx = 0; sx < f.w; sx++) {
        final q = sy * f.w + (sx - shift).clamp(0, f.w - 1), a = f.solid[q], i = left + sx;
        if (a < .05 || i < 0 || i >= n) continue;
        final dx = w.x - _slab.unit(i), dy = w.y - y, dz = w.z - 2 - f.high[q], d2 = dx * dx + dy * dy + dz * dz, inv = 1 / sqrt(d2), nl = max(0.0, (f.nx[q] * dx + f.ny[q] * dy + f.nz[q] * dz) * inv), win = 1 - min(1.0, d2 / 3844), att = win * win / (1 + d2 / 441);
        final df = nl * att * amp * 2.4, hot = min(1.0, att * w.i * .9), lr = _mix(.32, .72, hot), lb = _mix(.82, .95, hot), e = 1 - f.nz[q], rim = e * e * att * amp * 2.2;
        _tone(j * n + i, f.red[q] * (_onGuest.$1 + lr * (df + rim * .5)) / 255, f.green[q] * (_onGuest.$2 + df + rim) / 255, f.blue[q] * (_onGuest.$3 + lb * (df + rim * .9)) / 255, 0, a);
      }
    }
  }

  // ---------------------------------------------------------------- what hangs in the air

  void _dot(double x, double y, int color, {double wide = 1, bool add = false}) {
    final i = _slab.pixel(x).round(), j = _slab.pixel(y).round(), more = max(1, (wide * _s).round());
    for (var k = 0; k < more; k++) {
      final p = j * n + i + k;
      if (i + k < 0 || i + k >= n || j < 0 || j >= n || _slab.inside[p] == 0) continue;
      final r = (color >> 16 & 255) * 1.0, g = (color >> 8 & 255) * 1.0, b = (color & 255) * 1.0;
      _r[p] = add ? _r[p] + r : r;
      _g[p] = add ? _g[p] + g : g;
      _b[p] = add ? _b[p] + b : b;
    }
  }

  void _glow(double x, double y, double r, int color, double a) => _around(x, y, r, (p, d) {
        final v = a * (1 - d / r);
        _r[p] += (color >> 16 & 255) * v;
        _g[p] += (color >> 8 & 255) * v;
        _b[p] += (color & 255) * v;
      });

  void _around(double x, double y, double r, void Function(int p, double d) f) {
    final cx = _slab.pixel(x), cy = _slab.pixel(y), rr = r * _s;
    for (var j = max(0, (cy - rr).floor()); j <= min(n - 1, (cy + rr).ceil()); j++) {
      for (var i = max(0, (cx - rr).floor()); i <= min(n - 1, (cx + rr).ceil()); i++) {
        final d = sqrt((i - cx) * (i - cx) + (j - cy) * (j - cy)) / _s, p = j * n + i;
        if (d < r && _slab.inside[p] == 1) f(p, d);
      }
    }
  }

  void _shape(List<_Dot> units, int color) => _fill([for (final (x, y) in units) (_slab.pixel(x) + .5, _slab.pixel(y) + .5)], n, n, 1, (p, _, v) {
        if (_slab.inside[p] == 0) return;
        _r[p] = _mix(_r[p], (color >> 16 & 255) * 1.0, v);
        _g[p] = _mix(_g[p], (color >> 8 & 255) * 1.0, v);
        _b[p] = _mix(_b[p], (color & 255) * 1.0, v);
      });

  static bool _on(double x, double y, double r) => (x - _c) * (x - _c) + (y - _c) * (y - _c) < r * r;

  void _air(SigilState st) {
    final t = st.time, ta = st.ta, done = st.done, failed = st.failed, tf = st.tf, w = st._where(), wx = w.x, wy = w.y, light = w.i, stall = done || failed ? 0.0 : st.stall, tb = ta - SigilState.blast, settle = done ? smooth(SigilState.up1, SigilState.settled, ta) : 0.0;
    const mist = 0xFF50C8AA;
    if (done && ta > SigilState.up0 - .2 && ta < SigilState.hand1 + .6) {
      final m = smooth(SigilState.up0 - .2, SigilState.up0 + .4, ta) * (1 - smooth(SigilState.up1, SigilState.hand1 + .6, ta));
      for (final (dy, r) in const [(0.0, 15.0), (-9.0, 12.0), (-18.0, 9.0)]) {
        _glow(_c, _feet + dy, r, mist, .2 * m);
      }
    }
    if (settle > 0) {
      for (var k = 0; k < 3; k++) {
        final x = _c + 15 * sin(t * .21 + k * 2.1), y = _feet - 2 + 3 * sin(t * .3 + k), near = 1 / (1 + ((x - wx) * (x - wx) + (y - wy) * (y - wy)) / 500);
        _glow(x, y, 15, mist, .05 * settle * (.3 + .7 * near));
      }
    }
    for (final (k, (mx, my, speed, ph)) in _motes.indexed) {
      if (_s < .5 && k.isOdd) continue;
      final x = mx + 5 * sin(t * .33 + ph) + 3 * sin(t * .9 + k), y = (my - t * speed * 1.4) % 64 + 16;
      if (!_on(x, y, 42)) continue;
      final br = light * exp(-((x - wx) * (x - wx) + (y - wy) * (y - wy)) / 700) * (.6 + .4 * sin(t * 3 + k * 2));
      if (br > .14) _dot(x, y, failed ? (br > .5 ? _ember[2] : _ember[1]) : (br > .8 ? _wisp[4] : (br > .4 ? _wisp[3] : _wisp[1])), add: true);
    }
    // The blast throws sparks up and out, and they fall.
    if (done && tb > 0) {
      for (var k = 0; k < 30; k++) {
        final way = hash(k, 11) * tau, speed = 20 + hash(k, 12) * 52, life = .8 + hash(k, 13) * 1.3;
        if (tb > life) continue;
        final x = _c + cos(way) * speed * tb * .9, y = _c + 4 - sin(way).abs() * speed * tb * 1.15 + 58 * tb * tb, f = 1 - tb / life;
        if (_on(x, y, 44)) _dot(x, y, f > .7 ? _wisp[6] : (f > .45 ? _wisp[4] : (f > .2 ? _wisp[2] : _wisp[0])), wide: k % 4 == 0 ? 2 : 1);
      }
    }
    if (failed && tf > 1) {
      for (var k = 0; k < 6; k++) {
        final ph = (t * .28 + k / 6) % 1;
        final (cx, cy) = _crack[0][(k * 3 + 1) % _crack[0].length];
        final x = cx + 2 * sin(t * .7 + k), y = cy - ph * 13;
        if (ph < .85 && _on(x, y, 44)) _dot(x, y, ph < .3 ? _ember[4] : (ph < .6 ? _ember[2] : _ember[1]));
      }
    }
    if (settle > .3) {
      for (var k = 0; k < 6; k++) {
        final ph = (t * .3 + k / 6) % 1, x = _guestX + 8 + k * 4 + 2 * sin(t * .8 + k * 2), y = _feet - 4 - ph * 32;
        if (ph < .85 && _on(x, y, 40)) _dot(x, y, ph < .3 ? _ember[4] : (ph < .6 ? _ember[2] : _ember[1]));
      }
    }
    _tail(st, w.a);
    // While it waits, thin rings go out from it.
    if (stall > .05) {
      for (final off in const [0.0, .5]) {
        final ph = (t / 2.1 + off) % 1, r = 3 + ph * 25, a = stall * (1 - ph) * (1 - ph) * .95, wide = max(.5, .5 / _s);
        _around(wx, wy, r + 1.5, (p, d) {
          final v = a * clamp01((wide + .5 - (d - r).abs()) * 1);
          if (v <= 0) return;
          _r[p] += 120 * v;
          _g[p] += 240 * v;
          _b[p] += 205 * v;
        });
      }
    }
    if (!done || ta < SigilState.hand1 + 2) _flame(st, wx, wy, light, stall);
    if (done && ta > SigilState.up0) _eyes(st, settle);
  }

  void _tail(SigilState st, double a) {
    final t = st.time, much = st.failed ? 0.0 : (st.done ? (st.ta < SigilState.dive ? 1.0 : 0.0) : (st.led ? smooth(.1, .9, st.vel) : 1.0));
    if (much <= .02) return;
    for (var k = 14; k >= 1; k--) {
      double x, y;
      if (st.done) {
        (x, y, _) = SigilState._dive(max(0, st.ta - k * .035));
      } else {
        (x, y) = _Slab._at(a - k * .075, _runeR + sin((t - k * .012) * 5.3) * 1.2);
      }
      final i = ((5.6 - k * .36) * much).round();
      if (i < 1) continue;
      _dot(x, y, _wisp[(i - 1).clamp(0, 5)]);
      if (k < 5) _dot(x, y - 1, _wisp[(i - 1).clamp(0, 5)]);
    }
  }

  void _flame(SigilState st, double x, double y, double light, double stall) {
    final t = st.time, failed = st.failed, tf = st.tf, small = _s < .6 ? 1.35 : 1.0;
    _glow(x, y, 11, failed ? 0xFFF06E28 : 0xFF78F0CD, .2 * min(1.6, light));
    final f1 = vnoise(t * 13, 7), f2 = vnoise(t * 17, 3), big = small * (1.35 + .45 * max(0, light - 1.6)) * (1 - .25 * stall * (.5 + .5 * sin(t * 2.8))) * (1 - .6 * st.dim) * (failed ? 1 - .6 * smooth(.3, 1.7, tf) : 1), tip = (x + (f1 - .5) * 2.5, y - (8 + 4 * f2) * (1 - .3 * stall));
    final (low, mid, core) = failed ? (_ember[1], _ember[3], _ember[5]) : (_wisp[3], _wisp[4], _wisp[6]);
    _shape(_curve((x - 2.4 * big, y + 1.5), [
      ((x - 2.3 * big, y - 1.2), (tip.$1 - 1.4 * big, tip.$2 + 4), tip),
      ((tip.$1 + 1.4 * big, tip.$2 + 4), (x + 2.3 * big, y - 1.2), (x + 2.4 * big, y + 1.5)),
      ((x + big, y + 2.9), (x - big, y + 2.9), (x - 2.4 * big, y + 1.5)),
    ]), low);
    _shape(_oval(x, y, 1.8 * big, 2.7 * big), mid);
    _shape(_oval(x, y + .3, .9 * big, 1.5 * big), core);
    final n = ((failed ? (tf < 1.2 ? 5 : 0) : (stall > .3 ? 12 : 8)) * (_s < .5 ? .5 : 1)).round();
    for (var k = 0; k < n; k++) {
      final at = t * .9 + k / n, ph = at % 1;
      if (ph >= .9) continue;
      _dot(x + (hash(k, at.floor()) - .5) * 9 * (.4 + ph), y - 3 - ph * 12, failed ? (ph < .4 ? _ember[3] : _ember[1]) : (ph < .3 ? _wisp[5] : (ph < .6 ? _wisp[4] : _wisp[2])));
    }
  }

  /// Two slits that open, white and then ember. They glance at the wisp now and then.
  void _eyes(SigilState st, double settle) {
    final e = smooth(SigilState.up1 - .7, SigilState.up1, st.ta), cycle = st.time % 6.2, y = _rise(st.ta) + 11 + (settle > .5 && cycle > 2.2 && cycle < 3.6 ? 1 : 0);
    if (e <= .05 || y > _feet || st.time % 4.1 > 3.98) return;
    final color = st.ta < SigilState.up1 + .4 ? 0xFFFFFBD4 : _ember[4];
    for (final (x, d) in const [(_guestX + 15.6, -1.0), (_guestX + 20.4, 1.0)]) {
      _glow(x, y + .5, 3.6, 0xFFF06E28, .12 * e);
      _dot(x - .5, y, color, wide: 2);
      if (_s > .6) _dot(x + d * .8, y - 1, _ember[3]);
    }
  }

  // ---------------------------------------------------------------- to the screen

  static const _b4 = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5];
  late final _places = Float32List(n * n * 8), _colors = Int32List(n * n * 4), _corners = _quads(n * n);

  static Uint16List _quads(int most) {
    final n = min(most, 16383), out = Uint16List(n * 6);
    for (var i = 0, v = 0; i < out.length; i += 6, v += 4) {
      out[i] = v;
      out[i + 1] = v + 1;
      out[i + 2] = v + 2;
      out[i + 3] = v + 2;
      out[i + 4] = v + 1;
      out[i + 5] = v + 3;
    }
    return out;
  }

  ui.Vertices? _runs(FxRole role, A4Colors look) {
    final near = sigilColors.near, shown = sigilColors.table(role, look);
    var runs = 0;
    for (var y = 0; y < n; y++) {
      var from = 0;
      int? now;
      for (var x = 0; x <= n; x++) {
        final p = y * n + x;
        int? color;
        if (x < n && _slab.inside[p] == 1) {
          final d = ((_b4[(y & 3) * 4 + (x & 3)] + .5) / 16 - .5) * sigilColors.spread;
          final r = (_r[p] + d).clamp(0, 255).toInt() >> 3, g = (_g[p] + d).clamp(0, 255).toInt() >> 3, b = (_b[p] + d).clamp(0, 255).toInt() >> 3;
          color = shown[near[r << 10 | g << 5 | b]];
        }
        if (color == now) continue;
        if (now != null && runs < 16383) {
          final q = runs * 8, l = from * 1.0, r = x * 1.0, top = y * 1.0;
          _places
            ..[q] = l
            ..[q + 1] = top
            ..[q + 2] = r
            ..[q + 3] = top
            ..[q + 4] = l
            ..[q + 5] = top + 1
            ..[q + 6] = r
            ..[q + 7] = top + 1;
          _colors.fillRange(runs * 4, runs * 4 + 4, now);
          runs++;
        }
        (now, from) = (color, x);
      }
    }
    if (runs == 0) return null;
    return ui.Vertices.raw(ui.VertexMode.triangles, Float32List.sublistView(_places, 0, runs * 8), colors: Int32List.sublistView(_colors, 0, runs * 4), indices: Uint16List.sublistView(_corners, 0, runs * 6));
  }
}

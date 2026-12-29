// The dragon, his cave and the parchment of hoard. Ported from Pixel Worlds, Copyright (c) 2026 Justin Finkelman, MIT licence.
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../kit.dart';
import 'paint.dart';
import 'paint_b.dart';

final hoardPalette = PixelPalette(const [
  0xFF04050A, 0xFF090B15, 0xFF101322, 0xFF181C32, 0xFF1A2444, 0xFF243560, 0xFF32497C, 0xFF46639A, 0xFF6584B8, 0xFF8EAAD2, 0xFFBCCBE6, 0xFFE4ECF6, //
  0xFF221D38, 0xFF332A52, 0xFF473A6C, 0xFF62528A, //
  0xFF0B2024, 0xFF113236, 0xFF194848, 0xFF24645C, 0xFF348270, 0xFF4FA488, 0xFF7CC8A4, 0xFFB4E8C4, 0xFF2C4226, 0xFF4C6A34, 0xFF7C9448, //
  0xFF24160C, 0xFF3E260E, 0xFF5E3B0F, 0xFF855714, 0xFFAE7A1C, 0xFFD4A02C, 0xFFF0CA4A, 0xFFFBE88A, 0xFFFFFBD4, //
  0xFF4A1010, 0xFF7C1E12, 0xFFB03A16, 0xFFE0641E, 0xFFF89A38, 0xFF3C3430, 0xFF6A5C50, 0xFF9C8A70, 0xFFCDB992, 0xFFEEDFB8, //
  0xFF2C2E3E, 0xFF474A5E, 0xFF6C7088, 0xFF9A9EB4, 0xFF6A1626, 0xFFA02A3A, 0xFFC84A56, 0xFFE0CFA0,
], swap: _ours);

/// The night of the cave is our violet.
int _ours(int v, FxRole role, A4Colors c) => switch (v) {
      0xFF1A2444 || 0xFF243560 || 0xFF32497C || 0xFF46639A || 0xFF6584B8 || 0xFF8EAAD2 || 0xFFBCCBE6 => turned(v, const Color(0xFF6E48DB)),
      _ => v,
    };

/// All that a drawing of him depends on. [h] is how long he is held, 0 to 1, [ta] the seconds since it burned.
class Breath {
  const Breath({required this.time, required this.h, required this.eye, required this.lid, required this.blink, required this.ring, required this.done, required this.ta, required this.waits, required this.sparks});
  final double time, h, eye, lid, ring, ta, sparks;
  final bool blink, done, waits;
}

typedef _Spot = ({double x, double y, double nx, double ny, double t});
typedef _Head = ({double x, double y, double ang, double jaw, double eye, double lid, double glow, bool fire});

const _hs = .86;
const _sc = 0xFF3A8C78, _dk = 0xFF1B4C4E, _lt = 0xFF6CBC9A, _bone = 0xFFECE2C6, _belly = 0xFFD8C690, _smokes = 0xFF7E84A0;
const _flame = [(1.0, 0xFFE0641E, 0xFFB03A16), (.74, 0xFFF89A38, 0xFFE0641E), (.5, 0xFFFBE88A, 0xFFF89A38), (.24, 0xFFFFFBD4, 0xFFFBE88A)];
const _coin = [0xFFB8851E, 0xFFDCAA30, 0xFF94641A, 0xFFF0CA4A, 0xFFC8962A];

/// Drawn at the numbers of the original, 40 high, and stood on the floor of a cave of any size.
class Dragon {
  void cave(Soft s, int w, int h) {
    s.rc(0, 0, w, h, s.lin(0, 0, 0, h, const [0xFF6A6890, 0xFF7A78A2, 0xFF55537A]));
    for (var y = 0; y < h; y += 2) {
      for (var x = 0; x < w; x += 2) {
        final v = (fbm(x * .02 + 3, y * .09) - .5) * .6 + (fbm(x * .1 + 40, y * .2) - .5) * .4;
        s.rc(x, y, 2, 2, v > 0 ? Soft.thin(0xC4C4EC, v * .5) : Soft.thin(0x0A0818, -v * .95));
      }
    }
    final dice = mulberry(6);
    for (var i = 0; i < 7; i++) {
      s.strokeP(0x660C0A1A, 1, (k) {
        var x = dice() * w, y = 4 + dice() * (h - 14);
        k.moveTo(x, y);
        for (var j = 0; j < 4; j++) {
          x += 8 + dice() * 18;
          y += (dice() - .42) * 5;
          k.lineTo(x, y);
        }
      });
    }
    s
      ..rc(0, h - 5, w, 5, s.lin(0, h - 5, 0, h, const [0xFF5A5878, 0xFF3C3A54]))
      ..rc(0, h - 5, w, 1, 0x4DD2D2F5);
  }

  void coins(Soft s, int w, int h) {
    s.c.translate(0, h - 40);
    final heap = (Track()
          ..moveTo(-2, 42)
          ..lineTo(-2, 35)
          ..quadraticCurveTo(16, 31, 40, 35)
          ..quadraticCurveTo(56, 36, 68, 42)
          ..closePath())
        .path;
    s.c.drawPath(heap, flat(const Color(0xFF94641A)));
    final dice = mulberry(5);
    for (var i = 0; i < 150; i++) {
      final x = dice() * 72 - 2, y = 31 + dice() * 10;
      if (!heap.contains(Offset(x, y))) continue;
      final rx = 1.5 + dice();
      s
        ..ell(x, y, rx, rx * .46, _coin[i % 5])
        ..rc(x - rx * .5, y - .9, rx, .6, 0x8CFFF6BE);
    }
  }

  // ---------------------------------------------------------------- his body

  static List<_Spot> _path(List<List<double>> p, int n) {
    final pts = [
      for (var i = 0; i <= n; i++)
        () {
          final t = i / n, u = 1 - t;
          double at(int q) => u * u * u * p[0][q] + 3 * u * u * t * p[1][q] + 3 * u * t * t * p[2][q] + t * t * t * p[3][q];
          return Offset(at(0), at(1));
        }(),
    ];
    return [
      for (final (i, q) in pts.indexed)
        () {
          final d = pts[min(n, i + 1)] - pts[max(0, i - 1)], l = d.distance == 0 ? 1 : d.distance;
          return (x: q.dx, y: q.dy, nx: -d.dy / l, ny: d.dx / l, t: i / n);
        }(),
    ];
  }

  static double _thick(double t) => lerp(10, 7.2, t);

  static void _tube(Soft s, List<_Spot> p, Object color) {
    s.fillP(color, (k) {
      for (final q in p) {
        k.lineTo(q.x - q.nx * _thick(q.t), q.y - q.ny * _thick(q.t));
      }
      for (final q in p.reversed) {
        k.lineTo(q.x + q.nx * _thick(q.t), q.y + q.ny * _thick(q.t));
      }
    });
    s
      ..ell(p.first.x, p.first.y, _thick(0), _thick(0), color)
      ..ell(p.last.x, p.last.y, _thick(1), _thick(1), color);
  }

  static void _plates(Soft s, List<_Spot> p, Object color) {
    for (var i = 3; i + 3 < p.length; i += 3) {
      final a = p[i], b = p[i + 3], ra = _thick(a.t), rm = lerp(ra, _thick(b.t), .86);
      final x = lerp(a.x, b.x, .86), y = lerp(a.y, b.y, .86), nx = lerp(a.nx, b.nx, .86), ny = lerp(a.ny, b.ny, .86);
      s.poly([
        [a.x + a.nx * ra * .34, a.y + a.ny * ra * .34],
        [a.x + a.nx * ra, a.y + a.ny * ra],
        [x + nx * rm, y + ny * rm],
        [x + nx * rm * .34, y + ny * rm * .34],
      ], color);
    }
  }

  static void _horn(Soft s, double x0, double y0, double x1, double y1, double w, int color) {
    final mx = (x0 + x1) / 2, my = (y0 + y1) / 2 - 5;
    s.fillP(
        color,
        (k) => k
          ..moveTo(x0 + 1.5, y0 - w / 2)
          ..quadraticCurveTo(mx, my - w / 3, x1, y1)
          ..quadraticCurveTo(mx, my + w / 2, x0 - 1.5, y0 + w / 2)
          ..closePath());
  }

  static void _to(Soft s, _Head o) => s.c
    ..translate(o.x, o.y)
    ..rotate(o.ang)
    ..scale(_hs);

  static Offset _on(_Head o, double x, double y) {
    final c = cos(o.ang), s = sin(o.ang);
    return Offset(o.x + (x * c - y * s) * _hs, o.y + (x * s + y * c) * _hs);
  }

  static void _head(Soft s, _Head o) => s.group(() {
        _to(s, o);
        _horn(s, -1, -6, -27, -11, 3.4, 0xFFB4A886);
        s
          ..poly([[3, -1], [-14, -4], [-2, 4]], 0xFF56A88C)
          ..poly([[3, 3], [-13, 6], [0, 10]], 0xFF4A9C84)
          ..poly([[4, 8], [-8, 14], [5, 12]], 0xFF3A8C78);
        // The inside of the mouth, then the lower jaw on its hinge.
        if (o.jaw > .02 && !o.fire) {
          s.fillP(
              0xFF3A0C10,
              (k) => k
                ..moveTo(9, 5)
                ..lineTo(49, 3)
                ..lineTo(9 + 40 * cos(o.jaw), 5 + 40 * sin(o.jaw) + 2)
                ..closePath());
        }
        s.group(() {
          s.c
            ..translate(9, 5)
            ..rotate(o.jaw)
            ..translate(-9, -5);
          for (final x in const [25, 31, 37, 42.5, 46]) {
            s.poly([[x - 1.2, 5], [x, 1.4], [x + 1.2, 5]], _bone);
          }
          s
            ..fillP(
                s.lin(0, 4, 0, 14, const [0xFF34806E, _dk]),
                (k) => k
                  ..moveTo(1, 3)
                  ..lineTo(47, 4.6)
                  ..quadraticCurveTo(51, 7, 46, 9.6)
                  ..lineTo(21, 12.6)
                  ..quadraticCurveTo(7, 15, -5, 9)
                  ..closePath())
            ..strokeP(
                _belly,
                1.7,
                (k) => k
                  ..moveTo(9, 12.6)
                  ..lineTo(44, 9.2))
            ..poly([[28, 11.4], [26, 16.5], [32, 11]], 0xFF56A88C)
            ..poly([[36, 10.4], [35, 14.5], [39.5, 10]], 0xFF56A88C);
        });
        // Skull and snout.
        s.fillP(
            s.lin(0, -13, 0, 7, const [_lt, _sc, _dk]),
            (k) => k
              ..moveTo(-8, -7)
              ..quadraticCurveTo(4, -14.5, 16, -11.5)
              ..lineTo(25, -8.5)
              ..quadraticCurveTo(35, -4.6, 44, -5.6)
              ..quadraticCurveTo(48, -9.4, 51.5, -5.6)
              ..quadraticCurveTo(55.5, -1.4, 52, 2.8)
              ..lineTo(30, 4.4)
              ..quadraticCurveTo(18, 5.6, 10, 6.2)
              ..quadraticCurveTo(0, 10.5, -8, 9.5)
              ..closePath());
        s.group(() {
          s.c.clipRect(const Rect.fromLTWH(-8, -13, 30, 22));
          var row = 0;
          for (var y = -11.0; y < 9; y += 4.2, row++) {
            for (var x = -8.0 + (row & 1) * 3; x < 22; x += 6) {
              s
                ..strokeP(0x57081E24, .9, (k) => k.arc(x, y, 3, .15, pi - .15))
                ..strokeP(0x21BEF0D6, .7, (k) => k.arc(x, y - 1.2, 3, pi + .5, pi * 2 - .5));
            }
          }
        });
        for (final x in const [24, 30, 36, 42]) {
          s.poly([[x - 1.2, 3.8], [x, 7.2], [x + 1.2, 3.8]], _bone);
        }
        s
          ..poly([[45.4, 3], [47, 9], [48.8, 2.8]], _bone)
          ..poly([[49.6, 2.8], [50.8, 7], [52.2, 2.4]], _bone)
          ..strokeP(
              0x8C081A20,
              .9,
              (k) => k
                ..moveTo(11, 6)
                ..quadraticCurveTo(30, 4.4, 52, 2.8))
          ..ell(48.4, -4.6, 1.5, 1, 0xFF081C20, 0, 7, -.3);
        for (final x in const [28, 33, 38]) {
          s.poly([[x - 1.6, -6.6 + (x - 28) * .16], [x - .4, -10 + (x - 28) * .26], [x + 1.6, -6 + (x - 28) * .16]], 0xFF8FD4B4);
        }
        // Brow, eye, horn.
        s.ell(19, -4.6, 4.4, 2.8, o.eye > .05 ? 0xFF0A2428 : 0xFF1C5450);
        if (o.eye <= .05) {
          s.strokeP(
              0xFF06181C,
              1.2,
              (k) => k
                ..moveTo(15, -4.4)
                ..quadraticCurveTo(19, -2.8, 23.6, -4.8));
        }
        s.poly([[8, -12.4], [27.5, -8.6], [24.5, -6], [12, -7.4]], 0xFF2A6F62);
        _horn(s, 6, -11.5, -25, -25, 4.6, _bone);
        s.strokeP(
            0x99786846,
            .8,
            (k) => k
              ..moveTo(1, -12.6)
              ..lineTo(0, -15.6)
              ..moveTo(-6, -15.4)
              ..lineTo(-7.4, -18.6)
              ..moveTo(-13, -18.6)
              ..lineTo(-14.2, -21.4));
      });

  /// The eye and the throat, which no light has to fall on.
  static void _face(Soft s, _Head o) {
    s.group(() {
      _to(s, o);
      if (o.eye > .05) {
        s
          ..ell(19.2, -4.7, 3.5, 2.2 * o.eye, 0xFFF6B62C)
          ..ell(19.2, -4.7, 2.2, 1.5 * o.eye, 0xFFFFE37A)
          ..rc(18.7, -4.7 - 2 * o.eye, 1.1, 4 * o.eye, 0xFF160804);
        if (o.lid > 0) {
          s.fillP(
              0xFF2A6F62,
              (k) => k
                ..moveTo(14.4, -8.4)
                ..lineTo(24.4, -8)
                ..lineTo(24.2, -5.2 - (1 - o.lid) * 1.6)
                ..lineTo(14.6, -5.4 - (1 - o.lid) * 1.6));
        }
      }
      if (o.glow > .55) {
        final a = smooth(.55, 1, o.glow);
        s.ell(48.4, -4.6, 1.5, 1, Soft.thin(0xFFAA3C, a), 0, 7, -.3);
        if (o.jaw > .02 && !o.fire) {
          s.fillP(
              Soft.thin(0xFF9628, .85 * a),
              (k) => k
                ..moveTo(12, 5.4)
                ..lineTo(46, 4)
                ..lineTo(12 + 34 * cos(o.jaw), 6 + 34 * sin(o.jaw) + 1)
                ..closePath());
        }
      }
    });
    if (o.eye > .05) {
      final e = _on(o, 19.2, -4.7);
      s.glow(e.dx, e.dy, 9, 0xFFAA28, .34 * o.eye, add: true);
    }
  }

  // ---------------------------------------------------------------- the fire

  /// The fire is the fill: out of the mouth, opening to the full height, with a ragged front that keeps moving.
  static void _stream(Soft s, double mx, double my, double fx, double time, double a, int h) {
    final len = fx - mx, tall = h / 40;
    if (len <= 0) return;
    int by(int color) => Soft.thin(color, a);
    if (len > 26) {
      final grown = smooth(20, 64, len);
      for (var ti = 0; ti < 2; ti++) {
        for (var j = 0; j < 8; j++) {
          final y = lerp(my, (3 + j * 4.9) * tall, grown) + (vnoise(time * 3 + j, 5 + ti) - .5) * 5, reach = 3 + 13 * vnoise(time * 6 + j * 1.7, 11 + ti) - ti * 3, x0 = fx - 18 * grown, x1 = fx - 3 + reach * grown, wd = (3.6 - ti) * tall * grown;
          s.fillP(
              by(ti == 0 ? _flame[0].$3 : _flame[1].$2),
              (k) => k
                ..moveTo(x0, y - wd)
                ..quadraticCurveTo(x0 + (x1 - x0) * .6, y - wd * .9, x1, y + (vnoise(time * 4, j) - .5) * 3)
                ..quadraticCurveTo(x0 + (x1 - x0) * .6, y + wd * .9, x0, y + wd));
        }
      }
    }
    for (final (ti, (wk, c0, c1)) in _flame.indexed) {
      final far = len * (1 - ti * .07), flow = time * (7 + ti * 2);
      const n = 56;
      final blunt = lerp(2.2, 9, smooth(24, 80, len));
      double mid(double x) => lerp(my, h / 2 + .5, smooth(0, 44, x)) + (vnoise(x * .06 - flow * .5, 30 + ti) - .5) * 3 * smooth(10, 60, x);
      double half(double x, int sd) => max(.6, (2.4 + 25 * tall * smooth(0, 50, x)) * wk * sqrt(max(0, 1 - pow(x / far, blunt))) + (vnoise(x * .22 + ti * 5 - flow, sd) - .5) * 7 * wk * smooth(4, 30, x));
      s.fillP(s.lin(mx, 0, mx + far, 0, [by(c0), by(c0), by(c1)]), (k) {
        k.moveTo(mx, my - 1.5);
        for (var i = 1; i <= n; i++) {
          final x = far * i / n;
          k.lineTo(mx + x, mid(x) - half(x, 2));
        }
        for (var i = n; i >= 0; i--) {
          final x = far * i / n;
          k.lineTo(mx + x, mid(x) + half(x, 9));
        }
      });
    }
    for (var i = 0; i < 18; i++) {
      final ph = (time * (1.4 + hash(i, 70)) + hash(i, 71)) % 1;
      s.rc(fx - 6 + ph * 22, 3 + hash(i, 72) * (h - 6) + sin(ph * 6 + i) * 2, 1, 1, by(i.isOdd ? 0xFFFBE88A : 0xFFE0641E));
    }
  }

  static void _wisp(Soft s, double x, double y, double rise, int seed, double a, double time) {
    for (var i = 0; i < 8; i++) {
      final t = (i / 8 + time * .2) % 1;
      smoke(s, x + (hash(i, seed) - .5) * (4 + t * 14) + t * 7, y - t * rise, 2 + t * 5, _smokes, a * sin(pi * t));
    }
  }

  /// One picture of the button, and how far the front of the fire is.
  double scene(Soft s, int w, int h, Breath b, {required ui.Image cave, required ui.Image coins}) {
    final time = b.time, dy = h - 40.0, dx = w < 172 ? -8.0 : 0.0;
    final inh = smooth(0, .14, b.h), open = smooth(.13, .2, b.h), shut = b.done ? smooth(.12, .6, b.ta) : 0.0;
    final fa = b.done ? 1 - smooth(.08, .55, b.ta) : 1.0, p = clamp01((b.h - .16) / .84), burning = p > 0 && fa > 0;
    final cold = b.waits ? 0.0 : smooth(2.5, 5.4, b.ta), soot = b.done ? smooth(.1, .7, b.ta) : 0.0, fl = .86 + .14 * vnoise(time * 9, 4);
    final _Head o = (
      x: 20 - 5 * inh * (1 - open) + 1.5 * open * (1 - shut),
      y: 24,
      ang: (-.1 * inh - .06 * open) * (1 - shut) + (burning ? (vnoise(time * 26, 1) - .5) * .035 * fa : 0),
      jaw: (.08 * inh + .36 * open) * (1 - shut),
      eye: b.blink ? 0 : b.eye,
      lid: b.lid,
      glow: inh * (1 - shut),
      fire: burning,
    );
    final mouth = _on(o, 30, 8), mx = mouth.dx + dx, my = mouth.dy + dy, fx = mx + (w + 14 - mx) * p;
    final lamps = <Lamp>[
      (w - 16, -14, 130, 0xFF8CB0FF, .5),
      if (burning) ...[(fx, h / 2, 46 + 60 * p, 0xFFFFA046, fa * fl), (mx + 6, my, 50, 0xFFFFC478, .9 * fa * fl)],
      if (o.glow > 0) (8 + dx, 32 + dy, 50, 0xFFFF9638, o.glow * (.9 + .1 * fl)),
      if (soot > 0) (w * .54, h + 2, 96, 0xFFFF6E28, .4 * soot * (1 - .8 * cold) * (.8 + .2 * vnoise(time * 5, 8))),
    ];
    const night = 0xFF4A5082;
    lit(s, w, h, night, lamps, (s) {
      s.show(cave);
      if (soot > 0) s.rc(50, 0, w - 50, h, s.lin(50, 0, w, 0, [0x00040308, Soft.thin(0x040308, .72 * soot), Soft.thin(0x040308, .8 * soot)]));
    });
    if (burning) _stream(s, mx, my, fx, time, fa, h);
    final neck = _path([[-14, 42], [-2, 40], [6, 27], [o.x, o.y]], 18);
    lit(s, w, h, night, lamps, (s) {
      s.c.translate(dx, dy);
      _tube(s, neck, s.lin(0, 12, 0, 40, const [0xFF4A9C84, _sc, _dk]));
      _plates(s, neck, _belly);
      _head(s, o);
    }, rims: [
      (-1.2, 1.2, (w, -10, 190, 0xAACCFF, .9)),
      (0, 1.1, (40, -20, 90, 0x82A0F0, .5)),
      if (burning) (-1, -1.3, (mx + 20, my + 4, 60, 0xFFD68C, fa)),
    ]);
    lit(s, w, h, night, lamps, (s) => s.show(coins, dx));
    s.group(() {
      s.c.translate(dx, dy);
      if (o.glow > 0) _plates(s, neck, Color.fromRGBO(255, (150 + 80 * o.glow).round(), 90, o.glow));
      _face(s, o);
      final n = _on(o, 51, -6);
      // The one he blows when you let go.
      if (b.ring >= 0) {
        final q = b.ring / 1.5, a = .95 * pow(max(0, 1 - q), 1.3);
        s.strokeP(Soft.thin(0xBECCEC, a), 1.7, (k) => k.ellipse(n.dx + 7 + q * 9, n.dy - 6 - q * 7, 3 + q * 2.4, 4.6 + q * 3, .25, 0, 7));
      }
    });
    if (burning) s.glow(fx - 10, h / 2, 50, 0xFF7824, .3 * fa * fl, add: true);
    if (soot > 0 && cold < 1) {
      // What is left: embers that wink out, and smoke that thins.
      final n = (28 * (1 - cold) * (.4 + .6 * b.sparks) * w / 192).round();
      for (var i = 0; i < n; i++) {
        final tw = hash(i, (time * 5).floor());
        if (tw < .4) continue;
        final up = (time * (.04 + hash(i, 44) * .07) + hash(i, 45)) % 1;
        s.rc((64 + dx + hash(i, 41) * (w - 80)).floor(), (h - 5 - up * (h - 13) * hash(i, 43)).floor(), 1, 1, tw > .78 ? 0xFFFBE88A : 0xFFF89A38);
      }
      final a = .26 * soot * (1 - cold);
      _wisp(s, w * .5, h - 9, h - 14, 3, a, time);
      _wisp(s, w * .74, h - 7, h - 12, 9, a, time + 2.2);
    }
    return fx;
  }
}

// ---------------------------------------------------------------- the parchment

const _line = 0xFF4A3A22, _ink = 0xFF26221C;

/// The edge of the sheet: stepped corners, small nicks and one tear at the bottom.
class _Sheet {
  _Sheet(this.w, this.h) : tear = (w * .43).round();
  final int w, h, tear;
  static int _nick(int v, int by, int salt, double least) => hash(v ~/ by, salt) > least ? 1 : 0;
  int _corner(int y) => switch (min(y, h - 1 - y)) { 0 => 5, 1 => 3, 2 => 2, 3 || 4 => 1, _ => 0 };
  late final top = [for (var x = 0; x < w; x++) _nick(x, 9, 1, .62)], low = [for (var x = 0; x < w; x++) x >= tear && x < tear + 5 ? const [1, 2, 3, 2, 1][x - tear] : _nick(x, 8, 2, .62)];
  late final left = [for (var y = 0; y < h; y++) _corner(y) + _nick(y, 7, 3, .66)], right = [for (var y = 0; y < h; y++) _corner(y) + _nick(y, 6, 4, .66)];

  /// How many pixels it is to the nearest edge, less than 0 outside.
  int edge(int x, int y) => y < 0 || y >= h || x < 0 || x >= w ? -1 : min(min(x - left[y], w - 1 - right[y] - x), min(y - top[x], h - 1 - low[x] - y));
}

/// Something soft that is worked out on a coarse net, for each pixel.
double Function(int x, int y) _net(int w, int h, double Function(int x, int y) f) {
  const q = 6;
  final cols = w ~/ q + 2, all = [for (var y = 0; y <= h ~/ q + 1; y++) for (var x = 0; x < cols; x++) f(x * q, y * q)];
  return (x, y) {
    final i = x ~/ q, j = y ~/ q, u = x % q / q, v = y % q / q, a = j * cols + i;
    return lerp(lerp(all[a], all[a + 1], u), lerp(all[a + cols], all[a + cols + 1], u), v);
  };
}

/// No soft edges: flat tones, a checker where two of them meet, a nicked edge and its hard shadow.
void paper(Soft s, int w, int h, {required bool dark, bool sealed = true}) {
  final sheet = _Sheet(w, h), dots = Dots(), tone = _net(w, h, (x, y) => fbm(x * .016 + 11, y * .036 + 5));
  int own(int v) => dark ? between(v, 0xFF6A5A78, .08) : v;
  final base = own(0xFFECDCB0), lite = own(0xFFF8EECB), shade = own(0xFFDFCC9C), deep = own(0xFFC9B281);
  for (var y = 0; y < h + 6; y++) {
    for (var x = 0; x < w; x++) {
      final e = sheet.edge(x, y);
      if (e < 0) {
        for (var k = 1; k <= 6; k++) {
          if (sheet.edge(x, y - k) < 0) continue;
          dots.add(x, y, dark ? 0xFF3A2D52 : _ink);
          break;
        }
        continue;
      }
      if (e == 0) {
        dots.add(x, y, _line);
        continue;
      }
      final v = tone(x, y), odd = (x + y).isOdd;
      var t = v < .41 ? shade : v < .45 ? (odd ? shade : base) : v < .56 ? base : v < .6 ? (odd ? lite : base) : lite;
      if (e == 1) {
        t = y < h ~/ 2 && y - sheet.top[x] <= 1 || x - sheet.left[y] <= 1 ? lite : deep;
      } else if (e < 9 && bayer(x, y) < (1 - (e - 1) / 7) * .62) {
        t = t == shade ? deep : shade;
      }
      dots.add(x, y, t);
    }
  }
  for (final (fx, fy) in const [(.31, .72), (.62, .2), (.78, .5), (.12, .86)]) {
    final x = (w * fx).round(), y = (h * fy).round();
    dots
      ..add(x, y, deep)
      ..add(x + 1, y, deep)
      ..add(x + 1, y + 1, deep);
  }
  dots.draw(s.c);
  if (sealed) _seal(s, 15, 15);
}

/// Wax with two tails of ribbon and three claw marks pressed into it.
void _seal(Soft s, int cx, int cy) {
  for (var i = 0; i < 11; i++) {
    final e = i > 8, o = i > 5 ? 1 : 0;
    s
      ..rc(cx - 5 - o, cy + 5 + i, e ? 1 : 4, 1, 0xFF6A1626)
      ..rc(cx + 1 + o, cy + 5 + i, e ? 1 : 4, 1, 0xFF8C2232);
    if (!e) continue;
    s
      ..rc(cx - 3, cy + 5 + i, 1, 1, 0xFF6A1626)
      ..rc(cx + 5, cy + 5 + i, 1, 1, 0xFF8C2232);
  }
  for (var y = -9; y <= 9; y++) {
    for (var x = -9; x <= 9; x++) {
      final r = sqrt(x * x + y * y), all = 7.7 + .9 * cos(atan2(y, x) * 8);
      if (r > all) continue;
      s.rc(cx + x, cy + y, 1, 1, r > all - 1.3 ? 0xFF6A1626 : r > 4.7 ? 0xFFA02A3A : r > 3.7 ? 0xFF6A1626 : 0xFFB83A4A);
    }
  }
  for (final k in const [-2, 0, 2]) {
    for (var j = 0; j < 4; j++) {
      s.rc(cx + k + 1 - ((j + 1) >> 1), cy - 2 + j, 1, 1, 0xFF6A1626);
    }
  }
  s
    ..rc(cx - 5, cy - 4, 1, 2, 0xFFE07A84)
    ..rc(cx - 4, cy - 5, 2, 1, 0xFFE07A84);
}

/// How much of the strength of a pixel in [Scorch.field] one full step of the burn takes.
const scorchScale = .72;

/// When the fire reaches each pixel of the paper, [w] by [h]: it goes along the button with the fire and climbs. The
/// button is [half] high to both sides of [mid], and the mouth is at [from].
class Scorch {
  Scorch(this.w, this.h, double mid, double half, double from, int seed) {
    final sheet = _Sheet(w, h), rough = _net(w, h, (x, y) => fbm(x * .05 + seed * 7, y * .05 + 50)), high = max(40.0, mid - half);
    for (var y = 0, i = 0; y < h; y++) {
      for (var x = 0; x < w; x++, i++) {
        final up = max(0.0, (y - mid).abs() - half) / high, side = x < from ? (from - x) / w * 1.5 : (x - from) / w * .42;
        _when[i] = sheet.edge(x, y) < 1 ? 9 : (sqrt(up * up * .8 + side * side) + .06) * (.5 + 1.1 * rough(x, y));
      }
    }
  }
  final int w, h;
  late final _when = Float32List(w * h);

  /// Kept as how strong each pixel is. Drawn through a matrix that cuts at one strength, it is all that has burned by
  /// then. [kind] 1 has the 4 by 4 pattern of a singed edge in it, from 2 on they sparkle, and 5 is only a few flakes
  /// of ash.
  void field(Soft s, int kind) {
    final dots = Dots();
    for (var y = 0, i = 0; y < h; y++) {
      for (var x = 0; x < w; x++, i++) {
        var d = _when[i];
        if (d > 8 || kind == 5 && hash(x, y) < .955) continue;
        if (kind == 1) d /= 1 - .296 * bayer(x, y);
        if (kind > 1) d += (hash(x + kind * 13, y - kind * 7) - .5) * .05;
        final a = (255 * (1 - scorchScale * d)).round();
        if (a > 2) dots.add(x, y, a << 24);
      }
    }
    dots.draw(s.c);
  }
}

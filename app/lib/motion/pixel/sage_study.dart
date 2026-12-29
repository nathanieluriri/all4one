// The wizard, his study and what he does there. Ported from Pixel Worlds (sage), Copyright (c) 2026 Justin Finkelman, MIT licence.
import 'dart:math';
import 'dart:ui' as ui;

import '../kit.dart';
import 'paint.dart';
import 'paint_b.dart';

final sagePalette = PixelPalette(const [
  0xFF04050A, 0xFF090B15, 0xFF101322, 0xFF181C32, 0xFF1A2444, 0xFF243560, 0xFF32497C, 0xFF46639A, 0xFF6584B8, 0xFF8EAAD2, 0xFFBCCBE6, 0xFFE4ECF6, //
  0xFF221D38, 0xFF332A52, 0xFF473A6C, 0xFF62528A, 0xFF8474B4, //
  0xFF0B2024, 0xFF113236, 0xFF194848, 0xFF24645C, 0xFF348270, 0xFF4FA488, 0xFF7CC8A4, 0xFFB4E8C4, 0xFF1C6C7C, 0xFF3CB4C8, 0xFF7CE0E0, 0xFFC8F8F4, //
  0xFF2C4226, 0xFF4C6A34, 0xFF4CA838, 0xFF8CE04A, 0xFFD0F48C, //
  0xFF24160C, 0xFF3E260E, 0xFF5E3B0F, 0xFF855714, 0xFFAE7A1C, 0xFFD4A02C, 0xFFF0CA4A, 0xFFFBE88A, 0xFFFFFBD4, //
  0xFF4A1010, 0xFF7C1E12, 0xFFB03A16, 0xFFE0641E, 0xFFF89A38, 0xFF3C3430, 0xFF6A5C50, 0xFF9C8A70, 0xFFCDB992, 0xFFEEDFB8, //
  0xFF8A5C44, 0xFFC08A68, 0xFFF0C49C, 0xFF2C2E3E, 0xFF474A5E, 0xFF6C7088, 0xFF9A9EB4, 0xFF6A1626, 0xFFA02A3A, 0xFFC84A56,
], spread: 9, swap: _ours);

/// His robe is ours. The stones stay a little greyer, so that he stands out from them.
int _ours(int v, FxRole role, A4Colors c) => switch (v) {
      0xFF1A2444 || 0xFF243560 || 0xFF32497C || 0xFF46639A || 0xFF6584B8 || 0xFF8EAAD2 => turned(v, const Color(0xFF6E48DB), strong: 1.2),
      0xFF332A52 || 0xFF473A6C || 0xFF62528A || 0xFF8474B4 => turned(v, const Color(0xFF5A5AA8), strong: .62),
      _ => v,
    };

/// What he is doing. [stir] is thinking about something of which it is known how far it is.
enum Doing { rest, think, search, read, stir, write, ask, done, failed }

const _desk = 37, _px = 50, _book = 55, _candle = (x: 73.5, y: _desk - 12.0);
const _robe = 0xFF4058AE, _robeD = 0xFF22306C, _robeL = 0xFF6480D2, _hat = 0xFF3A52A2, _hatD = 0xFF202E68, _gold = 0xFFD4A02C;
const _beard = 0xFFE8ECF4, _beardD = 0xFFA4ACC4, _skin = 0xFFECBE98, _skinD = 0xFFB98466, _soot = 0xFF2A2A34, _ash = 0xFF55555F;
const _neck = Offset(24, 24), _sho = Offset(21, 27.5), _ink = 0xFF26221C, _smokes = 0x7E84A0;

typedef _P = (double, double);

enum _Eyes { dot, wide, shut }

class _Pose {
  const _Pose({this.head = (0, 0), this.tilt = 0, this.hat = 0, this.eyes = _Eyes.dot, this.hand = (37, _desk - 2), this.far, this.front = false, this.soot = false, this.held});
  final _P head, hand;
  final _P? far;
  final double tilt, hat;
  final _Eyes eyes;
  final bool front, soot;
  final void Function(Soft s, Offset hand)? held;
  Offset get at => Offset(head.$1.roundToDouble(), head.$2.roundToDouble());
}

/// Drawn at the numbers of the original, 44 high, and stood on the floor of a room of any size.
class Study {
  void room(Soft s, int w, int h) {
    final desk = h - 7;
    s.rc(0, 0, w, h, s.lin(0, 0, 0, h, const [0xFF615F84, 0xFF5D5B80, 0xFF4D4B70]));
    for (var y = 0; y < h; y += 2) {
      for (var x = 0; x < w; x += 2) {
        final v = (fbm(x * .03 + 3, y * .07) - .5) * .5 + (fbm(x * .13 + 40, y * .2) - .5) * .3;
        s.rc(x, y, 2, 2, v > 0 ? Soft.thin(0xC4C4EC, v * .5) : Soft.thin(0x0A0818, -v * .9));
      }
    }
    // The rows are counted from the desk up, as in the original.
    for (var y = desk - 5, j = 0; y > -9; y -= 9, j++) {
      s
        ..rc(0, y, w, 1, 0x570C0A1A)
        ..rc(0, y + 1, w, 1, 0x1AC8C8F0);
      for (var x = (j.isOdd ? 0 : 11) + 6; x < w; x += 22) {
        s.rc(x, y - 8, 1, 8, 0x420C0A1A);
      }
    }
  }

  void desk(Soft s, int w, int h) {
    final d = h - 7;
    s
      ..rc(0, d, w, 7, s.lin(0, d, 0, h, const [0xFFB07C40, 0xFF7A4C22, 0xFF5A3414]))
      ..rc(0, d, w, 1, 0xFFD8A860)
      ..rc(0, d + 2, w, 1, 0x8C281406);
    for (var x = 13; x < w; x += 31) {
      s.rc(x, d + 3, 1, 4, 0x66281406);
    }
    // The candle, in a brass dish, on the far side of whatever he is working at.
    s
      ..rc(69, d - 1, 9, 2, 0xFFC8962A)
      ..rc(70, d - 2, 7, 1, 0xFFF0CA4A)
      ..rc(72, d - 9, 4, 8, 0xFFF2EAD0)
      ..rc(75, d - 9, 1, 8, 0xFFCDB992)
      ..rc(72, d - 6, 1, 3, 0xFFFFFBD4)
      ..rc(73.5, d - 11, 1, 2, 0xFF24160C);
  }

  // ---------------------------------------------------------------- the wizard: side on, a bent hat, a big nose, a beard down to the desk

  /// Where a point on his head is once the head has moved and tipped.
  static Offset _onHead(_Pose p, double x, double y) {
    final c = cos(p.tilt), s = sin(p.tilt), dx = x - _neck.dx, dy = y - _neck.dy;
    return _neck + p.at + Offset(dx * c - dy * s, dx * s + dy * c);
  }

  static void _hatOn(Soft s, _Pose p) => s.group(() {
        s.c
          ..translate(28, 12)
          ..rotate(p.hat)
          ..translate(-28, -12);
        s
          ..fillP(
              p.soot ? 0xFF1E2850 : s.lin(14, 0, 38, 0, const [_hatD, _hat, 0xFF5670C6]),
              (k) => k
                ..moveTo(20.6, 11.8)
                ..quadraticCurveTo(20.8, 5.4, 17.2, 3.8)
                ..lineTo(11.2, 6.2)
                ..quadraticCurveTo(17.4, 0, 26, 1.2)
                ..quadraticCurveTo(33.6, 3.4, 37, 11.4)
                ..closePath())
          ..strokeP(
              0x8C080C28,
              .9,
              (k) => k
                ..moveTo(20.8, 6.4)
                ..quadraticCurveTo(23, 4.2, 27, 4.6));
        if (!p.soot) {
          s
            ..rc(29, 6, 1, 1, 0xFFFBE88A)
            ..rc(32, 8, 1, 1, 0xFFFBE88A)
            ..rc(25, 8, 1, 1, 0xFFF0CA4A);
        }
        s
          ..strokeP(
              p.soot ? 0xFF5E3B0F : _gold,
              1.5,
              (k) => k
                ..moveTo(21, 10.6)
                ..quadraticCurveTo(29, 8.9, 36.6, 10.3))
          ..fillP(
              p.soot ? 0xFF182044 : s.lin(17, 0, 42, 0, const [_hatD, _hatD, _hat]),
              (k) => k
                ..moveTo(16.6, 12.2)
                ..quadraticCurveTo(29, 9.8, 41.8, 11.4)
                ..quadraticCurveTo(42.8, 12.8, 40.8, 13.6)
                ..quadraticCurveTo(29, 12.6, 18, 14.6)
                ..quadraticCurveTo(15.6, 13.8, 16.6, 12.2));
      });

  static void _head(Soft s, _Pose p) => s.group(() {
        final so = p.soot, at = _neck + p.at;
        s.c
          ..translate(at.dx, at.dy)
          ..rotate(p.tilt)
          ..translate(-_neck.dx, -_neck.dy);
        s
          // Hair down the back of his neck.
          ..fillP(
              so ? 0xFF44444E : _beardD,
              (k) => k
                ..moveTo(21.4, 12.6)
                ..quadraticCurveTo(16.4, 17, 17.2, 25.4)
                ..lineTo(22.4, 26.4)
                ..quadraticCurveTo(21.6, 19, 24, 14)
                ..closePath())
          ..ell(28.6, 17, 5, 5.6, so ? _soot : s.lin(24, 0, 34, 0, const [_skinD, _skin, _skin]))
          // The nose.
          ..fillP(
              so ? 0xFF34343E : _skin,
              (k) => k
                ..moveTo(32.6, 14.6)
                ..quadraticCurveTo(37.8, 16.4, 38.2, 18.8)
                ..quadraticCurveTo(36, 20.2, 33, 19.6)
                ..closePath());
        if (!so) {
          s
            ..rc(35.6, 19, 2, .8, _skinD)
            ..rc(31, 18.4, 2, 1.4, 0xFFE0A488);
        }
        s
          ..fillP(
              so ? s.lin(0, 18, 0, 38, const [_ash, 0xFF33333C]) : s.lin(25, 0, 38, 0, const [_beardD, _beard, 0xFFFFFFFF]),
              (k) => k
                ..moveTo(24.4, 17.4)
                ..lineTo(32.6, 20.2)
                ..quadraticCurveTo(36.8, 21, 37.4, 24.6)
                ..quadraticCurveTo(38, 30, 34.6, 34.6)
                ..quadraticCurveTo(33.2, 37, 31.4, 38.6)
                ..quadraticCurveTo(28.2, 35, 26.2, 30)
                ..quadraticCurveTo(23.8, 24, 24.4, 17.4))
          ..strokeP(
              so ? 0x800A0A0E : 0x8C606A8C,
              .8,
              (k) => k
                ..moveTo(28.6, 22.6)
                ..quadraticCurveTo(29.6, 29, 31.2, 35.4)
                ..moveTo(32.8, 23.6)
                ..quadraticCurveTo(34.6, 28, 33.6, 33)
                ..moveTo(26.2, 21)
                ..quadraticCurveTo(26.4, 26, 28, 31))
          // Moustache, and one large eyebrow.
          ..fillP(
              so ? _ash : 0xFFFFFFFF,
              (k) => k
                ..moveTo(32.4, 19.6)
                ..quadraticCurveTo(36.6, 19.4, 38, 23.8)
                ..quadraticCurveTo(34.8, 23, 31.8, 21.8)
                ..closePath())
          ..poly([[30.2, 13.2], [35.6, 13.9], [35, 15.4], [30.2, 14.9]], so ? 0xFF6A6A76 : 0xFFFFFFFF);
        _hatOn(s, p);
      });

  /// The same head, turned to face you.
  static void _headFront(Soft s, _Pose p) => s.group(() {
        s.c.translate(p.at.dx, p.at.dy);
        s
          ..fillP(
              _beardD,
              (k) => k
                ..moveTo(20, 12.6)
                ..quadraticCurveTo(17.4, 18, 18.6, 26)
                ..lineTo(33.4, 26)
                ..quadraticCurveTo(34.6, 18, 32, 12.6)
                ..closePath())
          ..ell(26, 17, 5.2, 5.4, s.lin(20, 0, 32, 0, const [_skinD, _skin, _skin]))
          ..fillP(
              s.lin(19, 0, 33, 0, const [_beardD, _beard, 0xFFFFFFFF]),
              (k) => k
                ..moveTo(20.4, 18)
                ..lineTo(31.6, 18)
                ..quadraticCurveTo(33.4, 26, 29.4, 33.6)
                ..quadraticCurveTo(27.6, 37, 26, 38.6)
                ..quadraticCurveTo(24.4, 37, 22.6, 33.6)
                ..quadraticCurveTo(18.6, 26, 20.4, 18))
          ..strokeP(
              0x8C606A8C,
              .8,
              (k) => k
                ..moveTo(24, 24)
                ..quadraticCurveTo(24.4, 30, 25.6, 35.6)
                ..moveTo(28.4, 24)
                ..quadraticCurveTo(28, 30, 26.8, 34))
          ..fillP(
              0xFFFFFFFF,
              (k) => k
                ..moveTo(26, 19.6)
                ..quadraticCurveTo(22.6, 19.6, 20.6, 23.4)
                ..quadraticCurveTo(24, 23, 26, 21.4)
                ..quadraticCurveTo(28, 23, 31.4, 23.4)
                ..quadraticCurveTo(29.4, 19.6, 26, 19.6))
          ..ell(26, 18.6, 1.7, 2.1, _skin)
          ..rc(25, 20, 2.4, .8, _skinD)
          ..poly([[21.6, 13.4], [25, 14.2], [25, 15.4], [21.6, 14.8]], 0xFFFFFFFF)
          ..poly([[30.4, 13.4], [27, 14.2], [27, 15.4], [30.4, 14.8]], 0xFFFFFFFF)
          ..fillP(
              s.lin(14, 0, 34, 0, const [_hatD, _hat, 0xFF5670C6]),
              (k) => k
                ..moveTo(19.2, 11.8)
                ..quadraticCurveTo(20.6, 4.6, 17.4, 3.2)
                ..lineTo(11.8, 5.6)
                ..quadraticCurveTo(18.4, -.4, 26, 1.4)
                ..quadraticCurveTo(31.6, 4.6, 32.8, 11.6)
                ..closePath())
          ..strokeP(
              0x8C080C28,
              .9,
              (k) => k
                ..moveTo(20.6, 5.8)
                ..quadraticCurveTo(23, 4, 26.6, 4.4))
          ..rc(27, 6, 1, 1, 0xFFFBE88A)
          ..rc(30, 8, 1, 1, 0xFFFBE88A)
          ..rc(23, 8, 1, 1, 0xFFF0CA4A)
          ..strokeP(
              _gold,
              1.5,
              (k) => k
                ..moveTo(19.4, 10.6)
                ..quadraticCurveTo(26, 9.2, 32.6, 10.6))
          ..ell(26, 12.4, 12.4, 2.3, s.lin(14, 0, 38, 0, const [_hatD, _hat, _hatD]));
      });

  static void _body(Soft s, _Pose p) {
    // The staff, propped against the wall.
    s
      ..strokeP(
          0xFF6A4A26,
          1.7,
          (k) => k
            ..moveTo(6.6, _desk + 2)
            ..lineTo(9.8, 7))
      ..poly([[10, 1.4], [12.8, 4.6], [10.4, 8], [7.8, 4.8]], 0xFF3CB4C8)
      ..rc(8, 7.4, 4, 1.4, 0xFFAE7A1C);
    if (p.far case (final x, final y)) {
      final (e, h) = _reach(const Offset(27, 27.5), Offset(x, y), 11, 15);
      s
        ..limb(27, 27.5, 3.4, e.dx, e.dy, 3, _robeD)
        ..limb(e.dx, e.dy, 3, h.dx, h.dy, 2.6, _robeD)
        ..ell(h.dx.round() + 1.6, h.dy.round(), 2.2, 1.9, p.soot ? 0xFF3A3A44 : _skinD);
    }
    s.fillP(
        s.lin(11, 0, 35, 0, const [_robeD, _robe, _robeL]),
        (k) => k
          ..moveTo(10.6, _desk + 2)
          ..quadraticCurveTo(10.4, 28, 16.6, 25)
          ..quadraticCurveTo(22, 22.6, 28.4, 24.6)
          ..quadraticCurveTo(33.6, 30, 34.6, _desk + 2)
          ..closePath());
    p.front ? _headFront(s, p) : _head(s, p);
  }

  /// Two bones of fixed length, so however far he reaches it stays an arm. The elbow hangs below the line to the hand.
  static (Offset, Offset) _reach(Offset from, Offset to, [double u = 11, double f = 14]) {
    var way = to - from;
    final d0 = way.distance == 0 ? 1.0 : way.distance, most = u + f - .4, least = (u - f).abs() + .4, k = d0 > most ? most / d0 : (d0 < least ? least / d0 : 1.0), d = d0 * k;
    way *= k;
    final e = way.direction + acos(((u * u + d * d - f * f) / (2 * u * d)).clamp(-1.0, 1.0));
    return (Offset(from.dx + u * cos(e), min(_desk + 1, from.dy + u * sin(e))), from + way);
  }

  static void _nearArm(Soft s, _Pose p) {
    final from = Offset(_sho.dx + (p.head.$1 * .6).round(), _sho.dy);
    final (e, raw) = _reach(from, Offset(p.hand.$1, p.hand.$2));
    final hand = Offset(raw.dx.roundToDouble(), raw.dy.roundToDouble());
    final a = (hand - e).direction, nx = -sin(a), ny = cos(a), wx = hand.dx - cos(a) * 2.4, wy = hand.dy - sin(a) * 2.4, skin = p.soot ? 0xFF4A4038 : _skin;
    p.held?.call(s, hand);
    s
      ..limb(from.dx, from.dy, 4.2, e.dx, e.dy, 3.8, _robe)
      // The forearm, in a sleeve that hangs open at the wrist.
      ..fillP(
          s.lin(e.dx, e.dy - 4, e.dx, e.dy + 6, const [_robeL, _robe, _robeD]),
          (k) => k
            ..moveTo(e.dx - nx * 3.8, e.dy - ny * 3.8)
            ..lineTo(wx - nx * 3, wy - ny * 3)
            ..lineTo(wx + nx * 3, wy + ny * 3)
            ..lineTo(wx - 2.4 + nx * 2, min(_desk + 1, wy + 7))
            ..lineTo(e.dx + nx * 3.8, e.dy + ny * 3.8)
            ..closePath())
      ..ell(e.dx, e.dy, 3.8, 3.8, _robe)
      ..strokeP(
          _gold,
          1.1,
          (k) => k
            ..moveTo(wx - nx * 3, wy - ny * 3)
            ..lineTo(wx + nx * 3, wy + ny * 3))
      ..ell(hand.dx, hand.dy, 2.4, 2, skin)
      ..rc(hand.dx + cos(a) * 1.6 - .5, hand.dy + sin(a) * 1.6 - 1.4, 1.6, 1.2, skin);
  }

  /// The eye is drawn after the light, so that it can be read.
  static void _eyes(Soft s, _Pose p, bool blink) {
    if (p.front) {
      for (final x in const [23.0, 28.0]) {
        final ex = x + p.at.dx, dy = p.at.dy;
        if (blink) {
          s.rc(ex, 16 + dy, 2, 1, 0xFF8A5C44);
        } else {
          s
            ..rc(ex, 15 + dy, 2, 2, 0xFFFFFFFF)
            ..rc(ex + (x < 26 ? 1 : 0), 15 + dy, 1, 2, 0xFF090B15);
        }
      }
      return;
    }
    final e = _onHead(p, 32.2, 16.2), x = e.dx.round(), y = e.dy.round();
    switch (blink ? _Eyes.shut : p.eyes) {
      case _Eyes.wide:
        s
          ..rc(x - 1, y - 1, 3, 2, 0xFFFFFFFF)
          ..rc(x + 1, y - 1, 1, 2, 0xFF090B15);
      case _Eyes.shut:
        s.rc(x - 1, y, 3, 1, p.soot ? 0xFF9A9EB4 : 0xFF8A5C44);
      case _Eyes.dot:
        s.rc(x, y - 1, 1, 2, 0xFF24160C);
    }
  }

  // ---------------------------------------------------------------- small things

  static void _flame(Soft s, double x, double y, double t, [double by = 1]) {
    final h = (5 + vnoise(t * 9, 3) * 2) * by, sway = (vnoise(t * 5, 7) - .5) * 2 * by;
    s
      ..glow(x, y - 2, 9 * by, 0xFFAA46, .5, add: true)
      ..fillP(
          0xFFF89A38,
          (k) => k
            ..moveTo(x - 1.6 * by, y)
            ..quadraticCurveTo(x - 2 * by, y - h * .5, x + sway, y - h)
            ..quadraticCurveTo(x + 2 * by, y - h * .5, x + 1.6 * by, y))
      ..ell(x, y - 1.4 * by, .9 * by, 1.6 * by, 0xFFFFFBD4);
  }

  static void _wisp(Soft s, double x, double y, double rise, int seed, double a, double t, [int color = _smokes]) {
    for (var i = 0; i < 7; i++) {
      final q = (i / 7 + t * .22) % 1;
      smoke(s, x + (hash(i, seed) - .5) * (3 + q * 10) + q * 4, y - q * rise, 1.6 + q * 4, color, a * sin(pi * q));
    }
  }

  static void _quill(Soft s, double x, double y, double a) => s.group(() {
        s.c
          ..translate(x, y)
          ..rotate(a);
        s
          ..strokeP(
              0xFFE4ECF6,
              1.2,
              (k) => k
                ..moveTo(-3, 0)
                ..lineTo(11, 0))
          ..poly([[3, 0], [12, -3], [11, .8]], 0xFFBCCBE6)
          ..poly([[4, 0], [11, 2.4], [11, 0]], 0xFF8EAAD2);
      });

  static void _cauldron(Soft s, bool tipped) => s.group(() {
        s.c.translate(_px + 2, _desk - 5);
        if (tipped) s.c.rotate(.5);
        if (!tipped) {
          s
            ..rc(-8, 4, 2, 2, 0xFF2C2E3E)
            ..rc(6, 4, 2, 2, 0xFF2C2E3E);
        }
        s.ell(0, 0, 10, 6, s.lin(-10, 0, 10, 0, const [0xFF181C32, 0xFF2C2E3E, 0xFF474A5E]));
        if (tipped) {
          s
            ..ell(9, -1, 2.4, 5.6, 0xFF101322)
            ..strokeP(
                0xFF090B15,
                1,
                (k) => k
                  ..moveTo(-6, -4)
                  ..lineTo(-3, 0)
                  ..lineTo(-5, 3));
        } else {
          s
            ..ell(0, -5, 9.2, 2.6, 0xFF6C7088)
            ..ell(0, -5, 7.8, 1.8, 0xFF4CA838);
        }
      });

  /// Where he is on the page: which of eight lines, how far along it, and how far through turning it.
  static ({int line, double along, double turn}) _page(double t) {
    final c = t % 3.2, n = c / .31;
    return c < 2.48 ? (line: n.floor(), along: n % 1, turn: 0) : (line: 8, along: 0, turn: (c - 2.48) / .72);
  }

  // ---------------------------------------------------------------- what he does

  static _Pose _pose(Doing act, double t) {
    switch (act) {
      case Doing.rest:
        return const _Pose();
      case Doing.think:
        // Stroking his beard.
        final ph = (t % 2.4) / 2.4, d = ph < .6 ? ph / .6 : 1 - smooth(.6, 1, ph);
        return _Pose(head: (0, -1), tilt: -.07, eyes: ph < .6 ? _Eyes.shut : _Eyes.dot, hand: (35.5 - d * 1.5, 25 + d * 7));
      case Doing.search:
        final w = sin(t * 2.6) > 0 ? 1.0 : 0.0;
        return _Pose(head: (2, 1), tilt: .14, eyes: _Eyes.wide, hand: (_px - 8 + w, _desk - 6), far: (_px + 1 - w, _desk - 19));
      case Doing.read:
        final c = _page(t), fl = c.turn > 0 ? sin(pi * min(1, c.turn * 2.4)) : 0.0;
        return _Pose(head: (1, c.line > 3 ? 1 : 0), tilt: .1 + .02 * (c.line % 4), hand: (40 - 3 * fl, 28 - 6 * fl));
      case Doing.stir:
        return _Pose(
            head: (1, 0),
            tilt: .12,
            hand: (42 + 2 * cos(t * 5), _desk - 18 + sin(t * 5)),
            held: (s, h) => s.strokeP(
                0xFFAE7A1C,
                1.5,
                (k) => k
                  ..moveTo(h.dx - 1, h.dy - 2)
                  ..lineTo(_px + 2 + 3 * cos(t * 5), _desk - 9)));
      case Doing.write:
        final ph = (t % 1.5) / 1.5, w = ph < .8 ? ph / .8 : 1 - smooth(.8, 1, ph), jig = ph < .8 && (t * 16) % 1 < .5 ? 1 : 0;
        return _Pose(head: (2, 1), tilt: .2, hand: (38 + 10 * w, _desk - 5.0 - jig), held: (s, h) => _quill(s, h.dx + 1, h.dy + 1, -1.15));
      case Doing.ask:
        final w = sin(t * 7) > 0 ? 1 : -1, up = t % 2.4 < 1.5;
        return _Pose(front: true, eyes: _Eyes.wide, hand: up ? (40.0 + 2 * w, 16) : (38, 22));
      case Doing.done:
        // Nodded off, the hat over his eyes.
        return _Pose(head: (1, 2 + (sin(t * 1.3) > 0 ? 1 : 0)), tilt: .34, hat: .16, eyes: _Eyes.shut, hand: (34, _desk - 4));
      case Doing.failed:
        return const _Pose(head: (-1, 0), tilt: -.1, hat: -.5, soot: true, eyes: _Eyes.wide);
    }
  }

  static void _props(Soft s, Doing act, double t) {
    switch (act) {
      case Doing.search:
        s
          ..rc(_px - 5, _desk - 2, 10, 2, 0xFFAE7A1C)
          ..rc(_px - 3, _desk - 4, 6, 2, 0xFF855714)
          ..ell(_px, _desk - 10, 7.4, 7.4, s.rad(_px - 2, _desk - 12, 8, const [0xFF7CE0E0, 0xFF3CB4C8, 0xFF1C6C7C]));
      case Doing.read:
        final c = _page(t);
        const b = _book, top = _desk - 15;
        // The stand, the covers, two pages.
        s
          ..poly([[b - 4, _desk + 1], [b + 4, _desk + 1], [b + 2, _desk - 4], [b - 2, _desk - 4]], 0xFF5E3B0F)
          ..rc(b - 7, _desk, 14, 2, 0xFF855714)
          ..poly([[b - 15, _desk - 1], [b + 15, _desk - 1], [b + 14, top - 1], [b - 14, top - 1]], 0xFF7C1E12)
          ..rc(b - 15, _desk - 2, 30, 1, 0xFF4A1010)
          ..poly([[b - 13, _desk - 3], [b, _desk - 2], [b, top + 2], [b - 12, top]], 0xFFF6F0DC)
          ..poly([[b, _desk - 2], [b + 13, _desk - 3], [b + 12, top], [b, top + 2]], 0xFFFFFFFF);
        for (var n = 0; n < 8; n++) {
          final right = n > 3;
          s.rc(right ? b + 2 : b - 11, top + 3 + n % 4 * 2.6 + (right ? -.4 : .4), 9, 1, c.turn > 0 || n > c.line ? 0x73322214 : 0xE6322214);
        }
        s.rc(b - .5, top + 2, 1, 11, 0xFF6A5C50);
        if (c.turn > 0) {
          final x = b + 13 * cos(pi * c.turn), y = top - 6 * sin(pi * c.turn);
          s
            ..poly([[b, _desk - 2], [b, top + 2], [x, y], [x, y + 12]], c.turn < .5 ? 0xFFF6F0DC : 0xFFFFFFFF)
            ..strokeP(
                0x8C322214,
                .8,
                (k) => k
                  ..moveTo(x, y)
                  ..lineTo(x, y + 12));
        }
      case Doing.stir:
        _cauldron(s, false);
      case Doing.write:
        final ph = (t % 1.5) / 1.5, w = min(1.0, ph / .8), n = (t / 1.5).floor() % 3;
        const b = _px - 1;
        s
          ..poly([[b - 14, _desk + 2], [b + 16, _desk + 2], [b + 14, _desk - 6], [b - 12, _desk - 6]], 0xFFF6F0DC)
          ..rc(b - 14, _desk + 1, 30, 1, 0xFF9C8A70)
          ..limb(b - 14, _desk, 2.4, b - 13, _desk - 6, 2.4, 0xFFCDB992)
          ..limb(b + 16, _desk, 2.4, b + 15, _desk - 6, 2.4, 0xFFCDB992);
        for (var i = 0; i <= n; i++) {
          s.rc(b - 9, _desk - 5 + i * 2.2, i < n ? 13 : 2 + 11 * w, 1, 0xD9281A0E);
        }
      case Doing.ask:
        const b = _px + 4;
        s
          ..poly([[b - 13, _desk + 2], [b + 15, _desk + 2], [b + 13, _desk - 6], [b - 11, _desk - 6]], 0xFFF6F0DC)
          ..rc(b - 13, _desk + 1, 28, 1, 0xFF9C8A70)
          ..rc(b - 8, _desk - 5, 16, 1, 0xB3281A0E)
          ..rc(b - 8, _desk - 3, 11, 1, 0xB3281A0E);
        for (var x = b - 4; x < b + 11; x += 2) {
          s.rc(x, _desk, 1, 1, 0xFFA02A3A);
        }
        for (final (x, y) in const [(-9, -1), (-8, 0), (-7, -1), (-9, 1), (-7, 1)]) {
          s.rc(b + x, _desk + y, 1, 1, 0xFFA02A3A);
        }
        _quill(s, b + 2, _desk - 4, -.3);
      case Doing.done:
        const b = _px + 2;
        s
          ..limb(b - 6, _desk - 3, 2.6, b + 10, _desk - 3, 2.6, s.lin(0, _desk - 6, 0, _desk, const [0xFFFFFBD4, 0xFFCDB992]))
          ..ell(b + 2, _desk - 3, 2.6, 2.6, 0xFFA02A3A)
          ..rc(b + 1, _desk - 4, 1, 1, 0xFFC84A56)
          ..rc(b + 1, _desk - 1, 1, 2, 0xFF6A1626)
          ..rc(b + 3, _desk - 1, 1, 2, 0xFF6A1626);
      case Doing.failed:
        s.ell(_px + 11, _desk - .4, 9, 1.4, 0xFF2C4226);
        _cauldron(s, true);
      case Doing.rest || Doing.think:
    }
  }

  static void _shine(Soft s, Doing act, double t) {
    switch (act) {
      case Doing.think:
        // Three motes going round until they meet, which is the idea.
        final c = (t % 3.8) / 3.8, r = c > .82 ? 1 - smooth(.82, .92, c) : smooth(0, .12, c);
        const cx = _px + 6, cy = 15;
        for (var i = 0; i < 3; i++) {
          for (var k = 5; k >= 0; k--) {
            final a = t * 3.4 + i * 2.094 - k * .2, x = (cx + cos(a) * 11 * r).round(), y = (cy + sin(a) * 5.5 * r).round();
            if (k > 0) {
              s.rc(x, y, 1, 1, k == 1 ? 0xFFFBE88A : (k < 4 ? _gold : 0xFF855714));
            } else {
              s
                ..rc(x - 1, y, 3, 1, 0xFFFFFBD4)
                ..rc(x, y - 1, 1, 3, 0xFFFFFBD4);
            }
          }
        }
        if (c > .9) {
          final q = c < .95 ? 1 : 2;
          s
            ..rc(cx - q - 1, cy, q * 2 + 3, 1, 0xFFFFFBD4)
            ..rc(cx, cy - q - 1, 1, q * 2 + 3, 0xFFFFFBD4)
            ..glow(cx, cy, 12, 0xFFDC78, .5, add: true);
        }
      case Doing.search:
        const cy = _desk - 10;
        s.glow(_px, cy, 15, 0x50DCE6, .34 + .1 * sin(t * 4), add: true);
        for (var i = 0; i < 3; i++) {
          final a = t * (2.4 - i * .5) + i * 2;
          s.strokeP(0xBFC8FFFA, 1, (k) => k.arc(_px, cy, 2.2 + i * 1.7, a, a + 1.5));
        }
        for (var i = 0; i < 5; i++) {
          if (hash(i, (t * 7).floor()) > .55) s.rc((_px - 4 + hash(i, 5 + (t * 2).floor()) * 8).round(), (cy - 4 + hash(i, 9 + (t * 2).floor()) * 8).round(), 1, 1, 0xFFC8F8F4);
        }
        s
          ..rc(_px - 4, cy - 5, 2, 1, 0xFFFFFFFF)
          ..rc(_px - 5, cy - 4, 1, 2, 0xFFFFFFFF);
      case Doing.read:
        final c = _page(t);
        const b = _book, top = _desk - 15;
        if (c.turn <= 0) {
          final x = ((c.line > 3 ? b + 2 : b - 11) + 9 * c.along).round(), y = (top + 3 + c.line % 4 * 2.6).round();
          s
            ..rc(x, y, 2, 1, 0xFFFFFBD4)
            ..rc(x - 2, y, 2, 1, 0xFFF0CA4A)
            ..glow(x, y, 5, 0xFFD278, .5, add: true);
        } else {
          // What the flick of his finger leaves in the air.
          for (var i = 0; i < 5; i++) {
            final a = pi * max(0, c.turn - i * .07);
            s.rc((b + 15 * cos(a)).round(), (top - 1 - 8 * sin(a) + i * 2).round(), 1, 1, i.isOdd ? 0xFFFBE88A : 0xFFFFFBD4);
          }
        }
      case Doing.stir:
        const cx = _px + 2;
        s
          ..ell(cx, _desk - 10, 7.4, 1.5, 0xFF8CE04A)
          ..ell(cx - 2 + 2 * cos(t * 5), _desk - 10, 3, .8, 0xFFD0F48C)
          ..glow(cx, _desk - 11, 16, 0x78FF46, .3, add: true);
        for (var i = 0; i < 7; i++) {
          final ph = (t * (.5 + hash(i, 1) * .5) + hash(i, 2)) % 1, x = (cx - 6 + hash(i, 3) * 12 + sin(ph * 5 + i) * 1.5).round(), y = (_desk - 11 - ph * 12).round();
          if (ph < .82) {
            s
              ..rc(x, y, 2, 2, 0xFF8CE04A)
              ..rc(x, y, 1, 1, 0xFFD0F48C);
          } else {
            s
              ..rc(x - 1, y, 1, 1, 0xFFD0F48C)
              ..rc(x + 2, y, 1, 1, 0xFFD0F48C)
              ..rc(x, y - 1, 1, 1, 0xFFD0F48C);
          }
        }
        _wisp(s, cx + 1, _desk - 13, 16, 4, .2, t, 0x96DC82);
      case Doing.ask:
        // The mark over an innkeeper's head when he has something for you.
        final y = 4 + const [0, -1, -2, -1][(t * 6).floor() % 4];
        const x = 49;
        s
          ..rc(x + 1, y, 9, 13, _ink)
          ..rc(x, y + 1, 11, 11, _ink)
          ..rc(x + 1, y + 1, 9, 11, 0xFFFFFBD4)
          ..rc(x + 2, y + 13, 3, 1, _ink)
          ..rc(x + 1, y + 14, 2, 1, _ink)
          ..rc(x + 2, y + 12, 2, 1, 0xFFFFFBD4)
          ..rc(x + 4, y + 3, 3, 5, 0xFFE0641E)
          ..rc(x + 4, y + 9, 3, 2, 0xFFE0641E);
      case Doing.done:
        for (var i = 0; i < 2; i++) {
          final ph = (t * .45 + i * .5) % 1, x = (44 + ph * 9 + sin(ph * 6) * 1.5).round(), y = (18 - ph * 14).round(), c = ph > .75 ? 0xFF46639A : 0xFFBCCBE6;
          s
            ..rc(x, y, 3 + i, 1, c)
            ..rc(x + 2 + i, y + 1, 1, 1, c)
            ..rc(x + 1, y + 2, 1 + i, 1, c)
            ..rc(x, y + 3, 3 + i, 1, c);
        }
        if (t < 5) _wisp(s, _candle.x, _candle.y + 1, 16, 2, .4 * (1 - t / 5), t);
      case Doing.failed:
        final less = 1 - .45 * smooth(4, 8, t);
        _wisp(s, _px + 8, _desk - 6, 30, 5, .42 * less, t, 0x464654);
        _wisp(s, _px - 2, _desk - 8, 26, 8, .3 * less, t + 1.7, 0x464654);
        for (var i = 0; i < 7; i++) {
          if (hash(i, (t * 5).floor()) > .5) s.rc((_px - 6 + hash(i, 31) * 26).round(), (_desk - 1 - hash(i, 32) * 3).round(), 1, 1, i.isOdd ? 0xFFF89A38 : 0xFFE0641E);
        }
        // The end of his beard is still alight.
        final b = _onHead(const _Pose(head: (-1, 0), tilt: -.1), 31.4, 37);
        _flame(s, b.dx.roundToDouble(), b.dy.roundToDouble(), t, .55);
        if (t < .34) {
          s
            ..glow(_px, _desk - 10, 70, 0xFFC878, 1 - t / .34, add: true)
            ..glow(_px, _desk - 10, 26, 0xFFFFE6, 1 - t / .34, add: true);
        }
      case Doing.rest || Doing.write:
    }
  }

  static List<Lamp> _lamps(Doing act, double t) => switch (act) {
        Doing.think => [(_px + 6, 15, 40, 0xFFFFD278, (t % 3.8) / 3.8 > .9 ? .75 : .26)],
        Doing.search => [(_px, _desk - 10, 72, 0xFF5AE6EB, .9 + .1 * sin(t * 4))],
        Doing.stir => [(_px + 2, _desk - 11, 66, 0xFF96FF5A, .86 + .14 * vnoise(t * 6, 2))],
        Doing.done => const [(52, -18, 110, 0xFF82A0FF, .9)],
        Doing.failed => [(_px + 4, _desk - 5, 60, 0xFFFF682C, .75 + .2 * vnoise(t * 6, 3)), const (52, -18, 110, 0xFF82A0FF, .55), if (t < .34) (_px, _desk - 10, 150, 0xFFFFDCA0, 1 - t / .34)],
        _ => const [],
      };

  /// One picture. [t] is how long he has been doing it, [time] is for all that never stops. [text] is where the words
  /// begin: it is darker from there on. [dark] goes to 1 between two scenes.
  void scene(Soft s, int w, int h, Doing act, double t, double time, {required ui.Image room, required ui.Image desk, int text = 92, double dark = 0}) {
    const night = 0xFF444876;
    final dy = h - 44.0, candle = act != Doing.done && act != Doing.failed, dim = act == Doing.search || act == Doing.stir ? .45 : 1.0, p = _pose(act, t);
    final own = [
      ..._lamps(act, t),
      if (candle) (_candle.x, _candle.y, 112, 0xFFFFB86E, dim * (.86 + .14 * vnoise(time * 8, 1))),
    ];
    final lamps = <Lamp>[for (final (x, y, r, c, a) in own) (x, y + dy, r, c, a)];
    final (mx, my, _, tone, _) = lamps.first;
    void down(Soft s) => s.c.translate(0, dy);
    s.group(() {
      if (act == Doing.failed && t < .26) s.c.translate(((hash((t * 60).floor(), 1) - .5) * 3).roundToDouble(), ((hash((t * 60).floor(), 2) - .5) * 2).roundToDouble());
      lit(s, w, h, night, lamps, (s) {
        s.show(room);
        if (act == Doing.failed) {
          down(s);
          for (final (x, y, r) in const [(54, 16, 17), (44, 15, 11), (64, 18, 11)]) {
            s.c.drawOval(Rect.fromCircle(center: Offset(x * 1.0, y * 1.0), radius: r * 1.0), Paint()..shader = s.rad(x, y, r, const [0xB0040308, 0x90040308, 0x00040308], const [0, .6, 1]));
          }
        }
      });
      // He is always lit from in front, by whatever he is working at.
      lit(s, w, h, night, lamps, (s) {
        down(s);
        _body(s, p);
      }, rims: [(-1.2, -.3, (mx, my, 70, tone & 0xFFFFFF, .8))]);
      lit(s, w, h, night, lamps, (s) {
        s.show(desk);
        down(s);
        _props(s, act, t);
      });
      lit(s, w, h, night, lamps, (s) {
        down(s);
        _nearArm(s, p);
      }, rims: [(-1, -.6, (mx, my, 60, tone & 0xFFFFFF, .7))]);
      down(s);
      _eyes(s, p, time % 3.7 < .13 && time > .2 && p.eyes != _Eyes.shut);
      s
        ..glow(10.2, 4.6, 5, 0x5ADCE6, .3 + .1 * sin(time * 2), add: true)
        ..rc(10, 4, 1, 1, 0xFFC8F8F4);
      if (candle) _flame(s, _candle.x, _candle.y + 1, time);
      _shine(s, act, t);
    });
    s.rc(text, 0, w - text, h - 7, s.lin(text, 0, w, 0, const [0x0006050E, 0x6606050E, 0x8006050E], const [0, .4, 1]));
    if (dark > 0) s.rc(0, 0, w, h, Soft.thin(0x06050E, dark * .9));
  }
}

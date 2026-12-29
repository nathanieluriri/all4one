// The raven, his branch and the tower. Ported from Pixel Worlds (raven), Copyright (c) 2026 Justin Finkelman, MIT licence.
import 'dart:math';
import 'dart:ui' as ui;

import '../kit.dart';
import 'paint.dart';
import 'paint_b.dart';

const _ramp = [0xFF7C1E12, 0xFFB8421A, 0xFFE0641E, 0xFFF89A38, 0xFFF0CA4A, 0xFFFBE88A, 0xFFFFFBD4];

final ravenPalette = PixelPalette(const [
  0xFF04050A, 0xFF101322, 0xFF181C32, 0xFF1E2446, 0xFF243560, 0xFF32497C, 0xFF46639A, 0xFF6F8CC0, 0xFF8EAAD2, 0xFFE4ECF6, //
  0xFF332A52, 0xFF3B3A80, 0xFF473A6C, 0xFF62528A, 0xFF8A6AA6, 0xFF565A84, 0xFF787CA4, 0xFFA0A2C0, 0xFFC6C4D2, 0xFF8C7E8C, //
  0xFF24160C, 0xFF5E3B0F, 0xFF855714, 0xFFAE7A1C, 0xFFD4A02C, 0xFFF0CA4A, 0xFFFBE88A, 0xFFFFFBD4, 0xFF7C1E12, 0xFFB8421A, 0xFFE0641E, 0xFFF89A38, //
  0xFF3C3430, 0xFF5A5266, 0xFF6A5C50, 0xFF9C8A70, 0xFFC8B08A, 0xFFECDCB0, 0xFFC23A30, 0xFF74201C,
], spread: 5, swap: _ours);

/// The evening is ours, and the light in the window has the colour of the role.
int _ours(int v, FxRole role, A4Colors c) => switch (v) {
      0xFF243560 || 0xFF32497C || 0xFF46639A || 0xFF6F8CC0 || 0xFF8EAAD2 => between(turned(v, const Color(0xFF6E48DB), by: .8, strong: 1.25), 0xFF1E1640, .14),
      0xFF7C1E12 || 0xFFB8421A || 0xFFE0641E || 0xFFF89A38 || 0xFFF0CA4A || 0xFFFBE88A => switch (role) {
          FxRole.read => turned(v, const Color(0xFFA98BFF), by: .94),
          FxRole.danger => turned(v, const Color(0xFFE0303A), by: .7),
          _ => v,
        },
      _ => v,
    };

// b body, w the near wing, f the far wing and tail, k bill, as dark as the body, l legs.
const _inks = {'b': 0xFF2C3050, 'w': 0xFF404A69, 'f': 0xFF20233A, 'k': 0xFF2C3050, 'l': 0xFF4A4450};
Sprite _spr(List<String> rows) => Sprite(rows, _inks);

/// On the branch, facing right. The feet are in row 17, under column 11.
const _sit = [
  '...........bbbbb.......', '..........bbbbbbbkkk...', '.........bbbbbbbbkkkkk.', '.........bbbbbbbbkkkkkk', '.........bbbbbbbbkkkk..', '.........bbbbbbbbb.....', //
  '........bbbbbbbbbbb....', '.......wbbbbbbbbb......', '......wwwbbbbbbbbb.....', '.....wwwwwbbbbbbb......', '....wwwwwwwbbbbbbb.....', '....wwwwwwwwbbbbb......', //
  '...wwwwwwwwwbbbbb......', '...wwwwwwwwwbbbb.......', '..wwwwwwwwwbbbbb.......', '..fwwwwww.bbbb.........', '.ffwwww...l.l..........', '.fffw....lllll.........', //
  'fff....................', 'ff.....................',
];
final _sits = _spr(_sit), _dark = Sprite(_sit, {for (final k in _inks.keys) k: 0xFF101322});
final _up = _spr([..._sit.take(5), '.........bbbbbbbb.....', '.........bbbbbbbbb....']);
final _caw = _spr(const ['...........bbbbb...kkk.', '..........bbbbbbbkkkkk.', '.........bbbbbbbbkkk...', '.........bbbbbbbb......', '.........bbbbbbbbkkkk..', '.........bbbbbbbbkk....', '.........bbbbbbbbb.....']);

/// The body in flight. Its middle is column 12, row 3.
final _fly = _spr(const ['...............bbbbb......', '.......bbbbbbbbbbbbbbkkk..', '.ffffbbbbbbbbbbbbbbbbkkkkk', 'fffffbbbbbbbbbbbbbbbbkkkk.', '.ffff.bbbbbbbbbbbbbbbb....', '.........bbbbbbbb.bb......']);

/// Up, level, down, and coming back up. In every one the wings are outside of the body, so there is always a bird to see.
final _wings = [
  (near: (_spr(const ['.w..........', '.ww.........', '.www........', '..www.......', '..wwww......', '...wwww.....', '...wwwww....', '....wwwww...', '....wwwwww..', '.....wwwwww.', '.....wwwwww.', '......wwwww.']), -8, -13), far: (_spr(const ['....f.', '...ff.', '...fff', '..ffff', '..ffff', '.ffff.', '.ffff.', 'ffff..', 'ffff..']), -1, -11)),
  (near: (_spr(const ['.wwwwwwww.', '.wwwwwwww.', '..wwwwwww.', '...wwwww..', '....wwww..', '.....ww...']), -3, 1), far: (_spr(const ['....ff..', '...fff..', '..ffff..', '.fffff..', '.ffffff.', 'ffffff..']), -2, -8)),
  (near: (_spr(const ['wwwwwwwww.', 'wwwwwwwww.', '.wwwwwwww.', '.wwwwwww..', '..wwwwww..', '..wwwww...', '...wwww...', '...www....', '....w.....']), -2, 2), far: (_spr(const ['fffff.', 'fffff.', '.ffff.', '.ffff.', '..fff.', '..ff..', '...f..']), 3, 2)),
  (near: (_spr(const ['ww............', 'wwww..........', '.wwwww........', '..wwwwwww.....', '....wwwwwwww..', '......wwwwwwww', '........wwwwww']), -11, -8), far: (_spr(const ['ff.....', '.fff...', '..ffff.', '....fff']), -6, -8)),
];

const _by = 26, _feet = 20, _eye = 0xFFE4ECF6;
const _rest = (30, _by - 3);
const _wtop = 8, _sill = 30, _wy = 19;

/// Take the letter until [_t0], cross until [_t1], then in at the window.
const _t0 = .1, _t1 = .76, _high = 14;

/// Where he waits for news from the other side, just before the tower.
const ravenWaits = .7;

/// One raven under way. [p] is how far he is. A [guest] comes from outside, with a letter of his own. On the way [home]
/// he brings the letter back when it could not be sent.
class Flight {
  Flight({this.guest = false, this.p = 0, this.home = false, this.letter = true, this.low = 0});
  final bool guest;
  double p, low;
  bool home, letter;
}

/// All that a drawing depends on.
class Evening {
  const Evening({required this.time, required this.flights, required this.sent, required this.since, required this.look, required this.ready, required this.blink, required this.lost, required this.lit});
  final double time, since, look;
  final List<Flight> flights;

  /// He sits in the window, [since] so many seconds. He sits on the branch unless he does that or flies.
  final bool sent, ready, blink;

  /// It came back: a mark stands over him.
  final bool lost;

  /// How bright the window is: how far the first one is.
  final double lit;
}

/// Drawn at the numbers of the original, 192 by 40, with the tower at the right end of any width and more ground below.
class Sky {
  Sky(this.w, this.h) : tx = w - 37, wx = w - 25;
  final int w, h, tx, wx;

  /// The opening, a row at a time, so that its arch has steps.
  late final win = [
    for (var y = _wtop; y < _sill; y++)
      () {
        final dy = 17 - (y + .5), half = dy > 0 ? sqrt(max(0, 81 - dy * dy)).round() : 9;
        return Rect.fromLTWH(wx - half * 1.0, y * 1.0, half * 2, 1);
      }(),
  ];

  /// Whatever of him is past the far side of the opening has gone inside.
  late final _outside = rowsPath([for (var y = 0; y < h; y++) Rect.fromLTRB(-40, y * 1.0, win[(y - _wtop).clamp(0, win.length - 1)].right, y + 1.0)]);

  void back(Soft s) {
    final dots = Dots(), mid = (56 + tx) / 2;
    s.rc(0, 0, w, h, 0xFF46639A);
    for (var y = 15; y < 26; y++) {
      for (var x = 0; x < w; x++) {
        if (bayer(x, y) < (y - 14) / 4) dots.add(x, y, 0xFF62528A);
      }
    }
    for (final (x, y) in const [(52, 5), (70, 9), (88, 4), (107, 10), (126, 5), (140, 12), (62, 13), (118, 14), (38, 4), (146, 3), (164, 8), (181, 4), (199, 11)]) {
      if (x < tx - 3) dots.add(x, y, 0xFF8EAAD2);
    }
    dots.draw(s.c);
    for (var x = 0; x < w; x++) {
      final y = (23 + 2.2 * sin(x * .045 + 1) + 1.3 * sin(x * .11)).round();
      s.rc(x, y, 1, h - y, 0xFF3B3A80);
    }
    for (var x = 0; x < w; x++) {
      final y = (29.5 - 5 * exp(-pow((x - mid) / 44, 2)) + .8 * sin(x * .08)).round();
      s.rc(x, y, 1, h - y, 0xFF332A52);
    }
  }

  void tower(Soft s) {
    const stone = 0xFFC6C4D2, shade = 0xFFA6A4B8, lite = 0xFFE2E0EA;
    s.c.clipPath(Path.combine(PathOperation.difference, Path()..addRect(Rect.fromLTWH(0, 0, w * 1.0, h * 1.0)), rowsPath(win)), doAntiAlias: false);
    s.rc(tx, 6, w - tx, h - 6, stone);
    for (var x = tx; x < w; x += 8) {
      s
        ..rc(x, 2, 6, 4, stone)
        ..rc(x, 2, 6, 1, lite);
    }
    s.rc(tx, 6, 1, h - 6, shade);
    for (var y = 11; y < h + 6; y += 6) {
      s.rc(tx, y, w - tx, 1, 0x4D18122C);
      for (var x = tx + ((y ~/ 6).isOdd ? 4 : 10); x < w; x += 12) {
        s.rc(x, y - 5, 1, 5, 0x3818122C);
      }
    }
    for (final r in win) {
      s.rc(r.left - 2, r.top - 2, r.width + 4, 3, shade);
    }
    s
      ..rc(wx - 12, _sill, 24, 2, lite)
      ..rc(wx - 12, _sill + 2, 24, 1, shade);
  }

  void _branch(Soft s, int dip) {
    const bark = 0xFF8A5A2C, dark = 0xFF6E4420, pale = 0xFFC89858;
    for (var x = 0; x < 51; x++) {
      final y = _by + (x < 12 ? 1 : 0) - (x > 44 ? 1 : 0) + (x > 14 ? dip : 0), t = x < 10 ? 5 : (x < 28 ? 4 : (x < 42 ? 3 : 2));
      s
        ..rc(x, y, 1, t, bark)
        ..rc(x, y, 1, 1, pale)
        ..rc(x, y + t - 1, 1, 1, dark);
    }
    for (var i = 0; i < 8; i++) {
      s
        ..rc(42 + i, _by - 1 - i + dip, 1, 2, bark)
        ..rc(42 + i, _by - 1 - i + dip, 1, 1, pale);
    }
    for (var i = 0; i < 4; i++) {
      s.rc(46 + i, _by - 6 - (i >> 1) + dip, 1, 1, bark);
    }
    s
      ..rc(51, _by - 1 + dip, 2, 1, bark)
      ..rc(6, _by - 1, 1, 1, bark)
      ..rc(5, _by - 2, 1, 1, bark);
  }

  /// The letter is the thing to watch, so no light falls on it.
  static void _letter(Soft s, num x, num y) => s
    ..rc(x + 1, y, 5, 1, 0xFFFFFBD4)
    ..rc(x, y + 1, 7, 1, 0xFFECDCB0)
    ..rc(x + 1, y + 2, 5, 1, 0xFFC8B08A)
    ..rc(x, y + 1, 1, 1, 0xFFC8B08A)
    ..rc(x + 6, y + 1, 1, 1, 0xFF9C8A70)
    ..rc(x + 3, y, 1, 3, 0xFFC23A30)
    ..rc(x + 3, y + 2, 1, 1, 0xFF74201C);

  /// Where he is and what his wings are doing.
  (int, int, int, bool) at(Flight f, double time) {
    final beat = (time * 2.7) % 1, p = f.p, start = f.guest ? -16.0 : 52.0, end = tx - 13.0;
    var pose = beat < .27 ? 0 : (beat < .45 ? 1 : (beat < .78 ? 2 : 3)), carry = f.letter;
    double x, y;
    if (p < _t0 && f.home) {
      // Down onto the branch, wings up to brake.
      final u = 1 - p / _t0;
      x = lerp(52, _feet + 2, u);
      y = lerp(_high * 1.0, _by - 9, smooth(0, 1, u)) - 2 * sin(pi * u);
      if (u > .45) pose = u % .3 < .15 ? 0 : 1;
    } else if (p < _t0 && !f.guest) {
      // Off the branch: a hop onto the letter, then up with it.
      final u = p / _t0, v = (u % .5) / .5;
      carry = u >= .5;
      pose = v < .5 ? 0 : 2;
      if (!carry) {
        x = lerp(_feet + 2, _rest.$1 + 9, v);
        y = lerp(_by - 9, _rest.$2 - 4, v) - 3 * sin(pi * v);
      } else {
        x = lerp(_rest.$1 + 9, 52, v);
        y = lerp(_rest.$2 - 4, _high * 1.0, smooth(0, 1, v));
      }
    } else if (p < _t1) {
      x = lerp(start, end, f.guest ? p / _t1 : (p - _t0) / (_t1 - _t0));
      y = _high + f.low * (1 - smooth(.5, .7, p)) + (pose == 0 ? 1 : (pose == 2 ? -1 : 0));
    } else {
      // On past the opening, so that all of him goes in.
      final u = (p - _t1) / (1 - _t1);
      x = lerp(end, wx + 20, u);
      y = lerp(_high * 1.0, _wy + 1, smooth(0, .7, u));
    }
    return (x.round(), y.round(), pose, carry);
  }

  static void _bird(Canvas c, int x, int y, int pose, bool carry) {
    final (near: (near, nx, ny), far: (far, fx, fy)) = _wings[pose];
    far.draw(c, x + fx, y + fy);
    _fly.draw(c, x - 12, y - 3);
    if (carry) Soft(c)..rc(x - 6, y + 2, 1, 2, _inks['l']!)..rc(x - 4, y + 2, 1, 2, _inks['l']!);
    near.draw(c, x + nx, y + ny);
  }

  /// One picture of the button, and how far the first of them is.
  double scene(Soft s, Evening e, {required ui.Image back, required ui.Image tower}) {
    const amb = 0xFF787CAA, warm = 0xFFCD8C;
    final time = e.time, sent = e.sent, sits = !sent && e.flights.isEmpty, fl = .9 + .1 * vnoise(time * 8, 3);
    final arrive = sent ? smooth(0, .4, e.since) : 0.0, flash = sent ? 1 - smooth(.02, .3, e.since) : 0.0;
    // The wall takes the light in steps, so that its tones stay flat.
    final steady = ((.3 + .3 * e.lit) * 10).round() / 10 + (sent && flash <= .5 ? .3 : 0), lv = (.3 + .3 * e.lit + .3 * arrive) * fl;
    var split = sent ? w * 1.0 : 0.0;
    s.show(back);
    // Inside the window it glows. Two flat tones, and an edge between them that comes down from the arch as it heats.
    final heat = (1.2 + 2.3 * e.lit + 1.3 * arrive).clamp(0.0, 5.99), lo = _ramp[heat.floor()], hi = _ramp[heat.floor() + 1], edge = _wtop - 2 + heat % 1 * 26 + (fl - .95) * 16, glow = Dots();
    for (final r in win) {
      s.rc(r.left, r.top, r.width, 1, flash > .5 ? 0xFFFFFBD4 : lo);
      if (flash > .5) continue;
      for (var x = r.left.toInt(); x < r.right; x++) {
        if (bayer(x, r.top.toInt()) > clamp01((r.top - edge) / 5 + .5)) glow.add(x, r.top, hi);
      }
    }
    glow.draw(s.c);
    if (sent && flash <= .5) {
      // In, and turned round to look back.
      _dark.draw(s.c, wx + 13 - 22, _sill - 18, flip: true);
      if (!e.blink) s.rc(wx - 1, _sill - 16, 1, 1, 0xFFFBE88A);
    }
    final r = 14 + 24 * steady;
    lit(s, w, h, amb, const [], (s) => s.show(tower), more: (s) {
      final light = min(1.0, steady);
      s.c.drawRect(
          Rect.fromLTWH(0, 0, w * 1.0, h * 1.0),
          Paint()
            ..blendMode = BlendMode.plus
            ..shader = s.rad(wx, _wy, r, [Soft.thin(0xFFBE6E, light), Soft.thin(0xFFBE6E, light), Soft.thin(0xFFBE6E, light * .45), Soft.thin(0xFFBE6E, light * .45), 0x00FFBE6E], const [0, .5, .5, .999, 1]));
    });
    final dip = !sits && e.flights.any((f) => !f.guest && f.p > .05 && f.p < .13) ? 1 : 0;
    final up = sits && (e.ready || e.look > 0), beak = e.look % .38, caws = up && !e.ready && beak > .06 && beak < .24 && e.look < .76;
    lit(s, w, h, amb, const [], (s) {
      _branch(s, dip);
      if (!sits) return;
      const x = _feet - 11, y = _by - 18;
      if (up) {
        (caws ? _caw : _up).draw(s.c, x, y - 2);
        _sits.draw(s.c, x, y, from: 5);
      } else {
        _sits.draw(s.c, x, y);
      }
      // One wing lifted, ready to go.
      if (e.ready) _wings[0].near.$1.draw(s.c, _feet - 6 - 8, _by - 9 - 13);
    }, rims: [(-1, 0, (wx, _wy, w + 38, warm, .3 + lv * .4))]);
    if (sits || e.flights.any((f) => !f.guest && !f.home && f.p < _t0 * .5)) _letter(s, _rest.$1, _rest.$2 + dip);
    if (sits && !e.blink) s.rc(_feet + 3, _by - 16 - (up ? 2 : 0), 1, 1, _eye);
    if (e.lost && sits) {
      const x = _feet + 14, y = 1;
      s
        ..rc(x + 1, y, 9, 12, 0xFF24160C)
        ..rc(x, y + 1, 11, 10, 0xFF24160C)
        ..rc(x + 1, y + 1, 9, 10, 0xFFFFFBD4)
        ..rc(x, y + 11, 3, 2, 0xFF24160C)
        ..rc(x + 1, y + 10, 2, 2, 0xFFFFFBD4)
        ..rc(x + 4, y + 2, 3, 5, 0xFFC23A30)
        ..rc(x + 4, y + 8, 3, 2, 0xFFC23A30);
    }
    // In front of the tower, and in through the window.
    for (final f in e.flights) {
      final (x, y, pose, carry) = at(f, time + (f.guest ? f.low * .13 : 0));
      if (!f.home) split = max(split, min(x * 1.0, w * 1.0));
      void facing(Canvas c) {
        c.clipPath(_outside, doAntiAlias: false);
        if (f.home) {
          c
            ..translate(2 * x + 1, 0)
            ..scale(-1, 1);
        }
      }

      lit(s, w, h, amb, const [], (s) {
        facing(s.c);
        _bird(s.c, x, y, pose, carry);
      }, rims: [(-1, 0, (wx, _wy, 110, warm, (.4 + lv * .6) * (1 - smooth(_t1 - .1, _t1, f.p))))]);
      s.group(() {
        facing(s.c);
        if (carry) _letter(s, x - 9, y + 4);
        if (!e.blink) s.rc(x + 6, y - 1, 1, 1, _eye);
      });
    }
    return split;
  }
}

// The room and the guests of Round, from Pixel Worlds, Copyright (c) 2026 Justin Finkelman, MIT licence. Painted smooth
// on a page of 476 by 160, each guest lit by the candles, the hearth and the moon, and crushed to 49 colours.
import 'dart:math';
import 'dart:ui' as ui;

import '../kit.dart';
import 'paint.dart';

/// The page, and the height of the bar on it. [_more] of the wall goes on at both sides and [_up] of the roof
/// above it, for large places.
const _w = 476, _h = 160, _bar = 124, _more = 120, _up = 64, _hx = 372, _candles = [90, 200, 341];
const tavernWide = _w, tavernHigh = _h, tavernBar = _bar;

/// Five colours that stand nowhere in the room. They become those of the role, for the rail.
const railRamp = [0xFF4A0048, 0xFF860084, 0xFFC000BC, 0xFFFF00FA, 0xFFFFA0FF];

final tavernColors = PixelPalette([
  0xFF07060B, 0xFF0E0C14, 0xFF16131E, 0xFF201B28, 0xFF2B2533, 0xFF383040, //
  0xFF1C1210, 0xFF2C1A15, 0xFF40241A, 0xFF58301F, 0xFF754026, 0xFF96552E, 0xFFB9713A, 0xFFD99448, 0xFFF0BB62, 0xFFFBE09A, 0xFFFFF6D0, //
  0xFF3A1414, 0xFF5C1C18, 0xFF8A2A1C, 0xFFB8431F, 0xFFE0692A, //
  0xFF4A2E28, 0xFF6E4438, 0xFF946050, 0xFFB98470, 0xFFD8AC94, //
  ..._cold, //
  0xFF141C18, 0xFF1F2C24, 0xFF2E4034, 0xFF44584A, 0xFF647A66, //
  0xFF2A2238, 0xFF40345A, 0xFF5C4A7A, //
  0xFF4A4A52, 0xFF6C6C76, 0xFF96969E, 0xFFC4C4C8, //
  0xFF3AA890, 0xFF8FE6C8, //
  ...railRamp,
], swap: _swap);

/// Moonlight, the wizard's cloth and the knight's steel.
const _cold = [0xFF10182A, 0xFF1A2740, 0xFF27395A, 0xFF3A5078, 0xFF55709A, 0xFF7E97B8, 0xFFAEBFD4, 0xFFDFE7F0];

int _swap(int color, FxRole role, A4Colors c) {
  final rail = railRamp.indexOf(color);
  if (rail >= 0) {
    final p = role.colors(A4Colors.night);
    return [between(0xFF16131E, p.deep.toARGB32(), .4), p.deep.toARGB32(), between(p.deep.toARGB32(), p.shade.toARGB32(), .6), p.shade.toARGB32(), p.fill.toARGB32()][rail];
  }
  return _cold.contains(color) ? turned(color, FxRole.read.colors(A4Colors.night).deep, by: .6, strong: 1.25) : color;
}

// ---------------------------------------------------------------- the room

void _flame(Soft g, num x, num y, num s) {
  g.glow(x, y - 2 * s, 9 * s, 0xFFFFAA46, .6);
  g.fillP(0xFFF0BB62, (k) {
    k.moveTo(x - 1.4 * s, y);
    k.quadraticCurveTo(x - 2 * s, y - 3 * s, x, y - 6 * s);
    k.quadraticCurveTo(x + 2 * s, y - 3 * s, x + 1.4 * s, y);
  });
  g.ell(x, y - 1.6 * s, .8 * s, 1.6 * s, 0xFFFFF6D0);
}

void _hearth(Track k) {
  k.moveTo(_hx + 16, _bar);
  k.lineTo(_hx + 16, 88);
  k.quadraticCurveTo(_hx + 52, 54, _hx + 88, 88);
  k.lineTo(_hx + 88, _bar);
}

void _room(Soft g) {
  final rnd = mulberry(5);
  g.rc(-_more, 0, _w + _more * 2, _h, g.lin(0, 0, 0, _bar, [0xFF050409, 0xFF0E0B13, 0xFF17111A]));
  // rough stone
  for (var y = 30; y < _bar; y += 12) {
    for (var x = (y ~/ 12).isOdd ? -9 - _more : 4 - _more; x < _w + _more; x += 24 + (hash(x, y) * 10).floor()) {
      final w = 22 + hash(y, x) * 9;
      g.rc(x, y, w, 11, hash(x, y + 3) < .5 ? 0x73382E3C : 0x73221C28);
      g.rc(x, y, w, 1, 0x29786878);
    }
  }
  // lancet window: the citadel, small and far away
  final wx = 132, wy = 34, ww = 30, wh = 62;
  for (final ox in const [0, 38]) {
    g.fillP(0xFF030306, (k) {
      k.moveTo(wx + ox - 4, wy + wh + 3);
      k.lineTo(wx + ox - 4, wy + 16);
      k.quadraticCurveTo(wx + ox + ww / 2, wy - 26, wx + ox + ww + 4, wy + 16);
      k.lineTo(wx + ox + ww + 4, wy + wh + 3);
    });
    g.c.save();
    g.c.clipPath(
      (Track()
            ..moveTo(wx + ox, wy + wh)
            ..lineTo(wx + ox, wy + 17)
            ..quadraticCurveTo(wx + ox + ww / 2, wy - 18, wx + ox + ww, wy + 17)
            ..lineTo(wx + ox + ww, wy + wh))
          .path,
    );
    g.rc(wx + ox, wy - 12, ww, wh + 12, g.lin(0, wy - 6, 0, wy + wh, [0xFF070A1C, 0xFF13204E, 0xFF2C3A78]));
    for (var i = 0; i < 26; i++) {
      g.rc(wx + ox + rnd() * ww, wy - 6 + rnd() * 40, 1, 1, Soft.thin(0xFFDCE8FF, .3 + rnd() * .6));
    }
    for (var x = wx + ox; x < wx + ox + ww; x++) {
      final y = wy + 2 + 5 * sin(x * .09) + 2 * sin(x * .23), i = .4 + .6 * vnoise(x * .14, 2);
      g.rc(x, y, 1, 20, g.lin(0, y, 0, y + 20, [0x0046C8AA, Soft.thin(0xFF46C8AA, .5 * i), 0x006E3CAA]));
    }
    if (ox > 0) {
      final mx = wx + ox + 14, my = wy + 26;
      g.glow(mx, my, 26, 0xFFAAC6F0, .5);
      g.ell(mx, my, 9, 9, g.rad(mx - 3, my - 3, 10, [0xFFFFFFFF, 0xFFDFE7F0, 0xFF9DB6DC]));
      for (final (dx, w, h) in [(-8, 2, 9), (7, 2, 11), (-4, 2, 15), (3, 2, 17), (0, 3, 22)]) {
        g.rc(mx + dx - w / 2, my + 12 - h, w, h, 0xFF070A18);
        g.poly([
          [mx + dx - w / 2 - 1, my + 12 - h],
          [mx + dx + w / 2 + 1, my + 12 - h],
          [mx + dx, my + 12 - h - w * 2.4],
        ], 0xFF070A18);
      }
      g.fillP(0xFF0C1226, (k) {
        k.moveTo(mx - 15, my + 12);
        k.lineTo(mx + 15, my + 12);
        k.lineTo(mx + 3, my + 24);
        k.lineTo(mx - 6, my + 22);
      });
    }
    for (var x = wx + ox; x < wx + ox + ww; x++) {
      g.rc(x, wy + wh - 10 - 7 * fbm((x + ox) * .06, 4), 1, 30, 0xFF101A3C);
    }
    for (var y = wy - 10; y < wy + wh; y += 9) {
      g.rc(wx + ox, y, ww, 1, 0xE6030306);
    }
    g.rc(wx + ox + ww / 2 - .5, wy - 14, 1, wh + 14, 0xE6030306);
    g.c.restore();
  }
  g.rc(wx - 8, wy + wh + 2, 84, 4, 0xFF1A1418);
  g.rc(wx - 8, wy + wh + 2, 84, 1, 0x667896D2);
  g.glow(wx + 34, wy + 40, 80, 0xFF3C5AB4, .2);
  // posts, a low beam, and the dark above it
  for (final x in const [-_more, 0, 118, 222, 356, _w, _w + _more]) {
    g.rc(x - 6, 0, 12, _bar, g.lin(x - 6, 0, x + 6, 0, [0xFF2A1A18, 0xFF0E0A0E]));
    g.rc(x - 6, 0, 1, _bar, 0x4C78503C);
  }
  g.rc(-_more, 16, _w + _more * 2, 14, g.lin(0, 16, 0, 30, [0xFF2C1B18, 0xFF0E0A0E]));
  g.rc(-_more, 16, _w + _more * 2, 1, 0x4C8C5A3C);
  g.rc(-_more, 30, _w + _more * 2, 2, 0xB2000000);
  _roof(g);
  // chains, a hook, a cold iron ring with two guttering stubs
  for (final (x, len) in [(92, 22), (250, 15), (318, 30)]) {
    for (var y = 30; y < 30 + len; y += 3) {
      g.rc(x, y, 1, 2, 0xFF4A4A52);
    }
    g.strokeP(0xFF6C6C76, 1.2, (k) => k.arc(x + .5, 32 + len, 3, .3, 3.8));
  }
  g.ell(284, 44, 22, 4.6, 0xFF050409);
  g.ell(284, 43, 22, 4.2, g.lin(262, 0, 306, 0, [0xFF16131E, 0xFF4A4A52, 0xFF16131E]));
  g.ell(284, 42.5, 17, 2.6, 0xFF050409);
  g.strokeP(0xFF050409, 1, (k) {
    k.moveTo(284, 18);
    k.lineTo(265, 42);
    k.moveTo(284, 18);
    k.lineTo(303, 42);
  });
  for (final dx in const [-17, 14]) {
    g.rc(284 + dx - 1, 37, 2.4, 5, 0xFFB98470);
    _flame(g, 284 + dx, 37, .6);
  }
  for (final (x, len, col) in [(30, 16, 0xFF2E4034), (40, 12, 0xFF44584A), (196, 14, 0xFF2E4034), (206, 10, 0xFF1F2C24), (404, 9, 0xFF2E4034)]) {
    g.rc(x, 30, 1, 4, 0xFF2C1A15);
    g.fillP(col, (k) {
      k.moveTo(x - 3.4, 34);
      k.lineTo(x + 4.4, 34);
      k.lineTo(x + 2, 34 + len);
      k.lineTo(x - 2, 34 + len - 3);
    });
  }
  // shelves: jars, bottles, a skull
  for (final y in const [60, 86]) {
    g.rc(8, y, 100, 4, g.lin(0, y, 0, y + 4, [0xFF40241A, 0xFF16100F]));
    g.rc(8, y, 100, 1, 0x4CA0643C);
    for (var x = 12; x < 102; x += 9 + (hash(x, y) * 4).floor()) {
      final h = 8 + hash(x, y + 1) * 11, w = 4 + (hash(y, x) * 3).floor(), col = [0xFF1F2C24, 0xFF3A1414, 0xFF1A2740, 0xFF40241A, 0xFF2A2238][(x + y) % 5];
      g.rc(x, y - h, w, h, g.lin(x, 0, x + w, 0, [col, 0xFF07060B]));
      g.rc(x + w / 2 - 1, y - h - 3, 2, 3, col);
      g.rc(x + 1, y - h + 2, 1, h - 5, 0x47B4C8E6);
    }
  }
  g.ell(88, 80, 5.5, 5, 0xFFC4C4C8);
  g.rc(84.5, 82, 7, 4, 0xFF96969E);
  g.ell(86, 80, 1.5, 1.7, 0xFF07060B);
  g.ell(90, 80, 1.5, 1.7, 0xFF07060B);
  // the hearth: the only real light in the room
  final hx = 372, hy = 52;
  g.rc(hx, hy, 104, _bar - hy, g.lin(hx, 0, hx + 104, 0, [0xFF201B28, 0xFF383040, 0xFF16131E]));
  for (var y = hy; y < _bar; y += 11) {
    for (var x = hx + ((y ~/ 11).isOdd ? 0 : 9); x < hx + 104; x += 18) {
      g.rc(x, y, 17, 10, hash(x, y) < .5 ? 0x80544654 : 0x802C2432);
      g.rc(x, y, 17, 1, 0x38E6965A);
      g.rc(x, y + 10, 18, 1, 0xB2000000);
    }
  }
  g.fillP(0xFF040306, _hearth);
  g.strokeP(0x6BFF9646, 1.4, _hearth);
  g.strokeP(0xCC050409, 1, (k) {
    k.moveTo(hx + 14.5, _bar);
    k.lineTo(hx + 14.5, hy + 35);
    k.quadraticCurveTo(hx + 52, hy, hx + 89.5, hy + 35);
    k.lineTo(hx + 89.5, _bar);
  });
  g.rc(hx - 6, hy - 8, 116, 8, g.lin(0, hy - 8, 0, hy, [0xFF40241A, 0xFF16100F]));
  g.rc(hx - 6, hy - 8, 116, 1, 0x80E68C46);
  // a horned skull over the mantel
  final sx = hx + 52, sy = hy - 24;
  for (final s in const [-1, 1]) {
    g.fillP(g.lin(sx, 0, sx + s * 26, 0, [0xFFB98470, 0xFF4A2E28]), (k) {
      k.moveTo(sx + s * 6, sy - 3);
      k.bezierCurveTo(sx + s * 18, sy - 4, sx + s * 27, sy - 12, sx + s * 25, sy - 22);
      k.bezierCurveTo(sx + s * 22, sy - 12, sx + s * 15, sy - 8, sx + s * 6, sy + 1);
    });
  }
  g.fillP(g.lin(sx - 8, 0, sx + 8, 0, [0xFF96969E, 0xFFD8AC94, 0xFF6E4438]), (k) {
    k.moveTo(sx - 8, sy - 6);
    k.quadraticCurveTo(sx, sy - 11, sx + 8, sy - 6);
    k.lineTo(sx + 5, sy + 6);
    k.lineTo(sx + 3, sy + 14);
    k.lineTo(sx - 3, sy + 14);
    k.lineTo(sx - 5, sy + 6);
  });
  g.ell(sx - 3.6, sy - 1, 2.2, 2.6, 0xFF07060B);
  g.ell(sx + 3.6, sy - 1, 2.2, 2.6, 0xFF07060B);
  g.rc(sx - 1, sy + 6, 2, 4, 0xFF07060B);
  // a torn banner
  g.fillP(g.lin(322, 0, 346, 0, [0xFF3A1414, 0xFF5C1C18, 0xFF1C1210]), (k) {
    k.moveTo(322, 30);
    k.lineTo(346, 30);
    k.lineTo(346, 80);
    k.lineTo(341, 72);
    k.lineTo(337, 84);
    k.lineTo(332, 70);
    k.lineTo(327, 82);
    k.lineTo(322, 74);
  });
  g.strokeP(0x8CD8AC94, 1.2, (k) {
    k.moveTo(334, 40);
    k.lineTo(334, 60);
    k.moveTo(328, 46);
    k.lineTo(340, 46);
    k.arc(334, 52, 5, 0, 7);
  });
  // moonlight through the lancets
  for (final ox in const [0, 38]) {
    g.fillP(g.lin(0, wy, 0, _bar, [0x2A4664BE, 0x004664BE]), (k) {
      k.moveTo(wx + ox, wy);
      k.lineTo(wx + ox + ww, wy);
      k.lineTo(wx + ox + ww + 90, _bar);
      k.lineTo(wx + ox + 40, _bar);
    });
  }
  _sides(g);
  g.rc(-_more, 0, _w + _more * 2, _bar, 0x57050409);
}

/// The roof over the low beam: boards, rafters, smoke-black wood, and an owl who has seen it all.
void _roof(Soft g) {
  const wide = _w + _more * 2;
  g.rc(-_more, -_up, wide, _up + 16, g.lin(0, -_up, 0, 16, [0xFF1C1210, 0xFF16100F, 0xFF07060B]));
  for (var x = -_more; x < _w + _more; x += 19) {
    final dark = hash(x, 3);
    g
      ..rc(x, -_up, 18, _up + 12, Soft.thin(0xFF40241A, .1 + dark * .28))
      ..rc(x, -_up, 1, _up + 12, 0x99050409)
      ..rc(x + 4 + dark * 9, -_up + 10 + dark * 30, 1, 14, 0x66050409);
  }
  for (var x = -_more - 1; x <= _w + _more; x += 119) {
    for (final side in const [-1, 1]) {
      g.strokeP(
        0xFF050409,
        11,
        (k) => k
          ..moveTo(x, 18)
          ..lineTo(x + side * 58, -_up),
      );
      g.strokeP(
        0xFF2C1A15,
        8,
        (k) => k
          ..moveTo(x, 18)
          ..lineTo(x + side * 58, -_up),
      );
      g.strokeP(
        0x5996552E,
        1,
        (k) => k
          ..moveTo(x + side * 4, 16)
          ..lineTo(x + side * 61, -_up),
      );
    }
  }
  g.rc(-_more, -34, wide, 9, g.lin(0, -34, 0, -25, [0xFF40241A, 0xFF0E0A0E]));
  g.rc(-_more, -34, wide, 1, 0x668C5A3C);
  g.ell(176, -42, 6, 8, 0xFF2C1A15);
  g.ell(176, -48, 5.4, 4.6, 0xFF40241A);
  for (final s in const [-1, 1]) {
    g.poly([
      [176 + s * 5, -49],
      [176 + s * 5.4, -55],
      [176 + s * 1.5, -52],
    ], 0xFF40241A);
    g.ell(176 + s * 2.4, -48, 2, 2, 0xFFD99448);
    g.rc(175.5 + s * 2.4, -48.5, 1, 1, 0xFF07060B);
    g.rc(175 + s * 2, -35, 2, 2, 0xFFB9713A);
  }
  g.poly([
    [175, -46.6],
    [177, -46.6],
    [176, -44.4],
  ], 0xFFB9713A);
}

/// What stands where the page of the original ends: kegs on their rack, and beyond the hearth a shield with its swords.
void _sides(Soft g) {
  for (final (x, y) in [(-88, 106), (-50, 106), (-69, 72)]) {
    g.ell(x, y, 18.5, 18.5, 0xFF07060B);
    g.ell(x, y, 17.4, 17.4, g.rad(x + 5, y - 5, 24, [0xFF754026, 0xFF40241A, 0xFF1C1210]));
    for (var i = -2; i <= 2; i++) {
      final h = sqrt(17 * 17 - i * i * 36);
      g.rc(x + i * 6 - .5, y - h, 1, h * 2, 0x8C07060B);
    }
    for (final (r, col) in [(17, 0xFF4A4A52), (11.5, 0xFF383040)]) {
      g.strokeP(col, 1.5, (k) => k.arc(x, y, r, 0, 7));
    }
    g.rc(x - 1.5, y + 6, 3, 6, 0xFFB98470);
    g.rc(x - 3.5, y + 5, 7, 2, 0xFF96969E);
  }
  g.rc(-112, 119, 92, 5, 0xFF2C1A15);
  const x = _w + 58, y = 78;
  for (final s in const [-1, 1]) {
    g.strokeP(
      0xFF6C6C76,
      2.4,
      (k) => k
        ..moveTo(x - s * 26, y + 26)
        ..lineTo(x + s * 24, y - 26),
    );
    g.strokeP(
      0xFFC4C4C8,
      .8,
      (k) => k
        ..moveTo(x - s * 16, y + 15)
        ..lineTo(x + s * 24, y - 26),
    );
    g.strokeP(
      0xFF754026,
      3,
      (k) => k
        ..moveTo(x - s * 23, y + 17)
        ..lineTo(x - s * 14, y + 24),
    );
  }
  g.ell(x, y, 17, 17, 0xFF07060B);
  g.ell(x, y, 16, 16, g.rad(x - 5, y - 5, 24, [0xFF8A2A1C, 0xFF5C1C18, 0xFF1C1210]));
  g.strokeP(0xFF96552E, 2, (k) => k.arc(x, y, 15, 0, 7));
  g.ell(x, y, 5, 5, g.rad(x - 1, y - 1, 6, [0xFFF0BB62, 0xFF754026]));
}

void _counter(Soft g) {
  final rnd = mulberry(9);
  g.rc(-_more, _bar, _w + _more * 2, 9, g.lin(0, _bar, 0, _bar + 9, [0xFFB9713A, 0xFF754026, 0xFF40241A]));
  for (var i = 0; i < 130; i++) {
    g.rc(rnd() * (_w + _more * 2) - _more, _bar + 1 + rnd() * 7, 6 + rnd() * 30, 1, rnd() < .4 ? 0x3DFAC882 : 0x3D140A08);
  }
  for (final (x, w) in [(52, 9), (150, 6), (262, 11), (388, 7)]) {
    g.strokeP(0x990A0606, .8, (k) {
      k.moveTo(x, _bar + 2);
      k.lineTo(x + w, _bar + 6);
    });
  }
  g.rc(0, _bar, _w, 9, g.lin(0, 0, _w, 0, [0x80050409, 0x33050409, 0x00050409]));
  g.rc(-_more, _bar, _w + _more * 2, 1.1, 0x99FFD696);
  g.rc(-_more, _bar + 9, _w + _more * 2, 2, 0xFF07060B);
  g.c.save();
  g.c.clipRect(const Rect.fromLTWH(-_more * 1.0, _bar * 1.0, _w + _more * 2.0, 11));
  for (final x in _candles) {
    g.glow(x, _bar + 5, 46, 0xFFFFB45A, .6);
  }
  g.glow(_hx + 52, _bar + 3, 80, 0xFFFF963C, .5);
  g.c.restore();
  g.rc(-_more, _bar + 11, _w + _more * 2, _h - _bar - 11, g.lin(0, _bar + 11, 0, _h, [0xFF40241A, 0xFF1C1210, 0xFF07060B]));
  for (var x = 6 - 136; x < _w + _more; x += 68) {
    g.rc(x, _bar + 13, 56, 11, 0x99050409);
    g.rc(x, _bar + 23, 56, 1, 0x4C96552E);
  }
}

void _candle(Soft g, num x) {
  final b = _bar + 7.6;
  g.ell(x, b, 7, 1.9, 0xFF07060B);
  g.ell(x, b - .7, 6.4, 1.6, g.lin(x - 6, 0, x + 6, 0, [0xFF6C6C76, 0xFF383040, 0xFF16131E]));
  g.rc(x - 3, b - 11.5, 6, 11, g.lin(0, b - 12, 0, b, [0xFFFBE09A, 0xFFD8AC94, 0xFF946050]));
  g.rc(x - 3, b - 11.5, 6, 11, g.lin(x - 3, 0, x + 3, 0, [0x59FFF6D0, 0x00000000, 0x80281410]));
  g.rc(x - 3.9, b - 9, 1.7, 5.4, 0xFFD8AC94);
  g.ell(x - 3.1, b - 3.6, 1.1, 1.1, 0xFFD8AC94);
  g.rc(x + 2.1, b - 10.6, 1.5, 3.6, 0xFFB98470);
  g.ell(x + .6, b - 1.2, 3.6, 1, 0xFFB98470);
  g.ell(x, b - 11.5, 3, 1, 0xFFFFF6D0);
  g.rc(x - .4, b - 13.6, .9, 2.4, 0xFF07060B);
}

/// The fire, [heat] from 0 to 1. It answers how bright it is just now.
double _fire(Soft g, double time, double heat) {
  final f = heat * (.82 + .18 * (.6 * vnoise(time * 7, 3) + .4 * vnoise(time * 17, 9)));
  g.c.save();
  final k = Track();
  _hearth(k);
  g.c.clipPath(k.path);
  g.rc(_hx, 50, 104, _bar - 50, g.rad(_hx + 52, _bar + 8, 96, [Soft.thin(0xFFFFBE64, f), Soft.thin(0xFFE26424, .9 * f), 0xCC8A2414, 0x993A100E, 0x00080508]));
  for (var y = 62; y < _bar; y += 9) {
    g.rc(_hx + 16, y, 72, 1, 0x38080508);
  }
  // a couple of dozen thin tongues, red ones behind and tall, pale ones in front and low
  const tiers = [
    [0x00B8431F, 0xFFB8431F, 0xFFE0692A, 0xFFF0BB62],
    [0x00E0692A, 0xFFE0692A, 0xFFF0BB62, 0xFFFBE09A],
    [0x00F0BB62, 0xFFF0BB62, 0xFFFBE09A, 0xFFFFF6D0],
  ];
  for (var j = 0; j < 22; j++) {
    final tier = j < 10
            ? 0
            : j < 17
            ? 1
            : 2,
        q = hash(j, 21),
        dx = (hash(j, 22) - .5) * (64 - tier * 14),
        h0 = (52 - tier * 13) * (1 - .5 * dx / 34 * dx / 34) * (.6 + .4 * q) * heat;
    final fh = h0 * (.6 + .62 * vnoise(time * (3.6 + tier + q) + j * 9.1, j)), x = _hx + 52 + dx + (vnoise(time * 2.4 + j * 4, 7) - .5) * 7, sway = (vnoise(time * 2.3 + j * 1.7, 3) - .5) * fh * .6, wd = fh * .1 + 2.4;
    g.fillP(g.lin(0, _bar - fh, 0, _bar, tiers[tier]), (k) {
      k.moveTo(x - wd, _bar + 1);
      k.bezierCurveTo(x - wd * 1.3, _bar - fh * .4, x - wd * .15 + sway * .4, _bar - fh * .64, x + sway, _bar - fh);
      k.bezierCurveTo(x + wd * .45 + sway * .5, _bar - fh * .66, x + wd * 1.3, _bar - fh * .36, x + wd, _bar + 1);
    });
  }
  for (var i = 0; i < 22 * heat; i++) {
    final ph = (time * (.25 + hash(i, 1) * .3) + hash(i, 2)) % 1;
    g.rc(_hx + 30 + hash(i, 3) * 44 + sin(ph * 7 + i) * 4, _bar - 22 - ph * 50, 1, 1, ph < .5 ? 0xFFFBE09A : 0xFFE0692A);
  }
  g.c.restore();
  g.glow(_hx + 52, _bar - 12, 100, 0xFFFF6E1E, .22 * f);
  return f;
}

// ---------------------------------------------------------------- seven cups

/// It stands on (0, 0) with its handle on the outer side.
class _Cup {
  const _Cup(this.lip, this.grip, this.draw);
  final (num, num) lip, grip;
  final void Function(Soft g, bool full) draw;

  void at(Soft g, num x, num y, num side, num rot, bool full, num s) {
    g.c
      ..save()
      ..translate(x.toDouble(), y.toDouble())
      ..scale(side * s.toDouble(), s.toDouble())
      ..rotate(rot.toDouble());
    draw(g, full);
    g.c.restore();
  }
}

void _froth(Soft g, num w, num y) {
  for (var i = 0, n = (w / 2.7).ceil(); i < n; i++) {
    g.ell(-w / 2 + (i + .5) * w / n, y - .5 - i % 2, 2.4 + i % 3 * .35, 2, 0xFFFBE09A);
  }
  g.ell(-w * .16, y - 2.3, w * .2, .9, 0xFFFFF6D0);
  g.fillP(
    0xFFFBE09A,
    (k) => k
      ..moveTo(-w / 2 - .5, y + 1.4)
      ..quadraticCurveTo(-w / 2 - 2, y + 5.5, -w / 2 - .5, y + 8.5)
      ..lineTo(-w / 2 + 1, y + 7.5)
      ..lineTo(-w / 2 + .9, y + 1.4),
  );
}

void _hollow(Soft g, num w, num y) {
  g.ell(0, y, w / 2, 2.2, 0xFF07060B);
  g.ell(0, y + .5, w / 2 - 1.3, 1.4, 0xFF2C1A15);
  g.rc(-w / 2 + .4, y - .2, 3, 1, 0xFFD99448);
}

/// Oak staves, two iron hoops.
final _tankard = _Cup((-5, -18), (12.8, -9), (g, full) {
  g.strokeP(0xFF1C1210, 3.4, (k) => k.arc(8.5, -9, 5.2, -1.25, 1.25));
  g.strokeP(0xFF754026, 1, (k) => k.arc(8.5, -9, 5.6, -1.1, .3));
  for (var i = 0; i < 5; i++) {
    g.rc(-7.5 + i * 3, -18, 3, 18, g.lin(-7.5 + i * 3, 0, -4.5 + i * 3, 0, [i < 2 ? 0xFFB9713A : 0xFF96552E, i < 3 ? 0xFF754026 : 0xFF40241A]));
  }
  for (final yy in const [-15, -5]) {
    g.rc(-7.9, yy, 15.8, 2.6, g.lin(-7.5, 0, 7.5, 0, [0xFF96969E, 0xFF4A4A52, 0xFF16131E]));
    g.rc(-5, yy + .8, 1, 1, 0xFFC4C4C8);
    g.rc(1, yy + .8, 1, 1, 0xFFC4C4C8);
  }
  g.rc(-7.5, -1, 15, 1, 0xFF1C1210);
  full ? _froth(g, 15, -18) : _hollow(g, 15, -18);
});

/// Elven silver, no handle, a waist.
final _beaker = _Cup((-4, -18), (1, -7.5), (g, full) {
  g.fillP(g.lin(-5.5, 0, 5.5, 0, [0xFFDFE7F0, 0xFF7E97B8, 0xFF1A2740]), (k) {
    k.moveTo(-3.6, 0);
    k.lineTo(-2.8, -6);
    k.quadraticCurveTo(-3, -12, -5.4, -18);
    k.lineTo(5.4, -18);
    k.quadraticCurveTo(3, -12, 2.8, -6);
    k.lineTo(3.6, 0);
  });
  g.rc(-4.2, -1.4, 8.4, 1.6, g.lin(-4, 0, 4, 0, [0xFFAEBFD4, 0xFF27395A]));
  g.strokeP(0xBF10182A, .7, (k) {
    k.moveTo(-4, -13.4);
    k.quadraticCurveTo(0, -12, 4, -13.4);
    k.moveTo(-2.9, -7);
    k.quadraticCurveTo(0, -6, 2.9, -7);
  });
  for (final x in const [-2, .4, 2.6]) {
    g.strokeP(0x8010182A, .6, (k) {
      k.moveTo(x, -12);
      k.lineTo(x * .8, -7.6);
    });
  }
  g.rc(-3.9, -16.4, 1, 8, 0x8CFFFFFF);
  g.ell(0, -18, 5.4, 1.6, full ? 0xFFD99448 : 0xFF07060B);
  if (full) {
    g.ell(-1.2, -18.2, 2.6, .7, 0xFFFBE09A);
  } else {
    g.ell(0, -17.6, 4, 1, 0xFF1A2740);
  }
});

/// A squat fired mug with a thumbprint in it.
final _clay = _Cup((-4.5, -13.6), (10.6, -6.8), (g, full) {
  g.strokeP(0xFF2C1A15, 3, (k) => k.arc(8, -6.8, 3.8, -1.35, 1.35));
  g.strokeP(0xFF96552E, .9, (k) => k.arc(8, -6.8, 4.2, -1.2, .2));
  g.fillP(g.lin(-9, 0, 9, 0, [0xFFD99448, 0xFF96552E, 0xFF40241A]), (k) {
    k.moveTo(-5.6, 0);
    k.bezierCurveTo(-10, -3, -9.4, -10.4, -6.4, -13.4);
    k.lineTo(6.4, -13.4);
    k.bezierCurveTo(9.4, -10.4, 10, -3, 5.6, 0);
  });
  g.strokeP(0x8C1C1210, .9, (k) {
    k.moveTo(-8.6, -8.6);
    k.quadraticCurveTo(0, -7, 8.6, -8.6);
    k.moveTo(-8.4, -4);
    k.quadraticCurveTo(0, -2.4, 8.4, -4);
  });
  g.rc(-6.8, -14.6, 13.6, 1.8, g.lin(-6.6, 0, 6.6, 0, [0xFFF0BB62, 0xFFB9713A, 0xFF58301F]));
  g.ell(-3.4, -6.4, 1.5, 1.9, 0x4C1C1210);
  full ? _froth(g, 12.6, -14.6) : _hollow(g, 12.6, -14.4);
});

/// Tall pewter, lid thrown back, one rune that still works.
final _stein = _Cup((-4.5, -21), (12.4, -10.5), (g, full) {
  g.strokeP(0xFF0E0C14, 3.2, (k) => k.arc(7.6, -10.5, 5.4, -1.25, 1.25));
  g.strokeP(0xFF96969E, .9, (k) => k.arc(7.6, -10.5, 5.8, -1.1, .3));
  g.fillP(g.lin(-7, 0, 7, 0, [0xFFC4C4C8, 0xFF6C6C76, 0xFF201B28]), (k) {
    k.moveTo(-7, 0);
    k.lineTo(-6, -21);
    k.lineTo(6, -21);
    k.lineTo(7, 0);
  });
  for (final y in const [-19.4, -11.6, -2.6]) {
    g.rc(-7, y, 14, 1.8, 0x8C0E0C14);
    g.rc(-7, y, 14, .6, 0x80DFE7F0);
  }
  g.strokeP(0xFF3AA890, .9, (k) {
    k.moveTo(-1.6, -9.4);
    k.lineTo(-1.6, -5);
    k.moveTo(-1.6, -9.4);
    k.lineTo(1.6, -7.6);
    k.lineTo(-1.6, -6.4);
  });
  g.glow(0, -7.4, 5, 0xFF3AA890, .55);
  g.rc(-5.6, -18, 1.1, 14, 0x66FFFFFF);
  g.fillP(g.lin(6, -28, 10, -20, [0xFFC4C4C8, 0xFF383040]), (k) {
    k.moveTo(5.4, -21);
    k.lineTo(7.6, -29);
    k.quadraticCurveTo(10.6, -28.4, 10, -24.6);
    k.lineTo(7.4, -20.4);
  });
  g.ell(8.6, -29, 1.3, 1.3, 0xFF96969E);
  full ? _froth(g, 12, -21) : _hollow(g, 12, -21);
});

/// An aurochs horn in iron, stood on its point.
final _horn = _Cup((-3.4, -24.6), (1.6, -11), (g, full) {
  g.fillP(g.lin(-4, -24, -4, 1, [0xFF2C1A15, 0xFF58301F, 0xFF96552E, 0xFFFBE09A]), (k) {
    k.moveTo(-4.6, -23.6);
    k.bezierCurveTo(-4.6, -14, -5.6, -6, -6.6, .4);
    k.bezierCurveTo(-1, -1, 7.8, -8, 8.8, -23.6);
  });
  g.rc(-3.6, -21, 1.3, 12, 0x66FFDCAA);
  for (final (y, a) in [(-16, .5), (-9, .44)]) {
    g.strokeP(Soft.thin(0xFF0E0A0A, a), .9, (k) {
      k.moveTo(-5, y);
      k.quadraticCurveTo(1, y + 2.4, 7.6 + y * .12, y + .6);
    });
  }
  g.rc(-5.6, -25.4, 15.2, 3.2, g.lin(-6, 0, 9, 0, [0xFFC4C4C8, 0xFF6C6C76, 0xFF201B28]));
  for (final x in const [-3, 2, 7]) {
    g.ell(x, -23.8, .8, .8, 0xFFDFE7F0);
  }
  g.fillP(g.lin(-7, -6, -3, 0, [0xFF96969E, 0xFF201B28]), (k) {
    k.moveTo(-5.9, -5.6);
    k.lineTo(-6.8, .6);
    k.lineTo(-3.4, -1.2);
    k.lineTo(-2.2, -4.4);
  });
  g.c.save();
  g.c.translate(2, 0);
  full ? _froth(g, 13, -25.4) : _hollow(g, 13, -25.2);
  g.c.restore();
});

/// Black steel and a red stone. wine, not ale.
final _goblet = _Cup((-5, -18), (0.4, -5.6), (g, full) {
  g.ell(0, -.4, 6, 1.7, 0xFF07060B);
  g.ell(0, -1, 5.4, 1.4, g.lin(-5, 0, 5, 0, [0xFF7E97B8, 0xFF2B2533, 0xFF07060B]));
  g.rc(-1.4, -9.4, 2.8, 8.4, g.lin(-1.4, 0, 1.4, 0, [0xFF7E97B8, 0xFF16131E]));
  g.ell(0, -5.4, 2.5, 1.5, g.lin(-2.5, 0, 2.5, 0, [0xFFAEBFD4, 0xFF27395A]));
  g.fillP(g.lin(-7, 0, 7, 0, [0xFF7E97B8, 0xFF2B2533, 0xFF07060B]), (k) {
    k.moveTo(-6.8, -18);
    k.bezierCurveTo(-6.8, -11.6, -3, -9, 0, -9);
    k.bezierCurveTo(3, -9, 6.8, -11.6, 6.8, -18);
  });
  g.strokeP(0x8CAEBFD4, .7, (k) {
    k.moveTo(-6.2, -15.4);
    k.quadraticCurveTo(0, -13.6, 6.2, -15.4);
  });
  g.rc(-5.4, -17, 1, 5, 0x80DFE7F0);
  g.ell(0, -13, 1.5, 1.5, 0xFFB8431F);
  g.rc(-.6, -13.8, .9, .9, 0xFFF0BB62);
  g.ell(0, -18, 6.8, 1.8, full ? 0xFF5C1C18 : 0xFF07060B);
  if (full) {
    g.ell(-1.6, -18.2, 3, .8, 0xFFB8431F);
  } else {
    g.ell(0, -17.6, 5, 1.1, 0xFF201B28);
  }
  g.rc(-6.8, -18.6, 13.6, .9, 0xB2AEBFD4);
});

/// A soldier's cup, dented, older than he admits.
final _tin = _Cup((-4.5, -12.6), (10, -6.6), (g, full) {
  g.strokeP(0xFF16131E, 2.8, (k) {
    k.moveTo(6, -10.4);
    k.quadraticCurveTo(12.4, -10.4, 11.6, -5.6);
    k.quadraticCurveTo(11, -2.4, 6, -3);
  });
  g.strokeP(0xFF96969E, .9, (k) {
    k.moveTo(6.4, -10.8);
    k.quadraticCurveTo(12.6, -10.6, 12, -6);
  });
  g.fillP(g.lin(-7, 0, 7, 0, [0xFFC4C4C8, 0xFF6C6C76, 0xFF201B28]), (k) {
    k.moveTo(-6, 0);
    k.lineTo(-6.8, -12.4);
    k.lineTo(6.8, -12.4);
    k.lineTo(6, 0);
  });
  g.ell(-2.4, -5.4, 2.3, 2.9, 0x610E0C14);
  g.ell(-1.8, -6, 1.2, 1.6, 0x4CDFE7F0);
  for (final (x, y) in [(3, -3), (4.2, -8), (-4.6, -2)]) {
    g.rc(x, y, 1.2, 1, 0xB2754026);
  }
  g.rc(-7, -13.2, 14, 1.5, 0xFFDFE7F0);
  g.rc(-6.2, -1, 12.4, 1, 0x990E0C14);
  full ? _froth(g, 13, -13.2) : _hollow(g, 13, -13);
});

// ---------------------------------------------------------------- what a guest does

/// How a guest stands: the cup [lift]ed, [tip]ped, held high ([toast]), the head bowed, the seconds since the cup came
/// down ([hit]). With a [key] the picture is kept, because it will be needed again.
class Pose {
  /// How much later each guest puts his cup down than the one before him.
  static const wave = .09;
  double lift = 0, tip = 0, bow = 0, bob = 0, hop = 0, dip = 0, toast = 0, hit = -1, time = 0;
  bool full = true, shut = false, foam = false, busy = false;
  String key = 'wait';

  /// Guest [i] at the part [p] of the bar, or [tt] seconds after its end. He owns a seventh of it, and reaches for his cup
  /// a little before the one beside him has put his down. [up] and [slam] are when the empty cups rise and come down.
  factory Pose.of(int i, double p, double tt, double time, {double up = .12, double slam = 1.35}) {
    final s = Pose()..time = time;
    if (p >= 1) {
      s
        ..full = false
        ..foam = true
        ..bow = 1
        ..key = 'done';
      final rise = smooth(0, .42, tt - up - i * .07), e = tt - slam - i * wave;
      if (rise > 0 && e < .11) {
        // A breath in, then down.
        final wind = sin(clamp01((e + .24) / .24) * pi / 2) * .12, down = clamp01(e / .11);
        s
          ..toast = max(.0001, (rise + wind) * (1 - down * down))
          ..bow = 1 - rise
          ..key = rise >= 1 && e <= -.24 ? 'up' : '';
      } else if (e >= .11 && e < .4) {
        final k = e - .11;
        s
          ..hit = k
          ..hop = k < .14 ? sin(k / .14 * pi) * 1.6 : 0
          ..dip = 2 * max(0, 1 - k / .22)
          ..shut = k < .16
          ..key = '';
      } else if (e >= .4) {
        s.hit = e - .11;
      }
    } else {
      final lead = i > 0 ? .22 : 0.0, u = (p * guests - i + lead) / (1 + lead);
      if (u >= 1) {
        s
          ..bow = 1
          ..full = false
          ..foam = true
          ..key = 'done';
      } else if (u > 0) {
        s._drink(u);
      }
    }
    return s.._blink(i);
  }

  /// Guest [i] when nobody knows how long it takes: [u] of one sip, from a cup that never gets empty.
  factory Pose.sip(int i, double u, double time) {
    final s = Pose()..time = time;
    if (u > 0 && u < 1) {
      s
        .._drink(u)
        ..bow = 0
        ..full = true
        ..foam = false;
    }
    return s.._blink(i);
  }

  Pose();

  void _drink(double u) {
    final drop = clamp01((u - .8) / .13), land = clamp01((u - .93) / .07);
    lift = smooth(.08, .34, u) * (1 - drop * drop);
    tip = smooth(.34, .76, u);
    full = u < .7;
    // A look down at it first, and a nod when it lands.
    dip = sin(clamp01(u / .12) * pi) * 1.2 + sin(land * pi) * 1.4;
    hop = sin(land * pi) * 1.3;
    bow = smooth(.84, 1, u);
    shut = u > .24 && u < .86;
    busy = lift > .45;
    foam = u > .78;
    // Swallowing runs on the clock, so a bar that stands still is a long drink.
    bob = lift > .97 ? sin(time * 12) * .8 : 0;
    key = '';
  }

  void _blink(int i) {
    if (key.isNotEmpty && (time * (.19 + hash(i, 40) * .12) + hash(i, 41)) % 1 < .03) shut = true;
  }
}

// ---------------------------------------------------------------- seven guests

const _steel = [0xFFC4C4C8, 0xFF6C6C76, 0xFF2B2533], _iron = [0xFF6C6C76, 0xFF383040, 0xFF0E0C14];

int _tone(int c, num k) => 0xFF000000 | min(255, ((c >> 16 & 255) * k).round()) << 16 | min(255, ((c >> 8 & 255) * k).round()) << 8 | min(255, ((c & 255) * k).round());
(double, double) _rot((num, num) p, num a) => (p.$1 * cos(a) - p.$2 * sin(a), p.$1 * sin(a) + p.$2 * cos(a));

/// A limb that is lit from above and from the side of the hearth.
void _round(Soft g, num ax, num ay, num ra, num bx, num by, num rb, int color) {
  final a = atan2(by - ay, bx - ax);
  var nx = -sin(a), ny = cos(a);
  if (nx * .35 - ny * .94 < 0) (nx, ny) = (-nx, -ny);
  final mx = (ax + bx) / 2, my = (ay + by) / 2, r = max(ra, rb);
  g.limb(ax, ay, ra, bx, by, rb, g.lin(mx + nx * r, my + ny * r, mx - nx * r, my - ny * r, [_tone(color, 1.4), color, _tone(color, .62), _tone(color, .4)]));
}

void _plate(Soft g, num x, num y, num rx, num ry, [List<int> m = _steel]) {
  g.ell(x, y, rx, ry, g.lin(x - rx, y - ry, x + rx, y + ry, m));
  g.strokeP(0x8C050409, .9, (k) => k.ellipse(x, y, rx, ry, 0, .2, 2.9));
}

void _socket(Soft g, num ex, num ey, num s, Pose pose, int glint) {
  for (final side in const [-1, 1]) {
    final x = side * ex;
    g.ell(x, ey, 3.4 * s, 2.3 * s, 0x9E08050A);
    if (pose.shut) {
      g.strokeP(
        0xFF07060B,
        s,
        (k) => k
          ..moveTo(x - 2 * s, ey + .3 * s)
          ..lineTo(x + 2 * s, ey + .6 * s),
      );
    } else {
      g.ell(x, ey + .3, 1.8 * s, s, 0xFF07060B);
      g.rc(x - .1 * s, ey - .3 * s, 1.1 * s, .9 * s, glint);
    }
  }
}

void _scowl(Soft g, num ex, num ey, num s, int color, num w) {
  for (final side in const [-1, 1]) {
    g.strokeP(
      color,
      w * s,
      (k) => k
        ..moveTo(side * (ex + 3.8 * s), ey - 1.8 * s)
        ..quadraticCurveTo(side * ex, ey - 1.4 * s, side * (ex - 3 * s), ey + s),
    );
  }
}

void _grim(Soft g, num y, num w) => g.strokeP(
  0xE618080A,
  1.1,
  (k) => k
    ..moveTo(-w, y + .7)
    ..quadraticCurveTo(0, y - .5, w, y + .7),
);

/// Somebody at the bar. The cup leads: the hand stays on its grip, the elbow swings round the shoulder, the head tips to
/// meet it.
abstract class _Regular {
  _Regular({
    required this.cx,
    required this.hy,
    required this.ny,
    required this.sw,
    required this.sy,
    required this.mouth,
    required this.armW,
    required this.hand,
    required this.sleeve,
    required this.cuff,
    required this.glove,
    required this.cup,
    this.cupS = 1,
    required this.rest,
    this.side = 1,
    this.hearth = 1,
    this.lit = 1,
    this.backlit = false,
  });
  final double cx, hy, ny, sw, sy, armW, hand, cupS, rest, hearth, lit;
  final int side, cuff;
  final (num, num) mouth;
  final (int, int) sleeve, glove;
  final _Cup cup;
  final bool backlit;

  void torso(Soft g, Pose pose);
  void head(Soft g, Pose pose);
  void shoulder(Soft g) {}

  /// What shines by itself on the body and on the head.
  void sparkT(Soft g, Pose pose) {}
  void sparkH(Soft g, Pose pose) {}

  void _onHead(Soft g, Pose p, void Function(Soft g, Pose p) draw) {
    g.c
      ..save()
      ..translate(cx, ny + p.bow * 1.6 + p.bob * .7 + p.dip - 1.6 * p.tip)
      ..rotate(-side * (.17 * p.lift + .1 * p.tip - .05 * p.bow) - side * .07 * min(1, p.toast))
      ..translate(0, hy - ny);
    draw(g, p);
    g.c.restore();
  }

  void body(Soft g, Pose p) {
    torso(g, p);
    _onHead(g, p, head);
  }

  void spark(Soft g, Pose p) {
    sparkT(g, p);
    _onHead(g, p, sparkH);
  }

  /// Where the cup is: on the bar, at the mouth, or held up.
  (double x, double y, double rot) _hold(Pose p) {
    final s = cupS, rx = cx + side * rest, ry = _bar + 3.0;
    if (p.toast > 0) return (lerp(rx, cx + side * (sw * .72 + 7), p.toast), lerp(ry, hy + 7, p.toast), .16 * min(1, p.toast));
    final a = p.lift, turn = -(.7 + .5 * p.tip), arc = sin(a * pi);
    final (lx, ly) = _rot(cup.lip, turn);
    return (lerp(rx, cx + side * (mouth.$1 - s * lx), a) + side * 4 * arc, lerp(ry, hy + mouth.$2 - s * ly - 1.5 * p.tip, a) - 3 * arc + p.bob - p.hop, turn * smooth(.4, 1, a));
  }

  void arm(Soft g, Pose p) {
    // The bar hides whatever is below its top.
    g.c.clipRect(const Rect.fromLTWH(0, 0, _w * 1.0, _bar + 7.0));
    final (x, y, rot) = _hold(p);
    final (gx, gy) = _rot(cup.grip, rot);
    final w = armW, sx = cx + side * sw * .8, sy = this.sy + 4, hx = x + side * cupS * gx, hy = y + cupS * gy;
    // The elbow rests on the bar, and swings out and up round the shoulder as the cup rises.
    final ox = sw * .2 + 5, oy = _bar + 3 - sy, a0 = atan2(oy, ox), l0 = sqrt(ox * ox + oy * oy), t = p.toast > 0 ? min(1.0, p.toast) : p.lift;
    final (ta, tl) = p.toast > 0 ? (-.5, .6) : (.36, .52);
    final a = lerp(a0, ta, t), l = lerp(l0, max(13, l0) * tl, t), ex = sx + side * cos(a) * l, ey = min(_bar + 3.0, sy + sin(a) * l);
    final fx = hx - ex, fy = hy - ey, ux = ex - sx, uy = ey - sy, rS = w * .56, rE = w * .46, rH = w * .36;
    g.limb(sx, sy, rS + 1, ex, ey, rE + 1, sleeve.$2);
    _round(g, sx, sy, rS, ex, ey, rE, sleeve.$1);
    for (final q in const [.62, .8]) {
      g.strokeP(
        0x4C050409,
        .9,
        (k) => k
          ..moveTo(sx + ux * q - uy * .16, sy + uy * q + ux * .16)
          ..quadraticCurveTo(sx + ux * (q + .07), sy + uy * (q + .07), sx + ux * q + uy * .16, sy + uy * q - ux * .16),
      );
    }
    shoulder(g);
    g.limb(ex, ey, rE + 1, hx, hy, rH + 1, sleeve.$2);
    _round(g, ex, ey, rE, hx, hy, rH, sleeve.$1);
    _round(g, ex + fx * .6, ey + fy * .6, rE * .52 + rH * .48 + .9, ex + fx * .9, ey + fy * .9, rH + 1.1, cuff);
    g.strokeP(
      0x80050409,
      .8,
      (k) => k
        ..moveTo(ex + fx * .6 - fy * .14, ey + fy * .6 + fx * .14)
        ..lineTo(ex + fx * .6 + fy * .14, ey + fy * .6 - fx * .14),
    );
    cup.at(g, x, y, side, rot, p.full, cupS);
    final h = hand;
    g.c
      ..save()
      ..translate(hx, hy)
      ..scale(side * 1.0, 1)
      ..rotate(rot);
    g.ell(.4, 0, h + .9, h * .92 + .9, 0xBF050409);
    g.ell(.4, 0, h, h * .92, g.rad(-1, -1.6, h * 1.8, [glove.$1, glove.$2]));
    for (final i in const [-.5, 0, .5]) {
      g.strokeP(
        0x8C050409,
        .8,
        (k) => k
          ..moveTo(-h * .55, i * h)
          ..lineTo(h * .8, i * h + .5),
      );
    }
    g.ell(-h * .3, -h * .82, h * .5, h * .34, glove.$1);
    g.c.restore();
    if (p.lift <= .9 || p.tip <= .12 || p.tip >= .97) return;
    for (var j = 0; j < 2; j++) {
      final ph = (p.time * 2.1 + j * .5 + cx * .01) % 1;
      g.ell(cx + side * (mouth.$1 + 3 + j * 2.4), this.hy + mouth.$2 + 5 + ph * 13, .8, 1.3, Soft.thin(0xFFFBE09A, .95 - ph * .6));
    }
  }
}

/// A dwarf who has not taken the helmet off in years.
class _Ironhelm extends _Regular {
  _Ironhelm(double cx) : super(cx: cx, hy: 85, ny: 98, sw: 33, sy: 102, mouth: (0, 9), armW: 12.5, hand: 5.6, sleeve: (0xFF6C6C76, 0xFF16131E), cuff: 0xFF96552E, glove: (0xFF58301F, 0xFF1C1210), cup: _tankard, cupS: 1.12, rest: 16);
  static const _b = [0xFFD99448, 0xFF96552E, 0xFF40241A];
  void _pauld(Soft g, num s) {
    _plate(g, cx + s * 27, 104.5, 12.5, 8.8, _iron);
    _plate(g, cx + s * 28, 100.5, 11, 7);
    _plate(g, cx + s * 29, 97, 8.6, 5);
    g.fillP(g.lin(0, 82, 0, 96, [0xFFC4C4C8, 0xFF383040]), (k) {
      k.moveTo(cx + s * 26, 95);
      k.lineTo(cx + s * 34, 82);
      k.lineTo(cx + s * 34.5, 96);
    });
  }

  @override
  void shoulder(Soft g) => _pauld(g, side);
  @override
  void sparkH(Soft g, Pose pose) {
    if (!pose.shut) {
      for (final s in const [-1, 1]) {
        g.rc(s * 5.2 - 1.2, -3.8, 2.6, 1.6, 0xFFFBE09A);
        g.glow(s * 5.2, -3, 5.5, 0xFFFFAA50, .7);
      }
    }
  }

  @override
  void torso(Soft g, Pose pose) {
    for (var i = -8; i <= 8; i++) {
      g.ell(cx + i * 4.4, 99 + i.abs() * .9, 5.4, 7, i.isOdd ? 0xFF2C1A15 : 0xFF40241A);
      g.strokeP(0x80050409, .8, (k) {
        k.moveTo(cx + i * 4.4, 96);
        k.lineTo(cx + i * 4.4 + 1, 106);
      });
    }
    g.fillP(g.lin(cx - 30, 0, cx + 30, 0, [_iron[1], _iron[0], _iron[2]]), (k) {
      k.moveTo(cx - 33, _bar + 2);
      k.lineTo(cx - 32, 110);
      k.quadraticCurveTo(cx - 28, 100, cx - 14, 99);
      k.lineTo(cx + 14, 99);
      k.quadraticCurveTo(cx + 28, 100, cx + 32, 110);
      k.lineTo(cx + 33, _bar + 2);
    });
    for (var y = 108; y < _bar; y += 5) {
      for (var x = cx - 26 + y ~/ 5 % 2 * 3; x < cx + 28; x += 6) {
        g.strokeP(0x73050409, .8, (k) => k.arc(x, y, 3, .2, 2.9));
      }
    }
    for (final s in const [-1, 1]) {
      _pauld(g, s);
    }
  }

  @override
  void head(Soft g, Pose pose) {
    g.ell(0, 0, 13, 12.4, g.rad(-3, -2, 17, [0xFFD8AC94, 0xFF946050, 0xFF4A2E28]));
    g.fillP(g.lin(0, 0, 0, 42, [_b[0], _b[1], _b[2]]), (k) {
      k.moveTo(-13.6, -2);
      k.bezierCurveTo(-19, 10, -16, 28, -8, 36);
      k.quadraticCurveTo(0, 43, 8, 36);
      k.bezierCurveTo(16, 28, 19, 10, 13.6, -2);
      k.quadraticCurveTo(9, 3.6, 4.4, 5);
      k.lineTo(-4.4, 5);
      k.quadraticCurveTo(-9, 3.6, -13.6, -2);
    });
    for (var i = -6; i <= 6; i++) {
      g.strokeP(0x66050409, .8, (k) {
        k.moveTo(i * 2, 10);
        k.quadraticCurveTo(i * 2.8, 24, i * 1.5, 37 - i.abs() * 1.7);
      });
    }
    for (final s in const [-1, 1]) {
      for (var j = 0; j < 5; j++) {
        g.ell(s * 6.6, 17 + j * 4, 2.8, 2.6, j.isOdd ? _b[0] : _b[1]);
      }
      g.rc(s * 6.6 - 3.2, 35.5, 6.4, 2.8, 0xFF6C6C76);
      g.rc(s * 6.6 - 3.2, 35.5, 6.4, .9, 0xFFDFE7F0);
    }
    for (final s in const [-1, 1]) {
      g.fillP(g.lin(0, 3, 0, 14, [_b[0], _b[1]]), (k) {
        k.moveTo(0, 4.6);
        k.bezierCurveTo(s * 5, 3, s * 11, 6.4, s * 12.6, 15);
        k.bezierCurveTo(s * 9, 11.4, s * 4, 10, 0, 9);
      });
    }
    g.ell(0, 2.6, 4, 3.5, g.rad(-1, 1.6, 5, [0xFFB98470, 0xFF6E4438]));
    // the helm: dome, brow, cheek plates, nasal. the eyes are two points of light in the slit
    for (final s in const [-1, 1]) {
      g.fillP(g.lin(s * 6, 0, s * 15, 0, [_steel[1], _steel[2]]), (k) {
        k.moveTo(s * 7, -6);
        k.lineTo(s * 15, -6);
        k.lineTo(s * 15.4, 5);
        k.quadraticCurveTo(s * 13, 10, s * 9.4, 9);
        k.lineTo(s * 8.4, 0);
      });
    }
    g.rc(-13, -5.4, 26, 5.6, 0xEB050409);
    g.ell(0, -6.5, 15, 13, g.lin(-15, 0, 15, 0, [_steel[0], _steel[1], _steel[2]]), pi, 0);
    g.rc(-15.2, -8.2, 30.4, 3.6, 0xFF754026);
    g.rc(-15.2, -8.2, 30.4, 1.2, 0xFFF0BB62);
    for (var x = -12; x <= 12; x += 6) {
      g.ell(x, -6.4, 1.1, 1.1, 0xFFC4C4C8);
    }
    g.rc(-2, -8, 4, 10.6, g.lin(-2, 0, 2, 0, [0xFF96969E, 0xFF2B2533]));
    g.rc(-1, -19.4, 2, 12, 0xFF383040);
    g.rc(-1, -19.4, .8, 12, 0xFFC4C4C8);
    for (final s in const [-1, 1]) {
      g.fillP(g.lin(s * 12, 0, s * 25, 0, [0xFF4A4A52, 0xFF16131E]), (k) {
        k.moveTo(s * 13.4, -11);
        k.bezierCurveTo(s * 22, -10, s * 27, -15, s * 26, -25);
        k.bezierCurveTo(s * 23, -19, s * 19, -17, s * 12.6, -17);
      });
      g.rc(s * 13 - 1.8, -18, 3.6, 7.4, 0xFF6C6C76);
    }
    if (!pose.shut) {
      for (final s in const [-1, 1]) {
        g.rc(s * 5.2 - 1, -3.6, 2.2, 1.3, 0xFFF0BB62);
        g.glow(s * 5.2, -3, 4.5, 0xFFFFAA50, .55);
      }
    }
    if (pose.foam) {
      for (final (x, y, r) in [(-5, 8, 2.2), (-1, 7.2, 2.4), (4, 7.8, 2.2)]) {
        g.ell(x, y, r, r * .75, 0xFFFBE09A);
      }
    }
  }
}

/// The other kind of dwarf.
class _Berserker extends _Regular {
  _Berserker(double cx) : super(cx: cx, hy: 86, ny: 99, sw: 32, sy: 102, mouth: (0, 9), armW: 12.5, hand: 5.6, sleeve: (0xFF946050, 0xFF4A2E28), cuff: 0xFF40241A, glove: (0xFF946050, 0xFF4A2E28), cup: _horn, cupS: 1.05, rest: 18);
  static const _b = [0xFFB8431F, 0xFF5C1C18, 0xFF1C1210];
  static const _sk = [0xFFD8AC94, 0xFF946050, 0xFF4A2E28];
  @override
  void sparkH(Soft g, Pose pose) {
    if (!pose.shut) {
      for (final s in const [-1, 1]) {
        g.rc(s * 5.2 - .4, -3.2, 1.5, 1.1, 0xFFDFE7F0);
      }
    }
  }

  @override
  void torso(Soft g, Pose pose) {
    g.fillP(g.lin(cx - 32, 0, cx + 32, 0, [_sk[2], _sk[1], _sk[2]]), (k) {
      k.moveTo(cx - 33, _bar + 2);
      k.lineTo(cx - 32, 108);
      k.quadraticCurveTo(cx - 29, 98, cx - 14, 98);
      k.lineTo(cx + 14, 98);
      k.quadraticCurveTo(cx + 29, 98, cx + 32, 108);
      k.lineTo(cx + 33, _bar + 2);
    });
    g.ell(cx - 24, 105, 11.5, 9.5, g.rad(cx - 27, 101, 14, [_sk[0], _sk[1], _sk[2]]));
    g.strokeP(0xFF1A2740, 1.3, (k) {
      k.moveTo(cx - 32, 102);
      k.quadraticCurveTo(cx - 25, 98, cx - 17, 104);
      k.moveTo(cx - 30, 107);
      k.quadraticCurveTo(cx - 24, 104, cx - 18, 109);
    });
    g.strokeP(0xCC5C1C18, 1, (k) {
      k.moveTo(cx - 29, 110);
      k.lineTo(cx - 21, 114);
    });
    for (var i = 0; i <= 9; i++) {
      final x = cx + 4 + i * 3.4, y = 99 + i * 1.5;
      g.ell(x, y, 6, 7.4, i.isOdd ? 0xFF2C1A15 : 0xFF40241A);
      g.strokeP(0x80050409, .8, (k) {
        k.moveTo(x - 1, y - 4);
        k.lineTo(x + 1, y + 6);
      });
    }
    g.strokeP(0xFF16131E, 3.4, (k) {
      k.moveTo(cx - 20, 99);
      k.lineTo(cx + 12, _bar);
    });
    for (final t in const [.25, .5, .75]) {
      g.ell(cx - 20 + 32 * t, 99 + 25 * t, 1.3, 1.3, 0xFF96969E);
    }
  }

  @override
  void head(Soft g, Pose pose) {
    g.fillP(g.lin(0, -30, 0, -6, [0xFFE0692A, 0xFF8A2A1C]), (k) {
      k.moveTo(-4.4, -8);
      k.lineTo(-5.4, -19);
      k.lineTo(-2.6, -15.6);
      k.lineTo(-1.6, -25);
      k.lineTo(.6, -17);
      k.lineTo(2.6, -23.4);
      k.lineTo(3.6, -15);
      k.lineTo(6, -18.6);
      k.lineTo(4.6, -8);
    });
    g.ell(0, 0, 13, 12.6, g.rad(-2, -1, 17, [_sk[0], _sk[1], _sk[2]]));
    for (final s in const [-1, 1]) {
      g.ell(s * 13, 1, 2.8, 3.8, _sk[1]);
      g.strokeP(0xFF96969E, 1.2, (k) => k.arc(s * 13.6, 6.6, 2, 0, 7));
    }
    for (var i = 0; i < 26; i++) {
      g.rc(-11 + hash(i, 1) * 22, -11 + hash(i, 2) * 7, 1, 1, 0x59281412);
    }
    g.strokeP(0xFF1A2740, 1.4, (k) {
      k.moveTo(-10.4, -6.6);
      k.lineTo(-7, 1);
      k.lineTo(-10, 5);
      k.moveTo(-6.4, -8.4);
      k.lineTo(-4.6, -5.6);
    });
    _socket(g, 5.2, -2.8, 1.05, pose, 0xFFD8AC94);
    if (!pose.shut) {
      g.ell(5.2, -2.5, 1.9, 1.1, 0xFFAEBFD4);
    }
    _scowl(g, 5.2, -6, 1, _b[2], 2.6);
    g.strokeP(0xD9C89682, 1.1, (k) {
      k.moveTo(3, -10.4);
      k.lineTo(7.4, 3);
    });
    g.fillP(g.lin(0, 0, 0, 42, [_b[0], _b[1], _b[2]]), (k) {
      k.moveTo(-13.6, -2);
      k.bezierCurveTo(-19, 8, -17, 22, -11, 39);
      k.lineTo(-3, 22);
      k.lineTo(0, 27);
      k.lineTo(3, 22);
      k.lineTo(11, 39);
      k.bezierCurveTo(17, 22, 19, 8, 13.6, -2);
      k.quadraticCurveTo(9, 3.6, 4.4, 5);
      k.lineTo(-4.4, 5);
      k.quadraticCurveTo(-9, 3.6, -13.6, -2);
    });
    for (var i = -6; i <= 6; i++) {
      if (i != 0) {
        g.strokeP(0x66050409, .8, (k) {
          k.moveTo(i * 2, 9);
          k.quadraticCurveTo(i * 2.9, 20, i * 1.9, 36 - (7 - i.abs()) * 2);
        });
      }
    }
    for (final s in const [-1, 1]) {
      g.rc(s * 9 - 2.8, 30, 5.6, 2.4, 0xFF6C6C76);
      g.fillP(g.lin(0, 3, 0, 15, [_b[0], _b[1]]), (k) {
        k.moveTo(0, 4.6);
        k.bezierCurveTo(s * 5, 3, s * 11, 6.4, s * 12.6, 16);
        k.bezierCurveTo(s * 9, 11.4, s * 4, 10, 0, 9);
      });
    }
    g.ell(0, 2.4, 4.2, 3.6, g.rad(-1, 1.4, 5, [0xFFD8AC94, 0xFF946050]));
    g.strokeP(0xCC5C1C18, 1, (k) {
      k.moveTo(-3, .6);
      k.lineTo(3.4, 3.4);
    });
    if (pose.foam) {
      for (final (x, y, r) in [(-5, 8, 2.2), (-1, 7.2, 2.4), (4, 7.8, 2.2)]) {
        g.ell(x, y, r, r * .75, 0xFFFBE09A);
      }
    }
  }
}

/// An elf who keeps the hood up indoors.
class _Ranger extends _Regular {
  _Ranger(double cx) : super(cx: cx, hy: 59, ny: 72, sw: 24, sy: 82, mouth: (0, 6.4), armW: 8.2, hand: 4.2, sleeve: (0xFF44584A, 0xFF0E0C14), cuff: 0xFF40241A, glove: (0xFF58301F, 0xFF1C1210), cup: _beaker, cupS: 1.05, rest: 15);
  static const _sk = [0xFFD8AC94, 0xFF946050, 0xFF4A2E28];
  static const _cl = [0xFF44584A, 0xFF1F2C24, 0xFF0E0C14];
  @override
  void sparkH(Soft g, Pose pose) {
    if (!pose.shut) {
      for (final s in const [-1, 1]) {
        g.rc(s * 3.8 - 1, -2, 2.1, 1.2, 0xFF8FE6C8);
        g.glow(s * 3.8, -1.5, 4.6, 0xFF8FE6C8, .7);
      }
    }
  }

  @override
  void torso(Soft g, Pose pose) {
    for (final (dx, dy) in [(17, 0), (21, 3), (25, 1)]) {
      g.strokeP(0xFF40241A, 1, (k) {
        k.moveTo(cx + dx - 6, 78);
        k.lineTo(cx + dx, 44 + dy);
      });
      g.fillP(0xFFAEBFD4, (k) {
        k.moveTo(cx + dx, 44 + dy);
        k.lineTo(cx + dx + 3, 51 + dy);
        k.lineTo(cx + dx - 1.4, 53 + dy);
      });
    }
    g.fillP(g.lin(cx - 26, 0, cx + 26, 0, [_cl[1], _cl[0], _cl[2]]), (k) {
      k.moveTo(cx - 27, _bar + 2);
      k.bezierCurveTo(cx - 28, 100, cx - 26, 84, cx - 9, 76);
      k.lineTo(cx + 9, 76);
      k.bezierCurveTo(cx + 26, 84, cx + 28, 100, cx + 27, _bar + 2);
    });
    for (final x in const [-18, -10, 9, 17]) {
      g.strokeP(0x6B050409, 1.1, (k) {
        k.moveTo(cx + x * .7, 86);
        k.quadraticCurveTo(cx + x * 1.1, 104, cx + x, _bar);
      });
    }
    for (var i = -5; i <= 5; i++) {
      g.ell(cx + i * 4, 80 + i.abs() * 1.5, 4.6, 5.4, i.isOdd ? 0xFF2B2533 : 0xFF383040);
      g.strokeP(0x80050409, .7, (k) {
        k.moveTo(cx + i * 4, 77 + i.abs() * 1.5);
        k.lineTo(cx + i * 4 + 1, 85 + i.abs() * 1.5);
      });
    }
    g.strokeP(0xFF2C1A15, 3, (k) {
      k.moveTo(cx + 17, 84);
      k.lineTo(cx - 12, _bar);
    });
    g.fillP(0xFF96969E, (k) {
      k.moveTo(cx, 95);
      k.lineTo(cx + 3.4, 99);
      k.lineTo(cx, 104);
      k.lineTo(cx - 3.4, 99);
    });
    for (final s in const [-1, 1]) {
      g.fillP(g.lin(0, 70, 0, _bar, [0xFFDFE7F0, 0xFF55709A]), (k) {
        k.moveTo(cx + s * 6, 68);
        k.bezierCurveTo(cx + s * 10, 84, cx + s * 7, 100, cx + s * 9.6, 118);
        k.lineTo(cx + s * 6, 118);
        k.bezierCurveTo(cx + s * 4.4, 100, cx + s * 6.6, 86, cx + s * 4, 70);
      });
    }
  }

  @override
  void head(Soft g, Pose pose) {
    g.fillP(g.lin(-14, 0, 14, 0, [_cl[1], _cl[0], _cl[2]]), (k) {
      k.moveTo(-13.6, 12);
      k.bezierCurveTo(-17, -4, -9, -18, 2.4, -19.6);
      k.bezierCurveTo(11, -17, 17, -4, 13.6, 12);
      k.quadraticCurveTo(0, 17, -13.6, 12);
    });
    g.fillP(0xFF07060B, (k) {
      k.moveTo(-9.6, 9);
      k.bezierCurveTo(-12, -3, -6, -13, 1, -14);
      k.bezierCurveTo(8, -13, 12, -3, 9.6, 9);
      k.quadraticCurveTo(0, 14, -9.6, 9);
    });
    g.fillP(g.rad(-1, 4, 13, [_sk[0], _sk[1], _sk[2]]), (k) {
      k.moveTo(-7.6, -2.4);
      k.bezierCurveTo(-7.8, 5, -3.4, 10.6, 0, 12);
      k.bezierCurveTo(3.4, 10.6, 7.8, 5, 7.6, -2.4);
      k.bezierCurveTo(7.6, -11, -7.6, -11, -7.6, -2.4);
    });
    for (final s in const [-1, 1]) {
      g.fillP(0x6B08050A, (k) {
        k.moveTo(s * 7.4, 0);
        k.lineTo(s * 3.4, 5.4);
        k.lineTo(s * 5.6, 9);
      });
    }
    g.strokeP(0xB23C1E1E, .8, (k) {
      k.moveTo(.4, -1);
      k.lineTo(1, 3.4);
      k.lineTo(-.8, 3.8);
    });
    _grim(g, 6.6, 2.4);
    g.strokeP(0x99D8AC94, .8, (k) {
      k.moveTo(-5.4, 2);
      k.lineTo(-3, 7.4);
    });
    g.rc(-10, -13, 20, 18, g.lin(0, -12, 0, 4.5, [0xF7050409, 0xDB050409, 0x00050409]));
    if (!pose.shut) {
      for (final s in const [-1, 1]) {
        g.rc(s * 3.8 - 1, -2, 2.1, 1.2, 0xFF8FE6C8);
        g.glow(s * 3.8, -1.5, 4.4, 0xFF8FE6C8, .6);
      }
    }
    g.strokeP(_cl[0], 1.2, (k) {
      k.moveTo(-10.6, 9.4);
      k.bezierCurveTo(-13, -3, -6.4, -14, 1, -15);
    });
    g.strokeP(0x80FFA050, 1, (k) {
      k.moveTo(10.6, 9.4);
      k.bezierCurveTo(13, -3, 8, -13, 1.4, -15);
    });
  }
}

/// And one in black plate, who has been a long way from home.
class _Knight extends _Regular {
  _Knight(double cx) : super(cx: cx, hy: 58, ny: 71, sw: 25, sy: 81, mouth: (0, 6.4), armW: 9.5, hand: 4.4, sleeve: (0xFF383040, 0xFF07060B), cuff: 0xFF55709A, glove: (0xFF4A4A52, 0xFF0E0C14), cup: _goblet, cupS: 1.08, rest: 15);
  static const _sk = [0xFFDFE7F0, 0xFFAEBFD4, 0xFF55709A];
  static const _ar = [0xFF55709A, 0xFF201B28, 0xFF07060B];
  void _pauld(Soft g, num s) {
    for (final (ox, oy, w, h) in [(20, 88, 13, 9), (21.5, 83, 11.5, 7), (22, 78.6, 9, 5)]) {
      g.fillP(g.lin(cx + s * (ox - w), oy - h, cx + s * (ox + w), oy + h, [_ar[0], _ar[1], _ar[2]]), (k) {
        k.moveTo(cx + s * (ox - w), oy + h * .6);
        k.quadraticCurveTo(cx + s * ox, oy - h * 1.5, cx + s * (ox + w), oy + h * .2);
        k.lineTo(cx + s * (ox + w + 3), oy + h);
        k.quadraticCurveTo(cx + s * ox, oy + h * .2, cx + s * (ox - w), oy + h * .6);
      });
    }
    g.fillP(g.lin(0, 62, 0, 78, [0xFF7E97B8, _ar[2]]), (k) {
      k.moveTo(cx + s * 20, 76);
      k.lineTo(cx + s * 29, 61);
      k.lineTo(cx + s * 27, 78);
    });
  }

  @override
  void shoulder(Soft g) => _pauld(g, side);
  @override
  void sparkT(Soft g, Pose pose) {
    g.ell(cx, 86, 2.4, 2.4, 0xFFB8431F);
    g.rc(cx - 1, 85, 1.2, 1.2, 0xFFF0BB62);
    g.glow(cx, 86, 6, 0xFFE0692A, .5);
  }

  @override
  void sparkH(Soft g, Pose pose) {
    if (!pose.shut) {
      for (final s in const [-1, 1]) {
        g.rc(s * 3.9 - .2, -1.6, 1.3, 1, 0xFFDFE7F0);
      }
    }
  }

  @override
  void torso(Soft g, Pose pose) {
    g.fillP(g.lin(cx - 20, 0, cx + 20, 0, [0xFF07060B, 0xFF201B28, 0xFF07060B]), (k) {
      k.moveTo(cx - 13, 46);
      k.bezierCurveTo(cx - 22, 70, cx - 20, 100, cx - 24, _bar + 2);
      k.lineTo(cx + 24, _bar + 2);
      k.bezierCurveTo(cx + 20, 100, cx + 22, 70, cx + 13, 46);
    });
    g.fillP(g.lin(cx - 22, 0, cx + 22, 0, [_ar[1], 0xFF383040, _ar[2]]), (k) {
      k.moveTo(cx - 23, _bar + 2);
      k.lineTo(cx - 22, 90);
      k.quadraticCurveTo(cx - 20, 80, cx - 8, 77);
      k.lineTo(cx + 8, 77);
      k.quadraticCurveTo(cx + 20, 80, cx + 22, 90);
      k.lineTo(cx + 23, _bar + 2);
    });
    g.strokeP(0x997E97B8, 1, (k) {
      k.moveTo(cx - 12, 84);
      k.quadraticCurveTo(cx, 96, cx + 12, 84);
      k.moveTo(cx, 92);
      k.lineTo(cx, _bar);
      k.moveTo(cx - 15, 104);
      k.quadraticCurveTo(cx, 112, cx + 15, 104);
    });
    for (final s in const [-1, 1]) {
      g.fillP(g.lin(0, 62, 0, 82, [0xFF383040, _ar[2]]), (k) {
        k.moveTo(cx + s * 3, 80);
        k.lineTo(cx + s * 6, 64);
        k.lineTo(cx + s * 10.6, 78);
      });
      g.strokeP(0xB27E97B8, .8, (k) {
        k.moveTo(cx + s * 6, 64);
        k.lineTo(cx + s * 10.6, 78);
      });
      _pauld(g, s);
    }
    g.ell(cx, 86, 2.4, 2.4, 0xFF8A2A1C);
    g.rc(cx - 1, 85, 1, 1, 0xFFE0692A);
  }

  @override
  void head(Soft g, Pose pose) {
    for (final s in const [-1, 1]) {
      g.fillP(g.lin(s * 7, 0, s * 18, 0, [_sk[1], _sk[2]]), (k) {
        k.moveTo(s * 7.4, -2);
        k.quadraticCurveTo(s * 14, -2.6, s * 18.6, -6.4);
        k.quadraticCurveTo(s * 13, 2, s * 7.8, 4.4);
      });
    }
    g.fillP(g.rad(-2, -2, 15, [_sk[0], _sk[1], _sk[2]]), (k) {
      k.moveTo(-8.4, -3);
      k.bezierCurveTo(-8.6, 5, -3.6, 11, 0, 13);
      k.bezierCurveTo(3.6, 11, 8.6, 5, 8.4, -3);
      k.bezierCurveTo(8.4, -13.5, -8.4, -13.5, -8.4, -3);
    });
    for (final s in const [-1, 1]) {
      g.fillP(0x80141832, (k) {
        k.moveTo(s * 8, -1);
        k.lineTo(s * 3.2, 5.6);
        k.lineTo(s * 5.8, 10);
      });
    }
    _socket(g, 3.9, -1.2, .95, pose, 0xFFDFE7F0);
    _scowl(g, 3.9, -3.9, .82, 0xFF07060B, 1.5);
    g.strokeP(0x9928325A, .8, (k) {
      k.moveTo(.4, -.6);
      k.lineTo(1, 3.6);
      k.lineTo(-.8, 4);
    });
    _grim(g, 6.8, 2.5);
    g.strokeP(0xCC8A2A1C, .9, (k) {
      k.moveTo(-6, -7);
      k.lineTo(-2.4, 3.4);
    });
    g.fillP(g.lin(-10, 0, 10, 0, [0xFF07060B, 0xFF2B2533, 0xFF07060B]), (k) {
      k.moveTo(-9.6, 0);
      k.bezierCurveTo(-11.4, -15.5, 11.4, -15.5, 9.6, 0);
      k.quadraticCurveTo(7, -7, 0, -5.4);
      k.quadraticCurveTo(-7, -7, -9.6, 0);
    });
    for (final s in const [-1, 1]) {
      g.fillP(g.lin(0, -8, 0, 46, [0xFF201B28, 0xFF07060B]), (k) {
        k.moveTo(s * 7.4, -8);
        k.bezierCurveTo(s * 12.4, -2, s * 9.4, 16, s * 13, 46);
        k.lineTo(s * 8, 46);
        k.bezierCurveTo(s * 6.8, 22, s * 9.4, 4, s * 6.4, -6);
      });
    }
    g.strokeP(0xFF4A4A52, 1.5, (k) {
      k.moveTo(-9.4, -6.4);
      k.quadraticCurveTo(0, -3.4, 9.4, -6.4);
    });
    g.fillP(0xFF6C6C76, (k) {
      k.moveTo(-1.5, -5.6);
      k.lineTo(0, -11.6);
      k.lineTo(1.5, -5.6);
    });
  }
}

/// The wizard, tired, with a pipe.
class _Greybeard extends _Regular {
  _Greybeard(double cx) : super(cx: cx, hy: 70, ny: 83, sw: 28, sy: 90, mouth: (0, 7), armW: 10.5, hand: 4.8, sleeve: (0xFF3A5078, 0xFF07060B), cuff: 0xFF1A2740, glove: (0xFFB98470, 0xFF6E4438), cup: _stein, rest: 14);
  static const _rb = [0xFF3A5078, 0xFF1A2740, 0xFF07060B];
  @override
  void sparkT(Soft g, Pose pose) {
    g.glow(cx - 32, 25, 17, 0xFF3AA890, .7);
    g.fillP(0xFF3AA890, (k) {
      k.moveTo(cx - 32, 17);
      k.lineTo(cx - 28, 25);
      k.lineTo(cx - 32, 32);
      k.lineTo(cx - 36, 25);
    });
    g.fillP(0xFF8FE6C8, (k) {
      k.moveTo(cx - 32, 17);
      k.lineTo(cx - 30, 25);
      k.lineTo(cx - 32, 32);
    });
  }

  @override
  void sparkH(Soft g, Pose pose) {
    if (!pose.shut) {
      for (final s in const [-1, 1]) {
        g.rc(s * 4.3 - .9, -2, 1.9, 1.1, 0xFFF0BB62);
        g.glow(s * 4.3, -1.6, 3.6, 0xFFF0BB62, .55);
      }
    }
    if (!pose.busy) {
      g.ell(15.4, 5.6, 2.6, 1.1, 0xFFE0692A);
      g.rc(14.6, 5, 1.4, .9, 0xFFFBE09A);
      g.glow(15.4, 5, 8, 0xFFFF8232, .8);
    }
  }

  @override
  void torso(Soft g, Pose pose) {
    g.strokeP(0xFF2C1A15, 3.2, (k) {
      k.moveTo(cx - 36, _bar);
      k.lineTo(cx - 32, 30);
    });
    g.strokeP(0xFF754026, 1, (k) {
      k.moveTo(cx - 36.7, _bar);
      k.lineTo(cx - 32.7, 30);
    });
    g.glow(cx - 32, 25, 15, 0xFF3AA890, .6);
    g.fillP(0xFF3AA890, (k) {
      k.moveTo(cx - 32, 17);
      k.lineTo(cx - 28, 25);
      k.lineTo(cx - 32, 32);
      k.lineTo(cx - 36, 25);
    });
    g.fillP(0xFF8FE6C8, (k) {
      k.moveTo(cx - 32, 17);
      k.lineTo(cx - 30, 25);
      k.lineTo(cx - 32, 32);
    });
    g.fillP(g.lin(cx - 30, 0, cx + 30, 0, [_rb[1], _rb[0], _rb[2]]), (k) {
      k.moveTo(cx - 31, _bar + 2);
      k.bezierCurveTo(cx - 32, 104, cx - 28, 90, cx - 11, 85);
      k.lineTo(cx + 11, 85);
      k.bezierCurveTo(cx + 28, 90, cx + 32, 104, cx + 31, _bar + 2);
    });
    g.fillP(g.lin(0, 84, 0, 108, [0xFF3A5078, 0xFF10182A]), (k) {
      k.moveTo(cx - 29, 100);
      k.quadraticCurveTo(cx - 25, 88, cx - 11, 84.4);
      k.lineTo(cx + 11, 84.4);
      k.quadraticCurveTo(cx + 25, 88, cx + 29, 100);
      for (var i = 7; i >= -7; i--) {
        k.lineTo(cx + i * 4, 104 + (i.isOdd ? 4.4 : 0) + (7 - i.abs()) * .6);
      }
    });
    for (final x in const [-20, -9, 8, 19]) {
      g.strokeP(0x6B050409, 1.1, (k) {
        k.moveTo(cx + x * .8, 92);
        k.quadraticCurveTo(cx + x * 1.1, 108, cx + x, _bar);
      });
    }
    g.rc(cx + 12, 92, 5, 5, 0xFF27395A);
    g.strokeP(0x99AEBFD4, .7, (k) {
      k.moveTo(cx + 12, 92);
      k.lineTo(cx + 17, 97);
      k.moveTo(cx + 17, 92);
      k.lineTo(cx + 12, 97);
    });
  }

  @override
  void head(Soft g, Pose pose) {
    g.ell(0, 0, 10.4, 11, g.rad(-2, 3, 15, [0xFFD8AC94, 0xFF946050, 0xFF4A2E28]));
    g.fillP(g.lin(0, 2, 0, 56, [0xFFC4C4C8, 0xFF96969E, 0xFF4A4A52, 0xFF201B28]), (k) {
      k.moveTo(-10.6, 0);
      k.bezierCurveTo(-15, 14, -13, 34, -7, 48);
      k.quadraticCurveTo(0, 58, 5, 48);
      k.bezierCurveTo(13, 34, 15, 14, 10.6, 0);
      k.quadraticCurveTo(7, 5, 3.4, 6);
      k.lineTo(-3.4, 6);
      k.quadraticCurveTo(-7, 5, -10.6, 0);
    });
    for (var i = -5; i <= 5; i++) {
      g.strokeP(0x61050409, .8, (k) {
        k.moveTo(i * 1.8, 12);
        k.bezierCurveTo(i * 2.8, 24, i * 1.2, 36, i * 1.5, 50 - i.abs() * 2.4);
      });
    }
    for (final s in const [-1, 1]) {
      g.fillP(0xFFC4C4C8, (k) {
        k.moveTo(0, 5);
        k.bezierCurveTo(s * 4, 3.4, s * 10, 6.5, s * 12.6, 14);
        k.bezierCurveTo(s * 8, 11, s * 4, 10, 0, 8.6);
      });
    }
    g.fillP(g.rad(0, 2, 7, [0xFFD8AC94, 0xFF946050]), (k) {
      k.moveTo(-1.6, -3);
      k.quadraticCurveTo(-3.6, 4, -2.8, 6);
      k.quadraticCurveTo(.6, 8.6, 3.2, 5.4);
      k.quadraticCurveTo(3.4, 2, 1.4, -3);
    });
    for (final s in const [-1, 1]) {
      for (final (x, y, r) in [(2.6, -5, 1.8), (5.2, -5.8, 2.1), (8, -5, 1.7)]) {
        g.ell(s * x, y, r, r * .8, 0xFF96969E);
      }
    }
    // brim shadow swallows the eyes; what is left are two warm points
    g.rc(-11, -9, 22, 13, g.lin(0, -8, 0, 3.6, [0xF5050409, 0xCC050409, 0x00050409]));
    if (!pose.shut) {
      for (final s in const [-1, 1]) {
        g.rc(s * 4.3 - .9, -2, 1.9, 1.1, 0xFFF0BB62);
        g.glow(s * 4.3, -1.6, 3.4, 0xFFF0BB62, .5);
      }
    }
    if (!pose.busy) {
      g.strokeP(0xFF1C1210, 1.6, (k) {
        k.moveTo(2.4, 8.6);
        k.quadraticCurveTo(9, 11, 14, 8.6);
      });
      g.fillP(0xFF40241A, (k) {
        k.moveTo(12.4, 5.4);
        k.lineTo(18.4, 5.4);
        k.lineTo(17.4, 11);
        k.lineTo(13.4, 11);
      });
      g.ell(15.4, 5.6, 2.6, 1.1, 0xFFE0692A);
      g.glow(15.4, 5, 7, 0xFFFF8232, .75);
    }
    if (pose.foam) {
      for (final (x, y, r) in [(-4, 7.4, 2), (0, 6.8, 2.2)]) {
        g.ell(x, y, r, r * .75, 0xFFFBE09A);
      }
    }
    // the hat: wide, patched, folded over on itself
    g.fillP(g.lin(-15, 0, 16, 0, [0xFF27395A, 0xFF3A5078, 0xFF10182A]), (k) {
      k.moveTo(-14, -8);
      k.bezierCurveTo(-10, -26, -5, -40, 4, -47);
      k.bezierCurveTo(11, -49, 19, -44, 23.4, -35);
      k.bezierCurveTo(17, -40, 12.4, -38, 11.4, -32.6);
      k.bezierCurveTo(11.4, -24, 12.6, -17, 14, -8);
    });
    g.strokeP(0x80050409, 1.1, (k) {
      k.moveTo(11.4, -32.6);
      k.quadraticCurveTo(5.4, -35, 3, -31);
      k.moveTo(-8, -22);
      k.quadraticCurveTo(-2, -24.6, 7, -21);
    });
    g.rc(-7, -19, 6, 6, 0xFF1A2740);
    g.strokeP(0x99AEBFD4, .7, (k) {
      k.moveTo(-7, -19);
      k.lineTo(-7, -13);
      k.lineTo(-1, -13);
      k.moveTo(-7, -16);
      k.lineTo(-5, -16);
    });
    g.rc(-14, -12.6, 28, 4.6, 0xFF1C1210);
    g.rc(-14, -12.6, 28, 1, 0xFF58301F);
    g.ell(0, -6.6, 31, 6.4, g.lin(-31, 0, 31, 0, [0xFF10182A, 0xFF27395A, 0xFF07060B]));
    g.ell(0, -7.8, 30.4, 4.4, g.lin(-31, 0, 31, 0, [0xFF1A2740, 0xFF3A5078, 0xFF10182A]), pi, 0);
    g.ell(0, -5.6, 17, 2.8, 0xB2050409);
    for (final x in const [-27, 22]) {
      g.fillP(0xFF07060B, (k) {
        k.moveTo(x, -4.4);
        k.lineTo(x + 3, -1);
        k.lineTo(x + 5.4, -4.6);
      });
    }
  }
}

/// Hobbits: one hooded, one older and missing an eye.
class _Burglar extends _Regular {
  _Burglar(double cx, {this.patch = false})
    : _cl = patch ? const [0xFF5C1C18, 0xFF3A1414, 0xFF0E0C14] : const [0xFF58301F, 0xFF2C1A15, 0xFF0E0C14],
      super(
        cx: cx,
        hy: 98,
        ny: 110,
        sw: 20,
        sy: 114,
        mouth: (0, 6.6),
        armW: 8.4,
        hand: 4.2,
        sleeve: patch ? (0xFF5C1C18, 0xFF0E0C14) : (0xFF58301F, 0xFF0E0C14),
        cuff: 0xFF1C1210,
        glove: (0xFF946050, 0xFF4A2E28),
        cup: patch ? _tin : _clay,
        cupS: patch ? 1.12 : 1.06,
        rest: 16,
        hearth: patch ? .03 : 1,
        lit: patch ? .12 : 1,
        backlit: patch,
        side: patch ? 1 : -1,
      );
  static const _sk = [0xFFD8AC94, 0xFF946050, 0xFF4A2E28];
  final bool patch;
  final List<int> _cl;
  @override
  void sparkH(Soft g, Pose pose) {
    if (pose.shut) return;
    if (patch) {
      g.rc(4.2, -1.7, 1.6, 1.2, 0xFFFBE09A);
      g.glow(4.8, -1.2, 3.4, 0xFFFFC878, .6);
    } else {
      for (final s in const [-1, 1]) {
        g.rc(s * 4.5 - .9, -1.6, 2, 1.1, 0xFFF0BB62);
        g.glow(s * 4.5, -1.2, 3.2, 0xFFF0BB62, .45);
      }
    }
  }

  @override
  void torso(Soft g, Pose pose) {
    g.fillP(g.lin(cx - 22, 0, cx + 22, 0, [_cl[1], _cl[0], _cl[2]]), (k) {
      k.moveTo(cx - 23, _bar + 2);
      k.bezierCurveTo(cx - 24, 118, cx - 20, 111, cx - 8, 109);
      k.lineTo(cx + 8, 109);
      k.bezierCurveTo(cx + 20, 111, cx + 24, 118, cx + 23, _bar + 2);
    });
    if (patch) {
      for (var i = -4; i <= 4; i++) {
        g.ell(cx + i * 3.6, 110.5 + i.abs() * .5, 4, 4.4, i.isOdd ? 0xFF8A2A1C : 0xFF5C1C18);
      }
      g.strokeP(0x80050409, .8, (k) {
        k.moveTo(cx - 13, 112);
        k.quadraticCurveTo(cx, 117, cx + 13, 112);
      });
    } else {
      g.strokeP(0x73050409, 1, (k) {
        k.moveTo(cx - 10, 114);
        k.lineTo(cx - 12, _bar);
        k.moveTo(cx + 10, 114);
        k.lineTo(cx + 12, _bar);
      });
      g.ell(cx, 113, 2.2, 2.2, 0xFF96969E);
    }
  }

  @override
  void head(Soft g, Pose pose) {
    if (!patch) {
      g.fillP(g.lin(-16, 0, 16, 0, [_cl[1], _cl[0], _cl[2]]), (k) {
        k.moveTo(-15, 12);
        k.bezierCurveTo(-19, -4, -11, -18, 1, -19);
        k.bezierCurveTo(12, -18, 19, -4, 15, 12);
        k.quadraticCurveTo(0, 17, -15, 12);
      });
    } else {
      for (final s in const [-1, 1]) {
        for (final (x, y, r) in [(10.4, -3, 4), (11.6, 2, 3.4), (8.6, -7.4, 3.2)]) {
          g.ell(s * x, y, r, r, 0xFF6C6C76);
        }
      }
    }
    for (final s in const [-1, 1]) {
      g.fillP(_sk[1], (k) {
        k.moveTo(s * 10, -2);
        k.quadraticCurveTo(s * 15.4, -5, s * 13.8, 3);
        k.quadraticCurveTo(s * 12, 4.6, s * 10.4, 3);
      });
    }
    g.ell(0, .6, 11.4, 11, g.rad(-2, 2, 15.5, [_sk[0], _sk[1], _sk[2]]));
    _socket(g, 4.5, -1.2, 1.05, pose, 0xFFF0BB62);
    _scowl(g, 4.5, -4.4, .95, patch ? 0xFF6C6C76 : 0xFF2C1A15, 2);
    g.ell(0, 3, 2.4, 2, 0xFF946050);
    _grim(g, 7.2, 3);
    for (var i = 0; i < 22; i++) {
      g.rc(-7 + hash(i, 5) * 14, 4.6 + hash(i, 6) * 5.6, .9, .9, 0x731C1210);
    }
    if (patch) {
      g.ell(-4.5, -1.2, 3.8, 3.2, 0xFF07060B);
      g.strokeP(0xFF07060B, 1.2, (k) {
        k.moveTo(-12, -6.4);
        k.lineTo(11, 1);
      });
      g.strokeP(0x99D8AC94, .9, (k) {
        k.moveTo(3, -9.6);
        k.lineTo(6.6, 3.4);
      });
      g.ell(-2, -8.6, 5, 2, 0x4CD8AC94);
    } else {
      for (final (x, y, r) in [(-5.4, -7.6, 3.4), (-1, -9, 3.6), (4, -8.4, 3.4), (7.6, -6, 2.6)]) {
        g.ell(x, y, r, r, 0xFF2C1A15);
      }
      g.rc(-12, -13, 24, 16, g.lin(0, -12, 0, 2.6, [0xF2050409, 0xB2050409, 0x00050409]));
      if (!pose.shut) {
        for (final s in const [-1, 1]) {
          g.rc(s * 4.5 - .9, -1.6, 2, 1.1, 0xFFF0BB62);
        }
      }
      g.strokeP(_cl[0], 1.2, (k) {
        k.moveTo(-12, 9.6);
        k.bezierCurveTo(-15, -3, -8, -14.6, 1, -15.4);
      });
    }
  }
}

final _crew = <_Regular>[_Ironhelm(40), _Ranger(102), _Burglar(166), _Greybeard(230), _Berserker(294), _Knight(358), _Burglar(422, patch: true)];
const guests = 7, _order = [1, 5, 3, 0, 4, 2, 6];

/// Where guest [i] sits on the page, and his cup when it stands on the bar.
double seat(int i) => _crew[i].cx;
double _stand(int i) => _crew[i].cx + _crew[i].side * _crew[i].rest;

// ---------------------------------------------------------------- light

const _ambient = 0xFF423C62;
final _lamps = <(num, num, num, int, double, bool)>[for (final x in _candles) (x, _bar - 6, 104, 0xFFFFBA6E, 1, false), (_hx + 52, _bar - 12, 215, 0xFFFF8030, .8, true), (166, 58, 130, 0xFF6088FF, .42, false)];

const _piece = 160;

/// One guest or his arm on a page of its own, from [_left] on, lit.
ui.Image _litUp(int i, Pose p, {required bool arm, required bool glows}) {
  final g0 = _crew[i], left = _left(i), box = Rect.fromLTWH(left, 0, _piece * 1.0, _h * 1.0);
  final raw = Soft.layer(_piece, _h, (g) {
    g
      ..glows = glows
      ..c.translate(-left, 0);
    arm ? g0.arm(g, p) : g0.body(g, p);
  });
  final done = Soft.layer(_piece, _h, (g) {
    g.show(raw);
    g.c
      ..save()
      ..translate(-left, 0);
    g.shine(
      box,
      _ambient,
      [
        for (final (x, y, r, color, a, hearth) in _lamps)
          if ((x - g0.cx).abs() <= r + 80) (x, y, r, color, a * (hearth ? g0.hearth : g0.lit)),
      ],
      half: .46,
      // What comes back from the bar.
      more: (g) => g.c.drawRect(
        box,
        Paint()
          ..shader = g.lin(0, _bar - 46, 0, _bar + 4, [0x00FFA054, Soft.thin(0xFFFFA054, g0.backlit ? .02 : .3)])
          ..blendMode = BlendMode.plus,
      ),
    );
    g.c.restore();
    // The fire is on the edges that face the hearth, the moon on the others.
    final warm = .22 + .78 * pow(g0.cx / _w, 1.3);
    if (g0.backlit) {
      g
        ..rim(raw, -1.3, .3, 0xFFFFC46E)
        ..rim(raw, 1.3, .3, 0xFFFFAA50)
        ..rim(raw, 0, 1.5, 0xF2FFE096);
    } else {
      g.rim(raw, -2.3, .7, Soft.thin(0xFFFF9640, .95 * warm));
      if (!arm) g.rim(raw, 2, .9, Soft.thin(0xFF82AAF0, .8 * (1 - warm * .6)));
    }
    if (arm) return;
    g
      ..glows = glows
      ..c.translate(-left, 0);
    g0.spark(g, p);
  });
  raw.dispose();
  return done;
}

/// How far guest [i] reaches over the bar with his head back, and where his picture begins.
int tavernHead(int i) => const [70, 90, 52, 110, 70, 86, 46][i];
double seatLeft(int i) => _left(i);
double _left(int i) => max(0, _crew[i].cx - 80).floorToDouble();

/// A dark cloud in the shape of [layer].
ui.Image _shadow(ui.Image layer, double soft) => Soft.layer(
  _piece,
  _h,
  (g) => g.c.drawImage(
    layer,
    Offset.zero,
    Paint()
      ..colorFilter = const ColorFilter.mode(Color(0xFF07040C), BlendMode.srcIn)
      ..imageFilter = ui.ImageFilter.blur(sigmaX: soft, sigmaY: soft, tileMode: TileMode.decal),
  ),
);

/// All that is painted once: the room, and the guests while they wait or are done. It is there as long as a bar is.
class Tavern {
  Tavern._();
  static Tavern? _now;
  int _users = 0;
  final _kept = <String, ui.Image>{};

  static Tavern enter() {
    final t = _now ??= Tavern._();
    t._users++;
    return t;
  }

  void leave() {
    if (--_users > 0) return;
    if (_now == this) _now = null;
    for (final i in _kept.values) {
      i.dispose();
    }
    _kept.clear();
  }

  ui.Image _keep(String key, ui.Image Function() make) => _kept[key] ??= make();
  ui.Image _wall(String key, void Function(Soft g) draw) => _keep(
    key,
    () => Soft.layer(_w + _more * 2, _h + _up, (g) {
      g.c.translate(_more * 1.0, _up * 1.0);
      draw(g);
    }),
  );

  static void _haze(Soft g) {
    final rnd = mulberry(5);
    for (var i = 0; i < 12; i++) {
      final x = rnd() * _w, y = 34 + rnd() * 62, w = 55 + rnd() * 85, h = 9 + rnd() * 8;
      g.c
        ..save()
        ..translate(x, y)
        ..scale(1, h / w);
      g.glow(0, 0, w, 0xFF968CA0, .09);
      g.c.restore();
    }
    g.rc(-_more, -_up, _w + _more * 2, _h + _up, g.rad(_w * .5, 84, 360, [0x00040307, 0x00040307, 0x9E040307], [0, .47, 1]));
  }

  void _guest(Soft g, int i, Pose p, {required bool arm, bool shade = true}) {
    final kind = '$i${arm ? 'a' : 'b'}${shade ? '' : '-'}', x = _left(i), still = p.key.isNotEmpty;
    final body = still ? _keep('$kind${p.key}${!arm && p.shut ? 'z' : ''}', () => _litUp(i, p, arm: arm, glows: shade)) : _litUp(i, p, arm: arm, glows: shade);
    if (!shade) {
      // Alone he throws no shadow.
    } else if (!arm) {
      g.show(_keep('${kind}s', () => _shadow(body, 7)), x - 9, 4, .7);
    } else if (still) {
      g.show(_keep('$kind${p.key}s', () => _shadow(body, 2.5)), x - 3, 3, .6);
    } else {
      // A blur in every frame would cost too much, and nobody misses it on an arm that moves.
      g.c.drawImage(body, Offset(x - 3, 3), Paint()..colorFilter = const ColorFilter.mode(Color(0x9907040C), BlendMode.srcIn));
    }
    g.show(body, x);
    if (!still) body.dispose();
  }

  /// Guest [i] alone with his cup, for the rail without a room.
  void one(Soft g, int i, Pose p) {
    for (final arm in const [false, true]) {
      _guest(g, i, p, arm: arm, shade: false);
    }
  }

  /// The whole room at [time]. [heat] is how high the fire burns, and it takes the candles with it.
  void paint(Soft g, List<Pose> all, double time, {double heat = 1}) {
    g.show(_wall('room', _room), -_more, -_up);
    final f = _fire(g, time, heat);
    for (final i in _order) {
      _guest(g, i, all[i], arm: false);
    }
    g.show(_wall('counter', _counter), -_more, -_up);
    for (final i in _order) {
      _guest(g, i, all[i], arm: true);
    }
    // What a cup does to the bar when it comes down.
    var thud = 9.0;
    for (final (i, p) in all.indexed) {
      if (p.hit < 0) continue;
      thud = min(thud, p.hit);
      if (p.hit >= .36) continue;
      final k = p.hit / .36;
      for (final d in const [-1, 1]) {
        g.ell(_stand(i) + d * (8 + k * 13), _bar + 2.6 - k * 2.6, 2 + k * 5, 1 + k * 1.6, Soft.thin(0xFFD8AC94, .44 * (1 - k)));
      }
    }
    g.show(
      _wall('candles', (g) {
        for (final x in _candles) {
          _candle(g, x);
        }
      }),
      -_more,
      -_up,
    );
    // The candles duck.
    final duck = (1 - .62 * exp(-thud * 4.5)) * heat;
    for (final x in _candles) {
      if (duck > .25) _flame(g, x, _bar - 5.4, (.95 + .22 * vnoise(time * 6 + x, 1)) * duck);
      g.glow(x, _bar - 10, 36, 0xFF783C14, (.22 + .1 * vnoise(time * 6 + x, 1)) * duck, add: true);
    }
    g.glow(_hx + 52, 104, 120, 0xFF82320C, .16 * f, add: true);
    final wizard = _crew[3];
    if (!all[3].busy) {
      for (var j = 0; j < 6; j++) {
        final ph = (time * .22 + j / 6) % 1;
        g.glow(wizard.cx + 17 + sin(ph * 5 + j) * 4 + ph * 7, wizard.hy + 3 - ph * 48, (3 + ph * 8) * 1.7, 0xFFAAAABE, .24 * (1 - ph));
      }
    }
    g.show(_wall('haze', _haze), -_more, -_up);
    for (var i = 0; i < 40; i++) {
      final x = 140 + hash(i, 11) * 130 + sin(time * .3 + i) * 5, y = 40 + (hash(i, 12) * 76 - time * (1 + hash(i, 13) * 2)) % 76;
      g.rc(x, y, 1, 1, Soft.thin(0xFFAABEF0, .1 + hash(i, 14) * .3));
    }
  }
}

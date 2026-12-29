// The castle of Keep and the raccoon who tries to get in, from Pixel Worlds, Copyright (c) 2026 Justin Finkelman, MIT
// licence. A page of 180 by 96 pixels, no smooth edges anywhere. All numbers are those of the original.
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../kit.dart';
import 'paint.dart';

/// The page, the ground and the water in the moat. [_side] more of the land is there at each side, for wide places.
const keepWide = 180, keepHigh = 96, keepMost = keepWide + _side * 2, _side = 90;
const _gw = keepWide, _gh = keepHigh, _gy = 78, _water = 80, _ox = -10;

// ---------------------------------------------------------------- colours

/// The colours of the day, or of the night: the same land by moonlight, in our violet.
class _Look {
  _Look(this.dark, FxColors p)
      : roof = (dark ? p.deep : p.accent).toARGB32(),
        roofL = (dark ? p.shade : p.deep).toARGB32(),
        roofD = p.line.toARGB32();
  final bool dark;
  final int roof, roofL, roofD;

  static const _blue = Color(0xFF6E48DB);
  int _dim(int c, double hue, double by) => dark ? between(turned(c, _blue, by: hue), 0xFF120C2A, by) : c;

  /// The land, what is built, and those who move.
  int land(int c) => _dim(c, .3, .5);
  int far(int c) => _dim(c, .55, .56);
  int wall(int c) => _dim(c, .45, .3);
  int board(int c) => _dim(c, .14, .26);
  int skin(int c) => _dim(c, .15, .1);
  late final sky = dark ? const [0xFF110B26, 0xFF1A1240, 0xFF2A1C62, 0xFF45307F, 0xFF74509E] : const [0xFF58A4E0, 0xFF7DBCEA, 0xFFA4D3F1, 0xFFCDE6F3, 0xFFF3E7CB];
  late final cloud = dark ? 0xFF4B3A86 : 0xFFFFFFFF, cloudS = dark ? 0xFF32265F : 0xFFD6E6F4;

  late final wood = board(0xFFB07A42), woodL = board(0xFFCF9A5C), woodD = board(0xFF7D5228), gwood = board(0xFF8A5A2C), gwoodL = board(0xFFA87240), gwoodD = board(0xFF5E3B1A);
  late final rope = skin(0xFFE6D3A3), iron = wall(0xFF3B3F47), ironL = wall(0xFF6B717C);
  static const ink = 0xFF2A2620, gate = 0xFF2B2530, gold = 0xFFF2C230, goldD = 0xFFC9961A, white = 0xFFFFFFFF, glow = 0xFFF7D46A, glowD = 0xFFD9A53C;
  static const fire = [0xFFFFF2A8, 0xFFFFB52E, 0xFFF0641E, 0xFF7A3A2A], smoke = 0xFF8D8A90, smokeD = 0xFF5E5B63;
  late final stone = _Block([wall(0xFFA3A9B3), wall(0xFF989EA8), wall(0xFFADB3BD)], wall(0xFFD0D5DC), wall(0xFF737984));
  late final keep = _Block([wall(0xFF8C92A0), wall(0xFF848A98), wall(0xFF949AA8)], wall(0xFFB4BAC6), wall(0xFF646A78));
  late final pit = wall(0xFF4F3421), pitD = wall(0xFF3F2919), water = wall(0xFF3F86D6), waterD = wall(0xFF2F6CB8), waterL = skin(0xFFA6D4FF), dust = skin(0xFFE9DCC0);

  late final raccoon = Sprite(_raccoon, _fur), raccoonB = Sprite([..._raccoon.take(7), '...d.d...d.d..', '..d...d.d...d.'], _fur);
  late final sleepy = Sprite(_raccoon, {..._fur, 'e': _fur['d']!}), sleepyB = Sprite(raccoonB.rows, {..._fur, 'e': _fur['d']!});
  late final _fur = {'g': skin(0xFF787D87), 'd': skin(0xFF3A3D45), 'l': skin(0xFFE4E7EA), 'k': 0xFF15161A, 't': skin(0xFF4A4D55), 'e': dark ? 0xFFFFE9A0 : 0xFF15161A};
  late final chest = Sprite(const ['.wwwwwwww.', 'wyyyyyyyyw', 'wwwwwwwwww', 'yyyykkyyyy', 'wwwwkkwwww', 'wwwwwwwwww', 'dwwwwwwwwd'], {'w': skin(0xFFA5642A), 'y': gold, 'k': 0xFF3A2A12, 'd': skin(0xFF6E3F18)});
  late final knight = Sprite(const ['..r..', '.sss.', '.sks.', '.sss.', 'bbbbb', 'bbbbb', '.s.s.', '.s.s.'], {'s': skin(0xFFCFD4DC), 'k': 0xFF22252B, 'r': roofL, 'b': roof});
  late final _scales = {
    'G': skin(0xFF4FB06C), 'g': skin(0xFF37895A), 'b': skin(0xFFF0DF95), 'W': skin(0xFF2A6E45), 'm': skin(0xFF93DCB4), 'M': skin(0xFF62BA92), //
    'D': skin(0xFFF3EAD0), 'h': skin(0xFFF3EAD0), 'e': 0xFFFFE14A, 'n': 0xFF1D3A28, 't': white, 'r': 0xFF8E2F28, 's': skin(0xFF2A6E45),
  };
  late final dragon = [for (final wing in _dragons) Sprite(wing, _scales)], dragonShut = [for (final wing in _dragons) Sprite(wing, {..._scales, 'e': _scales['G']!})];

  late final ui.Image back = _behind(), front = _land();
  late final bush = _bush();
  void dispose() {
    back.dispose();
    front.dispose();
  }

  // Single pixels, all of one colour in one call.
  ui.Image _dots(void Function(void Function(int x, int y, int color) set) fill) {
    final all = <int, List<double>>{};
    fill((x, y, color) {
      if (x >= -_side && y >= 0 && x < _gw + _side && y < _gh) (all[color] ??= []).addAll([x + _side + .5, y + .5]);
    });
    return Soft.layer(_gw + _side * 2, _gh, (g) {
      for (final e in all.entries) {
        g.c.drawRawPoints(
            ui.PointMode.points,
            Float32List.fromList(e.value),
            Paint()
              ..color = Color(e.key)
              ..strokeWidth = 1
              ..strokeCap = StrokeCap.square
              ..isAntiAlias = false);
      }
    });
  }

  static const _b4 = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5];

  ui.Image _behind() => _dots((set) {
        final dots = <(int, int), int>{};
        for (var y = 0; y < _gh; y++) {
          for (var x = -_side; x < _gw + _side; x++) {
            final b = (_b4[(y & 3) * 4 + (x & 3)] + .5) / 16;
            dots[(x, y)] = sky[(y / (_gy - 1) * 4 + .5 + (b - .5) * .5).floor().clamp(0, 4)];
          }
        }
        if (dark) {
          for (var i = 0; i < 90; i++) {
            final q = hash(i, 3);
            dots[((hash(i, 1) * (_gw + _side * 2)).floor() - _side, (hash(i, 2) * 50).floor())] = q < .16 ? 0xFFFFFFFF : (q < .5 ? 0xFFB9A6F2 : 0xFF6A55AE);
          }
        }
        // The sun, or the moon with its seas.
        for (var y = -8; y <= 8; y++) {
          for (var x = -8; x <= 8; x++) {
            final d = sqrt(x * x + y * y);
            if (d < 5.5) {
              final sea = dark && ((x + 2) * (x + 2) + (y + 1) * (y + 1) < 4 || (x - 2) * (x - 2) + (y - 2) * (y - 2) < 3 || x == 1 && y == -3);
              dots[(148 + x, 15 + y)] = dark ? (sea ? 0xFFD2C6EE : 0xFFF6F0FF) : 0xFFFFF6C9;
            } else if (d < 7.6 && (x + y).isOdd) {
              dots[(148 + x, 15 + y)] = dark ? 0xFF8E78CE : 0xFFFDF0C0;
            }
          }
        }
        dots.forEach((at, color) => set(at.$1, at.$2, color));
      });

  ui.Image _land() => _dots((put) {
        final dots = <(int, int), int>{}, die = mulberry(11);
        void set(int x, int y, int color) => dots[(x, y)] = color;
        const peaks = [(-72, 45), (-28, 37), (18, 43), (56, 36), (96, 46), (131, 33), (168, 44), (206, 37), (246, 43)];
        final snowL = wall(0xFFE9EEF8), snowD = wall(0xFFB4BFDA), rockL = far(0xFF93AACB), rockD = far(0xFF7F97BA);
        for (var x = -_side; x < _gw + _side; x++) {
          var top = 99.0, peak = peaks.first;
          for (final p in peaks) {
            final t = p.$2 + (x - p.$1).abs() * .72;
            if (t < top) (top, peak) = (t, p);
          }
          for (var y = (top + (die() < .3 ? 1 : 0)).round(); y < _gy; y++) {
            final snow = y < peak.$2 + 5 + (x * 7) % 3, shade = x > peak.$1 + (y - peak.$2) * .25;
            set(x, y, snow ? (shade ? snowD : snowL) : (shade ? rockD : rockL));
          }
        }
        final h1L = land(0xFFA3D488), h1 = land(0xFF8CC474), h2L = land(0xFF86C96C), h2 = land(0xFF72B85C);
        for (var x = -_side; x < _gw + _side; x++) {
          final a = (64 + 4 * sin(x * .045 + .6) + 2.5 * sin(x * .11 + 2) - 11 * exp(-pow((x - 166) / 17, 2))).round();
          for (var y = a; y < _gy; y++) {
            set(x, y, y == a ? h1L : h1);
          }
          final b = (71 + 3 * sin(x * .06 + 3.5) + 2 * sin(x * .13)).round();
          for (var y = b; y < _gy; y++) {
            set(x, y, y == b ? h2L : h2);
          }
        }
        final grass = [land(0xFF8FD465), land(0xFF62B04C), land(0xFF4F9A40)], soil = [land(0xFF77502F), land(0xFFA0714C), land(0xFF8D6040), land(0xFF7A5236)];
        for (var y = _gy; y < _gh; y++) {
          for (var x = -_side; x < _gw + _side; x++) {
            final n = die(), d = y - _gy;
            var c = d == 0 ? grass[0] : (d == 1 ? grass[1] : (d == 2 && n < .45 ? grass[2] : (n < .12 ? soil[0] : (n < .2 ? soil[1] : soil[2]))));
            if (d > 11 && (x + y).isOdd && n < .7) c = soil[3];
            set(x, y, c);
          }
        }
        final leaf = [land(0xFF63B85C), land(0xFF429A4A), land(0xFF2F7A3C)], trunk = [land(0xFF7A5230), land(0xFF5E3D22)];
        for (final (cx, r) in const [(8, 7), (21, 5), (-14, 5), (-27, 8), (-44, 6), (-66, 7), (-79, 5), (196, 6), (212, 8), (229, 5), (247, 7), (262, 6)]) {
          final by = _gy - 1, cy = by - 3 - r;
          for (var y = 0; y < 7; y++) {
            set(cx - 1, by - y, trunk[0]);
            set(cx, by - y, trunk[1]);
          }
          for (var y = -r; y <= r; y++) {
            for (var x = -r; x <= r; x++) {
              if (x * x + y * y > r * r + 1) continue;
              final light = (x + 2) * (x + 2) + (y + 2) * (y + 2) < (r - 2.5) * (r - 2.5);
              set(cx + x, cy + y, light ? leaf[0] : (y > r * .35 ? leaf[2] : leaf[1]));
            }
          }
        }
        for (var k = 0; k < 52; k++) {
          final x = (die() * (_gw + _side * 2)).floor() - _side, c = [0xFFF6E562, 0xFFF08AA0, 0xFFFFFFFF, 0xFF8FD465][(die() * 4).floor()];
          if (x <= 30 || x >= 150) set(x, _gy - 1, land(c));
        }
        dots.forEach((at, color) => put(at.$1, at.$2, color));
      });

  // The raccoon's bush stands in front of him.
  List<(Rect, Paint)> _bush() {
    final leaf = [land(0xFF63B85C), land(0xFF429A4A), land(0xFF2F7A3C)], out = <(Rect, Paint)>[];
    for (var y = 58; y < _gy; y++) {
      int? now;
      var from = 0;
      for (var x = 146; x <= 184; x++) {
        int? color;
        for (final (bx, by, r) in const [(160, 73, 6.0), (167, 70, 7.5), (174, 73, 5.5), (155, 75, 4.0)]) {
          if ((x - bx) * (x - bx) + (y - by) * (y - by) > r * r) continue;
          final lit = pow(x - bx + r * .35, 2) + pow(y - by + r * .35, 2) < r * r * .3025;
          color = lit ? leaf[0] : (color == leaf[0] ? color : (y > 73 ? leaf[2] : leaf[1]));
        }
        if (color == now) continue;
        if (now != null) out.add((Rect.fromLTRB(from * 1.0, y * 1.0, x * 1.0, y + 1.0), Paint()..color = Color(now)..isAntiAlias = false));
        (now, from) = (color, x);
      }
    }
    return out;
  }
}

class _Block {
  const _Block(this.base, this.light, this.dark);
  final List<int> base;
  final int light, dark;
}

const _raccoon = [
  '.d...d........', //
  '.ggggg........',
  'ldeded....gtgt',
  'kllggggggggtgt',
  '.lggggggggggt.',
  '..gggggggggg..',
  '..ggllllgggg..',
  '..d..d..d..d..',
  '..d..d..d..d..',
];
const _ask = Mark(['.kk.', 'k..k', '...k', '..k.', '..k.', '....', '..k.']), _bang = Mark(['.kk.', '.kk.', '.kk.', '.kk.', '....', '.kk.', '....']);

class Mark {
  const Mark(this.rows);
  final List<String> rows;
}

/// The dragon in runs of pixels, then shaded from below, and once more with his wing down.
final _dragons = () {
  const source = [
    [(3, 'W')], //
    [(2, 'WWW'), (26, 'h'), (30, 'h')],
    [(2, 'WmWW'), (26, 'h'), (30, 'h')],
    [(2, 'WmmWW'), (25, 'GGGGGGG')],
    [(2, 'WmmmWWW'), (24, 'GGGGGGGGGG')],
    [(2, 'WmmmmmWWW'), (24, 'GGeGGGGGGGGn')],
    [(2, 'WmmmmmmmWWW'), (24, 'GGGGGGGGGGGG')],
    [(2, 'WmmmWmmmmmmWW'), (23, 'GGGGGGtGtGtGt')],
    [(2, 'WmmmWmmmmmmmWW'), (22, 'GGGGGGrrrrrr')],
    [(2, 'WMmmWmmmWmmmmWW'), (21, 'GGGGGGGGGGGGG')],
    [(2, 'WMmmWmmmWmmmmmW'), (20, 'sGGGGbbGGGGG')],
    [(3, 'WMmWMmmWmmmmmW'), (19, 'sGGGGbbb')],
    [(3, 'WW.WMmmWmmmmWW'), (18, 'sGGGGbbb')],
    [(6, 'WWMmWMmmWW'), (16, 'sGGGGGGbbb')],
    [(7, 'W.WW.WW'), (14, 'sGGGGGGGGbbbb')],
    [(13, 'sGGGGGGGGGbbbb')],
    [(12, 'GGGGGGGGGGGbbbb')],
    [(11, 'GGGGGGGGGGGGbbbb')],
    [(10, 'GGGGGGGGGGGGGbbb')],
    [(9, 'GGGGGGGGGGGGGGbbG')],
    [(5, 'GGGGGGGGGGGGGGGGGGbGG')],
    [(2, 'GGGGGGG'), (10, 'GGGGGGG'), (19, 'GGGGG')],
    [(0, 'GGGGG'), (10, 'DDGGDD'), (19, 'DDGDD')],
    [(0, 'sGG')],
    [(0, 'ss')],
  ];
  const wide = 36;
  final up = [
    for (final runs in source)
      () {
        final row = List.filled(wide, '.');
        for (final (x, s) in runs) {
          for (var i = 0; i < s.length; i++) {
            row[x + i] = s[i];
          }
        }
        return row;
      }(),
  ];
  for (var r = 0; r < up.length - 1; r++) {
    for (var c = 0; c < wide; c++) {
      if (up[r][c] == 'G' && up[r + 1][c] == '.') up[r][c] = 'g';
    }
  }
  final down = [
    for (final (r, row) in up.indexed) r > 12 ? row : [for (final (c, ch) in row.indexed) c >= 16 ? ch : (r < 6 ? '.' : up[(r - 6) * 2][c])],
  ];
  return [for (final w in [up, down]) [for (final row in w) row.join()]];
}();

// ---------------------------------------------------------------- the hundred pieces

enum _Kind { stake, rope, post, board, log, beam, stone, kstone, kcap, tcap, gate, window, slit, roof, pole, pit, water }

class _Piece {
  _Piece(this.kind, int x, this.y, this.w, this.h, this.layer, this.v, {this.gate = false, this.flag = 0}) : x = x + _ox;
  final _Kind kind;
  final int x, y, w, h, layer, v, flag;
  final bool gate;
  bool on = false;
  double t0 = -9;
  bool get dug => kind == _Kind.pit || kind == _Kind.water;

  /// Flags and water move for ever.
  bool get alive => kind == _Kind.pole || kind == _Kind.water;
}

/// How many pieces each stage has: a fence, a palisade, a wall with its moat, a castle.
final keepEnds = _plan().$2;
(List<_Piece>, List<int>) _plan() {
  final all = <_Piece>[], ends = [0];
  void add(_Kind k, int x, int y, int w, int h, int layer, {bool gate = false, int flag = 0}) => all.add(_Piece(k, x, y, w, h, layer, all.length % 3, gate: gate, flag: flag));
  for (final x in const [72, 106, 79, 99]) {
    add(_Kind.stake, x, 71, 2, 7, 1);
  }
  add(_Kind.rope, 74, 73, 5, 1, 1);
  add(_Kind.rope, 101, 73, 5, 1, 1);
  add(_Kind.rope, 81, 73, 18, 1, 1);
  add(_Kind.post, 114, 70, 1, 8, 1);
  add(_Kind.board, 111, 65, 7, 5, 1);
  ends.add(all.length);
  for (var k = 0; k < 8; k++) {
    for (final i in [k, 15 - k]) {
      add(_Kind.log, 58 + i * 4, 50, 4, 28, 2, gate: i >= 6 && i <= 9);
    }
  }
  add(_Kind.beam, 58, 60, 64, 2, 2);
  ends.add(all.length);
  for (var r = 0; r < 5; r++) {
    for (var x = r.isOdd ? 52 : 58; x < 122; x += 12) {
      final x1 = max(58, x), x2 = min(122, x + 12);
      add(_Kind.stone, x1, 72 - r * 6, x2 - x1, 6, 3);
    }
  }
  for (final x in const [58, 70, 82, 94, 106, 116]) {
    add(_Kind.stone, x, 44, 6, 4, 4);
  }
  add(_Kind.gate, 83, 59, 14, 19, 3);
  add(_Kind.pit, 36, _gy, 14, 9, 6);
  add(_Kind.pit, 130, _gy, 16, 9, 6);
  add(_Kind.water, 36, _water, 14, 7, 6);
  add(_Kind.water, 130, _water, 16, 7, 6);
  ends.add(all.length);
  for (var r = 0; r < 3; r++) {
    for (final x in const [76, 90]) {
      add(_Kind.kstone, x, 42 - r * 6, 14, 6, 0);
    }
  }
  add(_Kind.kcap, 75, 26, 30, 4, 0);
  add(_Kind.window, 87, 33, 6, 8, 0);
  for (var r = 0; r < 8; r++) {
    for (final x in const [52, 116]) {
      add(_Kind.stone, x, 72 - r * 6, 12, 6, 5);
    }
  }
  for (final (k, y, h) in const [(_Kind.tcap, 26, 4), (_Kind.roof, 17, 9)]) {
    for (final x in const [51, 115]) {
      add(k, x, y, 14, h, 5);
    }
  }
  add(_Kind.slit, 57, 40, 2, 6, 5);
  add(_Kind.slit, 121, 40, 2, 6, 5);
  add(_Kind.pole, 58, 9, 1, 8, 5, flag: 5);
  add(_Kind.pole, 122, 9, 1, 8, 5, flag: 5);
  add(_Kind.pole, 90, 12, 1, 14, 0, flag: 8);
  ends.add(all.length);
  return (all, ends);
}

// ---------------------------------------------------------------- the story

class _Bit {
  _Bit(this.x, this.y, this.vx, this.vy, this.g, this.most, this.color, this.fire);
  double x, y, vx, vy, life = 0;
  final double g, most;
  final int color, fire;
}

enum DragonIs { away, arriving, perched, leaving }

/// What just happened in the raccoon's life, for the line under the picture.
enum Tale { ladder, taken, moat, home, burnt }

/// The land, what stands on it and who walks about. [want] says how many pieces it should have, [dragonWanted] whether
/// the dragon comes, [step] moves everything on, [paint] draws it.
class KeepWorld {
  KeepWorld({required this.say, required this.bump});
  final void Function(Tale tale, double seconds) say;

  /// Something heavy landed.
  final void Function(double by) bump;
  final _pieces = _plan().$1;
  late final _layers = [for (var l = 0; l < 7; l++) [for (final p in _pieces) if (p.layer == l) p]];
  late final _moat = _pieces.firstWhere((p) => p.kind == _Kind.pit && p.x > 100);
  static const _drop = .2, _homeX = 160.0, _ry = _gy - 9.0, _perch = Offset(62, 4);

  double t = 0, _built = 0, _lastKey = -9, _duck = -9, _celebrate = -1;
  int want = 0, on = 0, stage = 0;
  bool dragonWanted = false, watched = false, _tried = true;
  final _falling = <_Piece>[], _bits = <_Bit>[];
  bool chestTaken = false;
  double _chestT = -9;

  // The raccoon.
  double _x = _homeX, _y = _ry, _dist = 0, _peek = .4, _bubbleT = 0, _blink = 0, _next = 2, _dt = 0, _smoke = 0;
  bool _flip = false, _walks = false, _out = false, _behind = false, _carries = false, _swims = false, _burns = false, _mayFlee = false, _ladder = false;
  Mark _bubble = _ask;
  Iterator<void>? _act;

  double _knightX = 60, _knightT = -9, _knightHold = 0;
  int _knightWay = 1;

  var dragon = DragonIs.away;
  double _dx = -40, _dy = -30, _dt0 = 0, _dsx = 0, _dsy = 0, _fire = 0, _dBlink = 0, _dNext = 3, _fireAcc = 0, _smokeAcc = 0;

  /// How much of the dragon is there, for the last part of the meter.
  double dragonPart = 0;

  bool _arrow = false;
  double _stuck = 0, _ax = 0, _ay = 0, _avx = 0, _avy = 0;

  double get built => _built;
  int get _tier => dragon == DragonIs.perched ? 5 : [4, 3, 2, 1].firstWhere((k) => on >= keepEnds[k], orElse: () => 0);

  /// Nothing happens now or soon.
  bool get rests => _act == null && _tried && _falling.isEmpty && _bits.isEmpty && on == want && !_arrow && _smoke <= 0 && _fire <= 0 && t - _lastKey > 2.5 && dragon != DragonIs.arriving && dragon != DragonIs.leaving && t > _restT;
  double _restT = 0;

  /// A key was pressed. [tries]: the raccoon comes when it gets quiet.
  void typed({required int pieces, required bool dragon, required bool tries}) {
    want = pieces;
    dragonWanted = dragon;
    _lastKey = t;
    _tried = !tries;
    if (chestTaken) {
      chestTaken = false;
      _chestT = t;
    }
    if (_act != null && _mayFlee) _act = _flee().iterator;
  }

  /// It is locked: he has to go, and gold rains.
  void sealed() {
    _tried = true;
    if (_act != null) _act = _flee().iterator;
    _celebrate = t;
    _restT = t + 2.4;
  }

  /// Everything at its end at once.
  void settle() {
    on = want;
    _built = want.toDouble();
    for (final (i, p) in _pieces.indexed) {
      p
        ..on = i < on
        ..t0 = t - 9;
    }
    _falling.clear();
    _bits.clear();
    _act = null;
    _tried = true;
    _out = _walks = _carries = _burns = _swims = _behind = _ladder = _flip = _arrow = chestTaken = false;
    _stuck = _smoke = _fire = 0;
    _celebrate = -1;
    _peek = watched ? 1 : .4;
    _x = _homeX;
    _y = _ry;
    dragon = dragonWanted ? DragonIs.perched : DragonIs.away;
    _dx = _perch.dx;
    _dy = _perch.dy;
    dragonPart = dragonWanted ? 1 : 0;
    stage = _tier;
    _knightT = t - 9;
  }

  // ---------------------------------------------------------------- bits

  void _bit(double x, double y, double vx, double vy, double g, double most, int color, [int fire = 0]) {
    if (_bits.length < 500) _bits.add(_Bit(x, y, vx, vy, g, most, color, fire));
  }

  // Colours of bits are known by a number, because they can change with the theme.
  static const _dust = 0, _gold = 1, _white = 2, _drops = 3, _grey = 4, _black = 5, _chip = 6;

  void _puff(double x, double y, double w) {
    for (var k = 0; k < 3; k++) {
      _bit(x + rnd(w), y, rnd(-10, 10), -5 - rnd(12), 70, .3 + rnd(.2), _dust);
    }
  }

  void _debris(_Piece p) {
    for (var k = 0; k < 5; k++) {
      _bit(p.x + rnd(p.w * 1.0), p.y + rnd(p.h * 1.0), rnd(-30, 30), -25 - rnd(45), 230, .45 + rnd(.35), _chip + p.kind.index * 3 + k % 3);
    }
  }

  void _splash(double x, double y) {
    for (var k = 0; k < 22; k++) {
      _bit(x + rnd(-5, 5), y, rnd(-27, 27), -30 - rnd(50), 200, .45 + rnd(.4), k.isOdd ? _drops : _white);
    }
  }

  // ---------------------------------------------------------------- the raccoon

  Iterable<void> _wait(double d) sync* {
    for (var s = 0.0; s < d; s += _dt) {
      yield null;
    }
  }

  Iterable<void> _over(double d, void Function(double u) f) sync* {
    for (var s = 0.0; s < d;) {
      yield null;
      s += _dt;
      f(min(1, s / d));
    }
  }

  Iterable<void> _walk(double x, [double speed = 50]) sync* {
    final from = _x;
    _flip = x > from;
    _walks = true;
    yield* _over((x - from).abs() / speed, (u) {
      final now = lerp(from, x, u);
      _dist += (now - _x).abs();
      _x = now;
    });
    _walks = false;
  }

  void _says(Mark m, double d) {
    _bubble = m;
    _bubbleT = d;
  }

  Iterable<void> _goHome(double speed) sync* {
    yield* _walk(_homeX, speed);
    _out = _carries = _burns = _flip = false;
  }

  Iterable<void> _flee() sync* {
    _mayFlee = _ladder = _behind = _swims = false;
    _says(_bang, .45);
    yield* _wait(.12);
    if (_y < _ry) yield* _over(.18, (u) => _y = lerp(_y, _ry, u));
    _y = _ry;
    yield* _goHome(120);
  }

  Iterable<void> _attempt() sync* {
    final t0 = t, tier = _tier;
    _out = _mayFlee = true;
    _flip = false;
    _y = _ry;
    if (tier == 5) {
      yield* _walk(140, 40);
      _mayFlee = false;
      yield* _wait(.2);
      _says(_ask, .5);
      yield* _wait(.35);
      _fire = .8;
      yield* _wait(.45);
      _says(_bang, .45);
      _burns = true;
      yield* _wait(.3);
      say(Tale.burnt, 0);
      yield* _goHome(125);
      _smoke = 1.8;
    } else if (tier == 4) {
      yield* _walk(141);
      _mayFlee = false;
      _says(_ask, .7);
      yield* _wait(.65);
      const tx = 138, ty = 77, ft = .36, g = 170;
      _ax = _knightX + 4;
      _ay = 42;
      _avx = (tx - _ax) / ft;
      _avy = (ty - _ay - .5 * g * ft * ft) / ft;
      _arrow = true;
      _stuck = 0;
      _knightHold = 1.2;
      yield* _wait(ft);
      _says(_bang, .5);
      yield* _over(.22, (u) => _y = _ry - 6 * sin(pi * u));
      _y = _ry;
      say(Tale.home, 0);
      yield* _goHome(115);
    } else if (_moat.on) {
      yield* _walk(138);
      _mayFlee = false;
      yield* _wait(.35);
      yield* _over(.42, (u) {
        _x = lerp(138, 121, u);
        _y = _ry - 9 * sin(pi * u) + max(0, u - .5) * 8;
      });
      _splash(128, _water * 1.0);
      bump(60);
      _swims = true;
      _says(_bang, .5);
      say(Tale.moat, 0);
      yield* _over(.9, (u) {
        _y = _water - 3.0 + sin(u * 12).round();
        _flip = u > .45;
      });
      _swims = false;
      yield* _over(.36, (u) {
        _x = lerp(121, 138, u);
        _y = lerp(_water - 3, _ry, u) - 4 * sin(pi * u);
      });
      _y = _ry;
      yield* _over(.5, (u) {
        _x = 138.0 + ((u * 12).floor() & 1);
        if (rnd(1) < .5) _bit(_x + rnd(14), _y + 2, rnd(-25, 25), -20 - rnd(20), 200, .35, _drops);
      });
      yield* _goHome(34);
    } else if (tier == 2) {
      yield* _walk(113);
      _mayFlee = false;
      _ladder = true;
      yield* _wait(.25);
      _walks = true;
      yield* _over(.75, (u) {
        _y = lerp(_ry, 40, u);
        _dist += .3;
      });
      yield* _over(.2, (u) => _x = lerp(113, 102, u));
      _behind = true;
      _walks = false;
      yield* _wait(.6);
      chestTaken = _carries = _flip = true;
      _behind = false;
      say(Tale.ladder, t - t0);
      yield* _over(.2, (u) => _x = lerp(102, 113, u));
      _walks = true;
      yield* _over(.75, (u) {
        _y = lerp(40, _ry, u);
        _dist += .3;
      });
      _y = _ry;
      yield* _goHome(50);
      _ladder = false;
    } else {
      final hops = tier >= 1;
      Iterable<void> hop(double a, double b) => _over(.42, (u) {
            _x = lerp(a, b, u);
            _y = _ry - 8 * sin(pi * u);
          });
      yield* _walk(hops ? 102 : 87);
      if (hops) yield* hop(102, 87);
      _y = _ry;
      _mayFlee = false;
      yield* _wait(.25);
      chestTaken = _carries = _flip = true;
      say(Tale.taken, t - t0);
      yield* _wait(.15);
      if (hops) yield* hop(87, 102);
      _y = _ry;
      yield* _goHome(50);
    }
  }

  // ---------------------------------------------------------------- time

  void step(double dt) {
    t += dt;
    _dt = dt;
    final diff = want - _built;
    if (diff != 0) {
      final rate = max(34, diff.abs() / .55);
      _built += diff.sign * min(diff.abs(), rate * dt);
    }
    final to = diff >= 0 ? (_built + 1e-6).floor() : (_built - 1e-6).ceil();
    while (on < to) {
      _falling.add(_pieces[on++]
        ..on = true
        ..t0 = t);
    }
    while (on > to) {
      _debris(_pieces[--on]..on = false);
    }
    _falling.removeWhere((p) {
      if (!p.on) return true;
      if (t - p.t0 < _drop) return false;
      if (!p.dug) {
        _puff(p.x * 1.0, p.y + p.h - 1.0, p.w * 1.0);
        bump(16);
      }
      return true;
    });

    _flyDragon(dt);
    final tier = _tier;
    if (tier != stage) {
      if (tier > stage) {
        _celebrate = t + (tier == 5 ? 0 : _drop);
        _duck = t;
      }
      if (tier >= 4 && stage < 4) {
        _knightT = t + _drop;
        _knightX = 60;
      }
      stage = tier;
    }
    if (_celebrate >= 0 && t >= _celebrate) {
      _celebrate = -1;
      bump(120);
      for (var k = 0; k < 14; k++) {
        _bit(46 + rnd(68), 40 + rnd(30), rnd(-15, 15), -30 - rnd(30), 60, .5 + rnd(.4), k.isOdd ? _gold : _white);
      }
    }

    if (_act != null) {
      if (!_act!.moveNext()) {
        _act = null;
        _tried = true;
        _restT = t + 2;
      }
    } else if (!_tried && on == want && _falling.isEmpty && dragon != DragonIs.arriving && dragon != DragonIs.leaving && t - _lastKey > 1.3 && !(dragonWanted && dragon != DragonIs.perched)) {
      _act = _attempt().iterator;
    }
    _peek += ((t - _duck < .6 ? 0 : (watched ? 1 : .4)) - _peek) * (1 - exp(-dt * 9));
    _bubbleT -= dt;
    _next -= dt;
    _blink -= dt;
    if (_next <= 0) {
      _blink = .12;
      _next = 1.6 + rnd(3);
    }
    if (_burns) {
      for (var k = 0; k < 2; k++) {
        _bit(_x + (_flip ? 1 : 12), _y + 1, rnd(-7, 7), -18 - rnd(16), 0, .3 + rnd(.2), 0, 1);
      }
    }
    if (_smoke > 0) {
      _smoke -= dt;
      for (_smokeAcc += 22 * dt; _smokeAcc >= 1; _smokeAcc--) {
        _bit(160 + rnd(12), 66, rnd(-3, 3), -9 - rnd(9), 0, .9 + rnd(.7), rnd(1) < .5 ? _grey : _black);
      }
    }
    if (stage >= 4) {
      if (_knightHold > 0) {
        _knightHold -= dt;
        _knightWay = 1;
      } else {
        _knightX += _knightWay * 5 * dt;
        if (_knightX > 101) _knightWay = -1;
        if (_knightX < 52) _knightWay = 1;
      }
    }
    if (_arrow) {
      _avy += 170 * dt;
      _ax += _avx * dt;
      _ay += _avy * dt;
      if (_ay >= 77) {
        _arrow = false;
        _stuck = 5;
        _ay = 77;
        _puff(_ax, 77, 2);
      }
    } else if (_stuck > 0) {
      _stuck -= dt;
    }
    for (final b in _bits) {
      b
        ..life += dt
        ..vy += b.g * dt
        ..x += b.vx * dt
        ..y += b.vy * dt;
    }
    _bits.removeWhere((b) => b.life > b.most);
  }

  void _flyDragon(double dt) {
    _dt0 += dt;
    final there = dragonWanted && on == _pieces.length && _falling.isEmpty;
    if (dragon == DragonIs.away && there) {
      dragon = DragonIs.arriving;
      _dt0 = 0;
      _dsx = -70;
      _dsy = -34;
    } else if ((dragon == DragonIs.perched || dragon == DragonIs.arriving) && !dragonWanted) {
      dragon = DragonIs.leaving;
      _dt0 = 0;
      _dsx = _dx;
      _dsy = _dy;
    }
    switch (dragon) {
      case DragonIs.away:
        dragonPart = 0;
      case DragonIs.arriving:
        final u = min(1.0, _dt0 / 1.1), e = out(u);
        _dx = lerp(_dsx, _perch.dx, e);
        _dy = lerp(_dsy, _perch.dy, e) - 14 * sin(pi * u);
        dragonPart = u;
        if (u < 1) return;
        dragon = DragonIs.perched;
        bump(190);
        _duck = t;
        for (var k = 0; k < 4; k++) {
          _puff(66 + k * 7, 26, 6);
        }
      case DragonIs.leaving:
        final u = min(1.0, _dt0 / .9);
        _dx = lerp(_dsx, 270, u * u);
        _dy = lerp(_dsy, -40, u) - 6 * sin(pi * u);
        dragonPart = 1 - u;
        if (u >= 1) dragon = DragonIs.away;
      case DragonIs.perched:
        _dx = _perch.dx;
        _dy = _perch.dy;
        dragonPart = 1;
        _dNext -= dt;
        _dBlink -= dt;
        if (_dNext <= 0) {
          _dBlink = .14;
          _dNext = 2 + rnd(3);
          _bit(_dx + 35, _dy + 4, 3, -7, 0, .9, _grey);
        }
        if (_fire <= 0) return;
        _fire -= dt;
        final mx = _dx + 34, my = _dy + 8, to = Offset(_x + 5 - mx, _y + 4 - my), way = to.direction;
        for (_fireAcc += 260 * dt; _fireAcc >= 1; _fireAcc--) {
          final v = Offset.fromDirection(way + rnd(-.1, .1), 135 + rnd(45));
          _bit(mx, my, v.dx, v.dy, 0, .42 + rnd(.22), 0, 2);
        }
    }
  }

  // ---------------------------------------------------------------- the picture

  final _looks = <(bool, FxColors), _Look>{};
  final _walls = <int, ui.Image>{};
  Object? _wallsOf;

  void dispose() {
    for (final l in _looks.values) {
      l.dispose();
    }
    _forget();
  }

  void _forget() {
    for (final i in _walls.values) {
      i.dispose();
    }
    _walls.clear();
  }

  static final _paint = Paint()..isAntiAlias = false;
  static void _rc(Canvas c, num x, num y, num w, num h, int color) => c.drawRect(Rect.fromLTWH(x.floorToDouble(), y.floorToDouble(), w.floorToDouble(), h.floorToDouble()), _paint..color = Color(color));

  void _block(Canvas c, int x, int y, int w, int h, int v, _Block s) {
    _rc(c, x, y, w, h, s.base[v]);
    _rc(c, x, y, w, 1, s.light);
    _rc(c, x, y + h - 1, w, 1, s.dark);
    _rc(c, x + w - 1, y, 1, h, s.dark);
    if (w > 5) _rc(c, x + 2 + v * 2, y + 2, 1, 1, s.dark);
  }

  void _draw(Canvas c, _Piece p, _Look k) {
    if (!p.on) return;
    final u = clamp01((t - p.t0) / _drop), x = p.x, w = p.w, h = p.h, y = p.y + (p.dug ? 0 : -(28 * (1 - u * u)).round());
    switch (p.kind) {
      case _Kind.stake:
        _rc(c, x, y, w, h, k.wood);
        _rc(c, x, y, 1, h, k.woodL);
      case _Kind.rope:
        _rc(c, x, y, w, 1, k.rope);
      case _Kind.post:
        _rc(c, x, y, w, h, k.woodD);
      case _Kind.board:
        _rc(c, x, y, w, h, k.woodL);
        _rc(c, x, y + h - 1, w, 1, k.wood);
        for (final (dx, dy) in const [(1, 1), (2, 1), (4, 1), (5, 1), (1, 3), (3, 3), (4, 3)]) {
          _rc(c, x + dx, y + dy, 1, 1, _Look.ink);
        }
      case _Kind.log:
        final (a, l, d) = p.gate ? (k.gwood, k.gwoodL, k.gwoodD) : (k.wood, k.woodL, k.woodD);
        _rc(c, x + 1, y, w - 2, 2, a);
        _rc(c, x + 1, y, 1, 1, l);
        _rc(c, x, y + 2, w, h - 2, a);
        _rc(c, x, y + 2, 1, h - 2, l);
        _rc(c, x + w - 1, y + 2, 1, h - 2, d);
        if (p.gate) {
          _rc(c, x, y + 14, w, 1, k.iron);
          _rc(c, x, y + 22, w, 1, k.iron);
        }
      case _Kind.beam:
        _rc(c, x, y, w, h, k.woodD);
        for (var i = x + 2; i < x + w; i += 8) {
          _rc(c, i, y, 1, 1, k.woodL);
        }
      case _Kind.stone:
        _block(c, x, y, w, h, p.v, k.stone);
      case _Kind.kstone:
        _block(c, x, y, w, h, p.v, k.keep);
      case _Kind.kcap || _Kind.tcap:
        final s = p.kind == _Kind.kcap ? k.keep : k.stone;
        _rc(c, x, y + 2, w, 2, s.base[0]);
        _rc(c, x, y + 3, w, 1, s.dark);
        for (var i = 0; i < w; i += p.kind == _Kind.kcap ? 6 : 5) {
          _rc(c, x + i, y, 4, 2, s.base[2]);
          _rc(c, x + i, y, 4, 1, s.light);
        }
      case _Kind.gate:
        _rc(c, x + 2, y, w - 4, 1, _Look.gate);
        _rc(c, x + 1, y + 1, w - 2, 1, _Look.gate);
        _rc(c, x, y + 2, w, h - 2, _Look.gate);
        for (var i = x + 2; i < x + w - 1; i += 3) {
          _rc(c, i, y + 2, 1, h - 2, k.ironL);
        }
        for (var j = y + 5; j < y + h; j += 5) {
          _rc(c, x + 1, j, w - 2, 1, k.ironL);
        }
      case _Kind.window:
        _rc(c, x + 1, y, w - 2, 1, _Look.glow);
        _rc(c, x, y + 1, w, h - 1, _Look.glow);
        _rc(c, x, y + h - 2, w, 2, _Look.glowD);
        _rc(c, x + 2, y, 1, h, _Look.gate);
        _rc(c, x, y + 4, w, 1, _Look.gate);
      case _Kind.slit:
        _rc(c, x, y, w, h, k.dark ? _Look.glowD : _Look.gate);
      case _Kind.roof:
        for (var r = 0; r < h; r++) {
          final half = max(1, ((r + 1) * w / 2 / h).round()), m = x + w ~/ 2;
          _rc(c, m - half, y + r, half * 2, 1, k.roof);
          _rc(c, m - half, y + r, 1, 1, k.roofL);
          _rc(c, m + half - 1, y + r, 1, 1, k.roofD);
        }
      case _Kind.pole:
        final banner = p.flag == 8;
        // The dragon sits on this one.
        if (banner && dragon == DragonIs.perched) return;
        _rc(c, x, y, 1, h, k.dark ? k.ironL : _Look.ink);
        for (var i = 0; i < p.flag; i++) {
          final yy = y + (u >= 1 ? (sin(t * 6 - i * .9) * .9).round() : 0), tail = i > p.flag - 3;
          _rc(c, x + 1 + i, yy, 1, banner ? 4 : 3, banner ? (tail ? k.roofD : k.roofL) : (tail ? _Look.goldD : _Look.gold));
        }
        if (banner) _rc(c, x + 3, y + 1, 1, 1, _Look.gold);
      case _Kind.pit:
        final hh = (h * u).round();
        _rc(c, x, y, w, hh, k.pit);
        _rc(c, x, y, 1, hh, k.pitD);
        _rc(c, x + w - 1, y, 1, hh, k.pitD);
        if (hh > 1) _rc(c, x, y + hh - 1, w, 1, k.pitD);
      case _Kind.water:
        final hh = (h * u).round(), top = y + h - hh;
        _rc(c, x + 1, top, w - 2, max(0, hh - 1), k.water);
        if (hh < 2) return;
        _rc(c, x + 1, top, w - 2, 1, k.waterL);
        _rc(c, x + 1 + (t * 5 + x).floor() % (w - 2), top, 1, 1, _Look.white);
        _rc(c, x + 1, top + hh - 2, w - 2, 1, k.waterD);
    }
  }

  /// Layers [from] up to [to]. What has landed is drawn once and kept.
  void _stones(Canvas c, int from, int to, _Look k) {
    final of = (on, k, dragon == DragonIs.perched);
    if (_falling.isEmpty && _wallsOf != of) {
      _forget();
      _wallsOf = of;
    }
    final all = [for (var l = from; l < to; l++) ..._layers[l]];
    if (_falling.isNotEmpty) {
      for (final p in all) {
        _draw(c, p, k);
      }
      return;
    }
    final image = _walls[from] ??= Soft.layer(_gw, _gh, (g) {
      for (final p in all) {
        if (!p.alive) _draw(g.c, p, k);
      }
    });
    c.drawImage(image, Offset.zero, _paint..color = const Color(0xFF000000));
    for (final p in all) {
      if (p.alive) _draw(c, p, k);
    }
  }

  static const _clouds = [
    (22.0, 7, 2.1, [(2, 3, 22, 4, 0), (6, 1, 10, 2, 0), (14, 0, 7, 3, 0), (0, 7, 26, 1, 1)]),
    (96.0, 21, 1.3, [(1, 2, 14, 3, 0), (4, 0, 7, 2, 0), (0, 5, 16, 1, 1)]),
    (178.0, 30, 1.7, [(2, 3, 18, 3, 0), (5, 1, 6, 2, 0), (11, 0, 6, 3, 0), (0, 6, 22, 1, 1)]),
    (268.0, 12, 1.5, [(1, 2, 14, 3, 0), (4, 0, 7, 2, 0), (0, 5, 16, 1, 1)]),
  ];

  /// [left] is the first column of the page that can be seen.
  void paint(Canvas c, int left, FxColors p, bool dark) {
    final k = _looks[(dark, p)] ??= _Look(dark, p);
    c
      ..translate(-left * 1.0, 0)
      ..drawImage(k.back, const Offset(-_side * 1.0, 0), _paint..color = const Color(0xFF000000));
    for (final (x, y, speed, parts) in _clouds) {
      final x0 = ((x + t * speed + _side) % (_gw + _side * 2 + 60)).floor() - _side - 30;
      for (final (dx, dy, w, h, low) in parts) {
        _rc(c, x0 + dx, y + dy, w, h, low == 1 ? k.cloudS : k.cloud);
      }
    }
    c.drawImage(k.front, const Offset(-_side * 1.0, 0), _paint..color = const Color(0xFF000000));
    _stones(c, 0, 1, k);
    if (!chestTaken) {
      final u = clamp01((t - _chestT) / .25);
      k.chest.draw(c, 75, 71 - (24 * (1 - u * u)).round());
      if ((t * 1.3).floor() % 4 == 0 && u >= 1) _rc(c, 77 + (t * 9).floor() % 6, 72, 1, 1, _Look.white);
    }
    _stones(c, 1, 4, k);
    if (stage >= 4 && t >= _knightT) {
      final y = 40 + (8 * (1 - clamp01((t - _knightT) / .3))).round();
      k.knight.draw(c, _knightX, y, flip: _knightWay < 0, to: (48 - y).clamp(0, 8));
    }
    _stones(c, 4, 7, k);
    if (_ladder) {
      _rc(c, 112, 47, 1, 31, k.woodL);
      _rc(c, 115, 47, 1, 31, k.woodL);
      for (var y = 49; y < 78; y += 3) {
        _rc(c, 113, y, 2, 1, k.wood);
      }
    }
    if (_arrow) {
      final d = sqrt(_avx * _avx + _avy * _avy);
      for (var i = 0; i < 5; i++) {
        _rc(c, _ax - _avx / d * i, _ay - _avy / d * i, 1, 1, i > 0 ? k.woodL : _Look.white);
      }
    } else if (_stuck > 0) {
      for (var i = 0; i < 4; i++) {
        _rc(c, _ax - i, 77 - i, 1, 1, i < 3 ? k.woodD : k.roofL);
      }
    }
    if (!_behind) _drawRaccoon(c, k);
    for (final (r, paint) in k.bush) {
      c.drawRect(r, paint);
    }
    if (dragon != DragonIs.away) {
      final flies = dragon != DragonIs.perched, down = flies ? (t * 7).floor().isOdd : t % 2.7 < .16;
      (_dBlink > 0 ? k.dragonShut : k.dragon)[down ? 1 : 0].draw(c, _dx, _dy);
    }
    for (final b in _bits) {
      if (b.fire == 0) {
        _rc(c, b.x, b.y, 1, 1, _color(b.color, k));
        continue;
      }
      final age = b.life / b.most, n = b.fire == 2 && age < .6 ? 2 : 1;
      _rc(c, b.x, b.y, n, n, _Look.fire[age < .22 ? 0 : (age < .55 ? 1 : (age < .85 ? 2 : 3))]);
    }
    if (_bubbleT <= 0 || !_out) return;
    final x = _x.round() + (_flip ? 6 : 0), y = _y.round() - 13;
    _rc(c, x, y, 8, 11, _Look.ink);
    _rc(c, x + 1, y + 1, 6, 9, 0xFFFFFDF5);
    _rc(c, x + 3, y + 11, 1, 1, _Look.ink);
    for (final (r, row) in _bubble.rows.indexed) {
      for (var q = 0; q < 4; q++) {
        if (row[q] == 'k') _rc(c, x + 2 + q, y + 2 + r, 1, 1, _bubble == _bang ? 0xFFD84A4A : _Look.ink);
      }
    }
  }

  void _drawRaccoon(Canvas c, _Look k) {
    final shut = _blink > 0;
    if (!_out) return (shut ? k.sleepy : k.raccoon).draw(c, _homeX, _ry + 4 - 10 * _peek);
    if (_swims) {
      k.raccoon.draw(c, _x, _y, flip: _flip, to: 5);
      return _rc(c, _x.round(), _water, 14, 1, k.waterL);
    }
    final stride = _walks && (_dist / 4).floor().isOdd;
    (stride ? (shut ? k.sleepyB : k.raccoonB) : (shut ? k.sleepy : k.raccoon)).draw(c, _x, _y, flip: _flip);
    if (_carries) k.chest.draw(c, _x + 2, _y - 6);
    if (!_burns) return;
    final tail = _x.round() + (_flip ? 1 : 12);
    _rc(c, tail, _y, 1, 1, _Look.fire[1]);
    _rc(c, tail, _y - 1, 1, 1, _Look.fire[0]);
  }

  int _color(int n, _Look k) {
    if (n < _chip) return [k.dust, _Look.gold, _Look.white, k.waterL, _Look.smoke, _Look.smokeD][n];
    final tone = (n - _chip) % 3;
    return switch (_Kind.values[(n - _chip) ~/ 3]) {
      _Kind.rope => k.rope,
      _Kind.stone || _Kind.tcap => [k.stone.base[0], k.stone.light, k.stone.dark][tone],
      _Kind.kstone || _Kind.kcap => [k.keep.base[0], k.keep.light, k.keep.dark][tone],
      _Kind.gate || _Kind.slit => tone == 1 ? k.ironL : _Look.gate,
      _Kind.window => tone == 1 ? _Look.gate : _Look.glow,
      _Kind.roof => [k.roof, k.roofL, k.roofD][tone],
      _Kind.pole => tone == 1 ? _Look.ink : _Look.gold,
      _Kind.pit => tone == 1 ? k.pitD : k.pit,
      _Kind.water => tone == 1 ? k.waterL : k.water,
      _ => [k.wood, k.woodL, k.woodD][tone],
    };
  }
}

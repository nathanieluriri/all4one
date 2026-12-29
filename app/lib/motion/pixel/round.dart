import 'dart:math';

import '../../data/lang.dart';
import '../kit.dart';
import 'paint.dart';
import 'paint_b.dart';
import 'tavern.dart';

final pixelRound = Control(
  Style.pixel,
  'round',
  leave: 2.6,
  skins: [Skin<ProgressData>(PixelRound.new)],
  film: Film(
    (toy) => ProgressData(toy.value, label: t('motion.film.newBooks'), done: t('motion.film.allHere'), height: 142, role: toy.role),
    acts: run(.1, 7, 0, 1),
    pose: (toy) => toy.value = .38,
    shots: const [.1, .8, 1.6, 2.4, 3.3, 4.3, 5.4, 6.5, 7.4, 8.2, 8.55, 8.7, 9, 10],
    size: const Size(364, 166),
    width: 340,
  ),
);

/// A tavern whose bar is the bar. Seven guests empty their cups in turn as it fills, whoever drinks swallows on while
/// nothing comes, and at the end the empty cups go up together and come down hard. Below 40 points there is only the
/// rail, and the guest whose turn it is looks over it.
class PixelRound extends StatefulWidget {
  const PixelRound(this.data, {super.key});
  final ProgressData data;
  @override
  State<PixelRound> createState() => _PixelRoundState();
}

class _PixelRoundState extends State<PixelRound> with FxControl, Pixels {
  static const _slam = 1.35, _hurry = .22, _end = 4.2;
  final _tavern = Tavern.enter();
  final _look = Spring(0, 60, 15), _heat = Spring(1, 30, 11), _peek = Spring(0, 160, 15);
  late double _p = _to, _since = _full ? _end : -1;
  double _t = rnd(40), _idle = 0, _sip = 0;
  int _who = 3, _last = 2;
  bool _aimed = false;

  ProgressData get d => widget.data;
  WaitData? get _wait => d is WaitData ? d as WaitData : null;
  double get _to => d.value ?? 0;
  bool get _full => _to >= 1 || (_wait?.over ?? false);
  bool get _lost => d.value == null && !_full;
  bool get _short => _wait?.small ?? false;
  double get _down => _short ? _hurry : _slam;
  @override
  FxRole get role => d.failed ? FxRole.danger : d.role;
  @override
  PixelPalette get palette => tavernColors;

  @override
  void initState() {
    super.initState();
    if (d.failed) _heat.x = _heat.to = .16;
    WidgetsBinding.instance.addPostFrameCallback((_) => wake());
  }

  @override
  void dispose() {
    _tavern.leave();
    super.dispose();
  }

  @override
  void didUpdateWidget(PixelRound old) {
    super.didUpdateWidget(old);
    if (_to < _p && !_full) {
      _p = _to;
      _since = -1;
    }
    if (d.value == old.data.value && d.failed == old.data.failed && _full == _since >= 0) return;
    _idle = 0;
    _heat.to = d.failed ? .16 : 1;
    wake();
  }

  /// Whose turn it is.
  int get _now => _lost ? _who : min(guests - 1, (_p * guests).floor());

  @override
  bool move(double dt) {
    final want = _full ? 1.0 : _to;
    if (!lively) {
      _p = want;
      _since = _full ? _end : -1;
      _aimed = false;
      for (final s in [_look, _heat, _peek]) {
        s.step(dt);
      }
      return false;
    }
    _t += dt;
    _idle += dt;
    // A jump is walked, so that each of them gets his turn.
    final gap = want - _p, step = max(_short ? 3.0 : .25, gap.abs() * (_full ? 4 : 2)) * dt;
    if (!d.failed) _p += gap.clamp(-step, step);
    if (_since >= 0) {
      final was = _since;
      _since += dt;
      if (was < _down + .1 && _since >= _down + .1) _bang();
    } else if (_full && _p >= 1) {
      _since = 0;
      _idle = 0;
    }
    if (_lost && !d.failed) {
      _sip += dt / 2.6;
      if (_sip >= 1) {
        _sip = 0;
        _last = _who;
        while (_who == _last) {
          _who = rnd(guests * 1.0).floor();
        }
      }
    }
    _heat.step(dt);
    _look.step(dt);
    _peek
      ..to = _since > _down + .9 || d.failed || _p <= .004 && !_lost ? 0 : 1
      ..step(dt);
    if (_since >= 0) return _since < _end;
    if (d.failed) return !_heat.rests || _idle < 1.5;
    // The fire burns down a while after the last news, and the clock can stop.
    return _lost || gap != 0 || _idle < 8;
  }

  void _bang() {
    Haptic.beat();
    if (strike() > 0) shout(box!.center(Offset.zero));
  }

  bool get _still => _since >= _end || !lively || _idle >= 8 && !_lost && _since < 0;

  Pose _pose(int i, double t) {
    if (d.failed) {
      final s = Pose.of(i, _p, -1, t), empty = !s.full;
      return Pose()
        ..time = t
        ..bow = 1.9 - .9 * _heat.x
        ..shut = true
        ..full = !empty
        ..key = _heat.rests ? 'sad$empty' : '';
    }
    final s = _lost ? Pose.sip(i, i == _who ? _sip : -1, t) : Pose.of(i, _p, _since, t, up: _short ? -.3 : .12, slam: _down);
    // A picture that stands still should not have caught anybody with his eyes shut.
    return _still && s.key.isNotEmpty ? (s..shut = false) : s;
  }

  // ---------------------------------------------------------------- the room

  void _room(Canvas c, Size size, bool tell) {
    // As large as it can be while most of the guests are in the picture, but on no phone much under a point: the look goes
    // to whoever drinks, so fewer of them will do.
    final dpr = stage.dpr, wide = (size.width * dpr).round(), high = (size.height * dpr).round();
    var k = 1;
    while ((wide ~/ (k + 1) >= 330 || k + 1 <= dpr.round() && wide ~/ (k + 1) >= 200) && high ~/ (k + 1) >= (k / dpr < .5 ? 88 : 104)) {
      k++;
    }
    final w = (wide / k).ceil(), h = (high / k).ceil(), px = k / dpr, t = beat(_t);
    // The front of the bar has room for a line of words, or only for the rail.
    final talk = tell && h >= 122, under = talk ? 36 : (h < 110 ? 15 : 21), top = tavernBar + under - h;
    _aim(w);
    final left = w >= tavernWide ? (tavernWide - w) ~/ 2 : _look.x.round().clamp(0, tavernWide - w);
    pixels(c, Offset.zero, px, w, h, (left, _still && !d.failed ? 0 : t, _p, _since, _sip, d.failed, _heat.x), (g) {
      g.rc(0, 0, w, h, 0xFF040306);
      g.c
        ..save()
        ..translate(-left * 1.0, -top * 1.0);
      _tavern.paint(g, [for (var i = 0; i < guests; i++) _pose(i, t)], t, heat: _heat.x);
      g.c.restore();
      _rail(g, w, h - (h < 110 ? 7 : 9), t);
      // Corners of whole pixels.
      for (final (y, n) in const [(0, 5), (1, 3), (2, 2), (3, 1), (4, 1)]) {
        for (final (x, dy) in [(0, y), (w - n, y), (0, h - 1 - y), (w - n, h - 1 - y)]) {
          g.c.drawRect(Rect.fromLTWH(x * 1.0, dy * 1.0, n * 1.0, 1), Paint()..blendMode = BlendMode.clear);
        }
      }
    }, look: context.c);
    if (talk) _say(c, px, w, h);
  }

  void _aim(int w) {
    // The cups go up and come down from left to right, and the look goes with them.
    final ends = _since < 0 || _since > _down + 1.1 || _short ? null : (_since < _down ? 0.0 : (_since - _down) / Pose.wave / guests * tavernWide);
    final to = _since < 0 ? seat(_now) - w / 2 : ends == null ? (tavernWide - w) / 2 : ends - w * .3;
    _look.to = to.clamp(0.0, max(0.0, tavernWide - w * 1.0));
    if (!_aimed) _look.x = _look.to;
    _aimed = true;
  }

  /// An iron channel that fills with light. At the end the last cup lands and all of it takes.
  void _rail(Soft g, int w, int y, double t) {
    final x0 = 12, all = w - 24, r1 = dye(railRamp[1]), r2 = dye(railRamp[2]), r3 = dye(railRamp[3]), r4 = dye(railRamp[4]);
    g
      ..rc(x0, y - 1, all, 1, 0x99000000)
      ..rc(x0, y, all, 5, 0xFF07060B)
      ..rc(x0, y + 5, all, 1, 0x4C96969E);
    if (_lost && !d.failed) {
      final at = x0 + (t * .55 % 1.3 - .15) * all;
      g.c
        ..save()
        ..clipRect(Rect.fromLTWH(x0 * 1.0, y * 1.0, all * 1.0, 5));
      g
        ..rc(at - 70, y, 70, 5, g.lin(at - 70, 0, at, 0, [Soft.thin(r1, 0), r1, r4]))
        ..c.restore()
        ..glow(at.clamp(x0, x0 + all), y + 2, 13, r3, .6);
      return;
    }
    if (_p <= 0) return;
    final to = (all * min(1, _p)).round();
    g
      ..rc(x0, y, to, 5, g.lin(x0, 0, x0 + to, 0, [r1, r2, r3, r4]))
      ..rc(x0, y, to, 1, Soft.thin(r4, .7));
    if (!d.failed && _since < 0) g.glow(x0 + to, y + 2, 14, r3, .6);
    final e = _since - _down - .7;
    if (_since < 0 || e <= 0 || _since >= _end) return;
    final k = exp(-e * 2.2);
    g
      ..rc(x0, y - 18, all, 17, g.lin(0, y - 18, 0, y - 1, [0x00FF963C, Soft.thin(0xFFFF963C, .45 * k)]))
      ..rc(x0, y - 1, all, 7, Soft.thin(r4, k));
    for (var j = 0; j < 34; j++) {
      final ph = e * (.7 + hash(j, 31) * .8) - hash(j, 32) * .3;
      if (ph > 0 && ph < 1) g.rc((x0 + 4 + hash(j, 33) * (all - 8) + sin(ph * 6 + j) * 2).round(), (y - ph * (9 + hash(j, 34) * 22)).round(), 1, 1, ph < .5 ? r4 : r3);
    }
  }

  void _say(Canvas c, double px, int w, int h) {
    final p = role.colors(A4Colors.night), over = _since >= 0, part = '${(_p * 100).floor()}%', name = d.label ?? '', room = w - 28;
    final (says, after) = over ? (d.done ?? part, '') : _lost ? (d.note ?? name, '') : (name.isEmpty ? (part, '') : (name, ' $part'));
    // The reader's size, or the largest that has room.
    var size = letters(context, 12, px, most: 21);
    while (size > 13 && wordWidth('$says$after'.toUpperCase(), size) > room) {
      size = PixelWord.cuts.keys.lastWhere((s) => s < size);
    }
    final short = wrapped(says.toUpperCase(), size, room - wordWidth(after, size), most: 1).firstOrNull ?? '', line = word('$short$after', size: size, caps: true);
    final flash = over && _since > _down + .7 && _since < _down + 1, at = Offset(((w - line.width) / 2).roundToDouble(), h - 13.0 - line.base) * px;
    line
      ..draw(c, at + Offset(px, px), const Color(0xFF07060B), px)
      ..draw(c, at, flash ? const Color(0xFFFFFFFF) : over ? p.fill : p.accent, px);
  }

  // ---------------------------------------------------------------- only the rail

  void _strip(Canvas c, Size size) {
    final a = context.c, p = colors, dpr = stage.dpr, k = max(1, (dpr / 1.5).round()), px = k / dpr, w = size.width / px, h = size.height / px;
    final i = _now, up = _peek.x * _heat.x, who = tavernHead(i), tall = min(who * 1.0, 46 / px), show = (tall * up.clamp(0.0, 1.1)).round(), t = beat(_t);
    if (show > 1) {
      final pose = _pose(i, t), mid = d.value == null ? w / 2 + (i - 3) * w * .11 : (i + .5) / guests * w, edge = min(48.0, w / 2), x = mid.clamp(edge, w - edge) - 80;
      pixels(c, Offset(x.roundToDouble(), -show * 1.0) * px, px, 160, show, (i, pose.key.isEmpty ? t : (pose.key, pose.shut), show, _since), (g) {
        g.c.translate(-seatLeft(i), who - tavernBar * 1.0);
        _tavern.one(g, i, pose);
      }, as: 'guest', look: a);
    }
    void bar(double x, double y, double w, double h, Color color) => c.drawRect(Rect.fromLTWH(x * px, y * px, w * px, h * px), nearest..color = color);
    final in0 = h >= 10 ? 1.0 : 0.0, fill = ((w - in0 * 2) * _p).roundToDouble();
    bar(1, 0, w - 2, h, mix(a.dark ? p.deep : p.line, a.surface, a.dark ? .35 : 0));
    bar(0, 1, w, h - 2, mix(a.dark ? p.deep : p.line, a.surface, a.dark ? .35 : 0));
    bar(1, 1, w - 2, h - 2, a.dark ? a.canvas : a.surface3);
    if (_lost && !d.failed) {
      final at = (beat(_t) * .55 % 1.3 - .15) * w;
      for (final (n, color) in [p.deep, p.shade, p.fill].indexed) {
        final from = (at + (n - 3) * 14).clamp(1.0, w - 1).roundToDouble(), to = (at + (n - 2) * 14).clamp(1.0, w - 1).roundToDouble();
        if (to > from) bar(from, 1, to - from, h - 2, color);
      }
      return;
    }
    if (fill < 1) return;
    final main = role.main(a), bright = _since > _down && _since < _down + .5;
    bar(1, 1, fill, h - 2, bright ? p.fill : main);
    bar(1, 1, fill, 1, mix(main, p.fill, .6));
    if (h > 7) bar(1, h - 2, fill, 1, mix(main, p.deep, .55));
    if (_since < 0) bar(max(1, fill - 2), 1, 2, h - 2, p.fill);
  }

  static Color mix(Color a, Color b, double by) => Color.lerp(a, b, by)!;

  @override
  Widget build(BuildContext context) => Semantics(
        label: d.label,
        value: d.value == null ? null : '${(_to * 100).floor()}%',
        child: LayoutBuilder(builder: (context, room) {
          final tall = min(d.height, room.maxHeight), wide = room.maxWidth.isFinite ? room.maxWidth : 340.0;
          final draw = tall < 40 ? _strip : (Canvas c, Size s) => _room(c, s, _wait == null);
          return RepaintBoundary(child: CustomPaint(size: Size(wide, tall), painter: FxPainter(draw, frame)));
        }),
      );
}

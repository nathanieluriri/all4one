import 'dart:math';

import '../../data/lang.dart';
import '../kit.dart';
import 'paint.dart';
import 'parts.dart';

final cockpitAgent = Control(
  Style.cockpit,
  'agent',
  words: ['pipi', 'kanryo'],
  skins: [Skin<WorkData>(CockpitAgent.new)],
  film: Film(
    (toy) {
      final (work, says) = _film[toy.index];
      return WorkData(work, t('motion.film.$says'), part: work == Work.thinking ? toy.value : null, onTap: work == Work.asking || work == Work.failed ? () {} : null, role: toy.role == FxRole.read ? FxRole.read : FxRole.listen);
    },
    acts: [
      for (final (i, t) in const [.4, 2.6, 4.6, 6.0, 9.0].indexed) (t, (f) => f.toy.index = i + 1),
      ...run(.4, 2, .1, .9),
    ],
    start: (toy) => toy.index = 0,
    pose: (toy) => toy.index = 2,
    shots: const [.35, .45, .62, 1.2, 2.2, 2.8, 3.4, 4.2, 5.2, 6.04, 6.12, 6.35, 6.7, 7.1, 8.4, 9.15, 9.4, 11.5],
    size: const Size(364, 350),
    width: 320,
  ),
);

const _film = [(Work.idle, 'ready'), (Work.thinking, 'voiceReady'), (Work.reading, 'readingAloud'), (Work.asking, 'paused'), (Work.done, 'bookFinished'), (Work.failed, 'voiceStopped')];

/// The machine as light on its stand, in the pose of what it does. It turns while there is work, and otherwise comes to
/// rest facing us. What it is about stands on the glass of the stand; a meter beside it moves only with the work.
class CockpitAgent extends StatefulWidget {
  const CockpitAgent(this.data, {super.key});
  final WorkData data;
  @override
  State<CockpitAgent> createState() => _CockpitAgentState();
}

class _CockpitAgentState extends State<CockpitAgent> with FxControl, Painted, Climax {
  static const _busy = {Work.thinking, Work.searching, Work.reading, Work.writing}, _turn = 4.0;
  static const _cut = Cut(x: (.43, .57), y: (.735, .755), sides: [(.272, (.47, .5)), (.32, (.53, .6)), (.705, (.47, .5)), (.77, (.735, .755))]);
  final _draw = FxFrame();
  double _t = 0, _since = 9, _lit = 9, _phase = 0, _press = 0;
  int _last = -1;
  bool _held = false, _shown = false;

  WorkData get d => widget.data;
  @override
  FxRole get role => d.role;
  @override
  ArtBook get book => ArtBook.cockpit;
  String get _pose => switch (d.work) { Work.thinking || Work.searching => 'agent-think', Work.reading || Work.writing => 'agent-work', Work.done => 'agent-done', _ => 'agent-idle' };

  // A strip is large once it is decoded, so only the one that plays is held.
  @override
  List<String> get pictures => [_pose, 'agent-base', if (d.work == Work.done) 'agent-cutin'];
  bool get _live => _busy.contains(d.work) && lively;
  bool get _there => art?.names.first == _pose;
  Color get _light => switch (d.work) { Work.done => FxRole.done.light, Work.failed => FxRole.danger.light, _ => role.light };

  @override
  void arrived() => wake();

  @override
  void didUpdateWidget(CockpitAgent old) {
    super.didUpdateWidget(old);
    if (d.work != old.data.work) {
      _since = 0;
      calm();
      if (!_there) _shown = false;
      if (_live) _phase = 0;
      wake();
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _say() : null);
    } else if (d.part != old.data.part || d.label != old.data.label || d.role != old.data.role) {
      wake();
    }
  }

  @override
  void dispose() {
    _draw.dispose();
    super.dispose();
  }

  void _say() {
    final s = box;
    if (s == null || !lively) return;
    if (d.work == Work.done) {
      climax(() => front.sfx('kanryo', Offset(s.width * .5, s.height * .6), or: Offset(s.width * .5, s.height * .2), size: min(150, s.width * .42), rot: -.07 + rnd(-.03, .03), life: .95));
    } else if (strike() > 0) {
      if (d.work != Work.idle) Haptic.beat();
      front.sfx('pipi', Offset(s.width * .84 + rnd(-4, 4), s.height * (s.height > 190 ? .5 : .02)), or: Offset(s.width * .8, s.height), size: min(56, s.width * .18), rot: .1 + rnd(-.08, .08), life: .5);
    }
  }

  @override
  bool move(double dt) {
    _t += dt;
    _since += dt;
    _lit += dt;
    if (_there && !_shown) {
      _shown = true;
      _lit = 0;
    }
    final to = _held ? 1.0 : 0.0;
    _press = lively && (_press - to).abs() > .02 ? _press + (to - _press) * (1 - exp(-dt * 40)) : to;
    final big = climb(dt);
    var turns = false;
    if (!lively) {
      _phase = 0;
      _since = _lit = 9;
    } else if (_live) {
      turns = true;
      _phase += dt * (d.work == Work.thinking || d.work == Work.searching ? .8 : 1.15);
    } else if (_since < 1.4 && (d.work == Work.done || d.work == Work.failed)) {
      turns = true;
      _phase += dt * 1.4;
    } else {
      // It turns on until it looks at us, slower and slower.
      final left = _turn - _phase % _turn;
      if (_phase % _turn > .02) {
        turns = true;
        final step = dt * (left * 1.5).clamp(.3, 1.6);
        _phase = step >= left - .02 ? 0 : _phase + step;
      }
    }
    final f = twelfth(_t), runs = big || turns || _since < 2.3 || _lit < .5 || _press != to;
    // Twelve drawings a second are enough for light that turns.
    if (f != _last || !runs || big || _since < .4 || (_press > 0 && _press < 1)) _draw.next();
    _last = f;
    return runs;
  }

  // ------------------------------------------------------------- light

  /// The machine in [to], standing on a ring at the foot of it.
  void _ghost(Canvas c, Art art, Rect to, {bool cone = true}) {
    final light = _light, f = twelfth(_t), bad = d.work == Work.failed, wild = bad && lively && _since < 1.5;
    if (cone) {
      final r = Rect.fromLTRB(to.left + to.width * .1, to.top + to.height * .2, to.right - to.width * .1, to.bottom - to.height * .06), much = lively && (_live || _since < 2) ? .16 + hash(f * 1.1) * .14 : .22;
      c.drawPath(
          poly([r.topLeft, r.topRight, Offset(r.center.dx + r.width * .2, r.bottom), Offset(r.center.dx - r.width * .2, r.bottom)]),
          Paint()..shader = LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [light.withValues(alpha: much), light.withValues(alpha: 0)]).createShader(r));
    }
    // Dark for two drawings on a change, then it is built up from its feet.
    if (!_there || _lit < .12 || (lively && _since < .16) || (wild && hash(f * 2.7) < .24)) return;
    final rise = lively ? min(1, (twelfth(_lit - .12) + 1) / 4) : 1.0;
    c
      ..save()
      ..clipRect(Rect.fromLTRB(to.left, to.bottom - to.height * rise, to.right, to.bottom + 4));
    if (wild) {
      c
        ..translate(((hash(f + 0.0) - .5) * 12).roundToDouble() + to.center.dx, to.center.dy)
        ..skew((hash(f + 3.0) - .5) * .07, 0)
        ..translate(-to.center.dx, -to.center.dy);
    } else if ((d.work == Work.reading || d.work == Work.writing) && lively) {
      c.translate(0, f.isEven ? 0 : to.height * .005);
    }
    final bright = switch (d.work) { Work.idle => 1.05, Work.asking => lively && _since < 2 && f % 6 >= 4 ? .6 : 1.4, _ => 1.4 };
    art.turn(c, _pose, to, _phase, light, bright: bright);
    if (rise < 1) {
      final y = to.bottom - to.height * rise;
      c.drawRect(Rect.fromLTRB(to.left + to.width * .22, y, to.right - to.width * .22, y + 2), flat(Color.lerp(light, const Color(0xFFFFFFFF), .6)!));
    }
    c.restore();
    // The lines of the beam, moving up while it works.
    final gap = max(3.0, 3.6 / stage.dpr), lines = Path();
    for (var y = to.top + (lively && _live ? (f * 2) % 5 / 5 * gap : 0); y < to.bottom - to.height * .06; y += gap) {
      lines.addRect(Rect.fromLTWH(to.left + to.width * .04, y, to.width * .92, gap * .3));
    }
    c.drawPath(lines, flat(const Color(0x40000000)));
  }

  void _lamps(Canvas c, List<Offset> at, double r) {
    final f = twelfth(_t), n = switch (d.work) { Work.idle => 1, Work.thinking || Work.searching => 2, _ => 3 };
    for (final (i, o) in at.indexed) {
      final on = _live ? i == f % 3 || ((d.work == Work.reading || d.work == Work.writing) && i == (f + 1) % 3) : i < n && (d.work == Work.idle || d.work == Work.done || _since > 2 || f % 4 < 2);
      if (on) lamp(c, o, r, _light);
    }
  }

  /// What goes on, without words: a voice, a running light, two bars for a pause, a tick, a warning.
  void _meter(Screen s) {
    final w = s.size.width, h = s.size.height, f = twelfth(_t), mid = Offset(w / 2, h / 2);
    switch (d.work) {
      case Work.reading || Work.writing:
        final n = (w / 7).floor(), left = (w - n * 7 + 2) / 2;
        for (var i = 0; i < n; i++) {
          final k = lively ? .15 + .85 * hash(i * 3.1 + f * 1.9) * sin((i + .5) / n * pi) : .25 + .5 * (sin(i * 1.3).abs()), high = max(2.0, (h - 8) * k);
          s.block(Rect.fromCenter(center: Offset(left + i * 7 + 2.5, mid.dy), width: 4.4, height: high));
        }
      case Work.thinking || Work.searching:
        final n = min(8, (w / 9).floor()), left = (w - n * 9 + 3) / 2;
        for (var i = 0; i < n; i++) {
          s.block(Rect.fromLTWH(left + i * 9, mid.dy - 5, 6, 10), on: lively ? (i - f) % n < 3 : i < n / 2);
        }
      case Work.asking:
        final on = !lively || _since > 2 || f % 6 < 4;
        s
          ..block(Rect.fromCenter(center: mid - const Offset(6, 0), width: 6, height: min(22, h - 8)), on: on)
          ..block(Rect.fromCenter(center: mid + const Offset(6, 0), width: 6, height: min(22, h - 8)), on: on);
      case Work.done:
        s.line(
            Path()
              ..moveTo(mid.dx - 10, mid.dy)
              ..lineTo(mid.dx - 3, mid.dy + 7)
              ..lineTo(mid.dx + 11, mid.dy - 8),
            w: 4);
      case Work.failed:
        s.warn(mid + const Offset(0, 2), min(12, h * .4), on: true);
      case Work.idle:
        s.block(Rect.fromCenter(center: mid, width: w * .6, height: 2));
    }
  }

  bool get _flash => lively && (d.work == Work.failed || d.work == Work.done) && _since > .168 && _since < 1.3 && twelfth(_t) % 4 < 2;

  void _screen(Canvas c, Rect glass, double? text, {double round = .12}) {
    Screen.draw(c, glass, wide: glass.width, color: _light, flash: _flash, round: round, draw: (s) {
      if (text != null) {
        final box = Rect.fromLTRB(text, 0, glass.width, glass.height);
        s.c
          ..save()
          ..clipRect(box)
          ..translate(box.left, 0);
        _meter(Screen.part(s, box.size));
        s.c.restore();
      }
      if (d.part case final part?) {
        final n = (glass.width - 12) ~/ 6;
        for (var i = 0; i < n; i++) {
          s.block(Rect.fromLTWH(7 + i * 6, glass.height - 7, 4, 3), on: i < (part.clamp(0, 1) * n).round());
        }
      }
    });
  }

  // ------------------------------------------------------------- on its stand

  ({Rect ghost, Rect base, Rect glass, double unit}) _place(Size size, double glass) {
    final w = size.width, unit = w / 1500 * .8, natural = 533 * .2856 * unit, high = 533 * unit + max(0.0, glass - natural), base = Rect.fromLTWH(0, size.height - high - 3, w, high), foot = base.top + 533 * unit * .115, tall = foot / .94, wide = tall * 596 / 660;
    return (ghost: Rect.fromLTWH((w - wide) / 2 - wide * .01, 0, wide, tall), base: base, glass: Rect.fromLTRB(_x(.3138, w, unit), base.top + .405 * 533 * unit, _x(.7298, w, unit), base.top + .405 * 533 * unit + max(glass, natural)), unit: unit);
  }

  static double _x(double v, double w, double unit) => v <= .43 ? v * 1500 * unit : w - (1 - v) * 1500 * unit;

  void _stand(Canvas c, Size size, FxColors p, double glass, bool tight) {
    final art = this.art;
    if (art == null) return;
    final at = _place(size, glass), all = Offset.zero & size, base = at.base, unit = at.unit;
    c.save();
    if (d.work == Work.failed && lively && _since < .5) c.translate(shake(_t, 6).dx, 0);
    impactFrames(c, all.inflate(8), hit, p, () {
      if (!p.night) {
        final r = at.ghost.width * .66;
        window(c, Rect.fromLTRB(size.width / 2 - r, 0, size.width / 2 + r, base.top + 533 * unit * .3), frame: 7, round: 16);
      }
      _ghost(c, art, at.ghost);
      stretch(c, art, 'agent-base', base, unit, _cut, shadow: 3);
      _stripes(c, art, base, unit);
      _names(c, art, base, unit);
      Rect spot(Rect r) => grown(art, 'agent-base', r, base, unit, _cut);
      final art0 = art.drawing('agent-base');
      _lamps(c, [for (final o in art0.points('lamps')) spot(Rect.fromCenter(center: o, width: 0, height: 0)).center], art0.number('lamp') * 1500 * unit / 2);
      _screen(c, at.glass, tight ? null : at.glass.width - 46);
      _go(c, spot(art0.spot('button')));
    });
    c.restore();
    if (art.names.contains('agent-cutin')) bandOf(c, art, 'agent-cutin', Rect.fromLTWH(0, size.height * .08, size.width, size.width * .33));
  }

  /// The stripes along the foot would be long in the middle where the picture grew, so they are painted anew from there.
  void _stripes(Canvas c, Art art, Rect base, double unit) {
    Rect at(double l, double r) => grown(art, 'agent-base', Rect.fromLTRB(l, .795, r, .867), base, unit, _cut);
    final left = at(.298, .3), right = at(.92, .945), wide = .0789 * 1500 * unit, lean = left.height * .64, black = Path(), amber = Path();
    black.addPolygon([Offset(left.left + lean, left.top), Offset(right.right, left.top), Offset(right.left, left.bottom), left.bottomLeft], true);
    for (var x = left.left; x < right.left - wide * .6; x += wide) {
      amber.addPolygon([Offset(x, left.bottom), Offset(x + wide * .61, left.bottom), Offset(x + wide * .61 + lean, left.top), Offset(x + lean, left.top)], true);
    }
    c
      ..drawPath(black, flat(const Color(0xFF17131F)))
      ..drawPath(amber, flat(const Color(0xFFFDB12B)));
  }

  void _names(Canvas c, Art art, Rect base, double unit) {
    final natural = 533 * unit;
    void word(String key, String text) {
      final s = art.slots('agent-base')[key]!, x = s.box.center.dx * 1500 * unit, at = Offset(key == 'agent' ? x : base.width - (1500 * unit - x), base.top + s.box.center.dy * natural);
      letter(c, text.toUpperCase(), at & Size.zero, size: s.size * natural * 1.1, room: Size(s.room.width * 1500 * unit * 1.5, s.room.height * natural), color: stencil, style: Deck.sign, least: 4);
    }

    word('agent', Signs.of('agent'));
    word('number', '15');
  }

  /// The key: lit when there is something to do.
  void _go(Canvas c, Rect r) {
    if (d.onTap == null) return;
    final to = r.translate(0, _press * 1.6).deflate(_press * .8);
    lit(c, to, _light);
    final m = to.center, s = to.shortestSide * .24;
    c.drawPath(poly([m + Offset(-s * .7, -s), m + Offset(s, 0), m + Offset(-s * .7, s)]), flat(steelInk));
  }

  // ------------------------------------------------------------- in a row

  void _row(Canvas c, Size size, FxColors p) {
    final art = this.art, h = size.height - 3, r = Rect.fromLTWH(0, 0, size.width, h), key = d.onTap != null;
    c.save();
    if (d.work == Work.failed && lively && _since < .5) c.translate(shake(_t, 5).dx, 0);
    impactFrames(c, (Offset.zero & size).inflate(6), hit, p, () {
      plate(c, r, cut: 10, seed: 3);
      final well = window(c, Rect.fromLTWH(9, 9, 82, h - 18), frame: 5, round: 8);
      if (art != null) {
        c
          ..save()
          ..clipRRect(RRect.fromRectAndRadius(well, const Radius.circular(5)));
        final tall = min(well.height * 1.02, 112.0), wide = tall * 596 / 660;
        _ghost(c, art, Rect.fromLTWH(well.center.dx - wide / 2, well.bottom - tall * .985, wide, tall));
        c.restore();
      }
      final right = size.width - (key ? 58 : 10), text = window(c, Rect.fromLTRB(98, 9, right, h - 33), frame: 5, round: 7, gleam: false);
      c.drawRRect(RRect.fromRectAndRadius(text, const Radius.circular(4)), flat(_flash ? _light : _light.withValues(alpha: .1)));
      final y = h - 19;
      for (var i = 0; i < 3; i++) {
        c
          ..drawCircle(Offset(108 + i * 17, y), 6.6, flat(steelInk))
          ..drawCircle(Offset(108 + i * 17, y), 5.6, flat(const Color(0xFF8D7F74)))
          ..drawCircle(Offset(108 + i * 17, y), 4.6, flat(const Color(0xFF17131F)));
      }
      _lamps(c, [for (var i = 0; i < 3; i++) Offset(108 + i * 17, y)], 4.4);
      final slit = window(c, Rect.fromLTRB(156, y - 11, size.width - 14, y + 11), frame: 3, round: 5, gleam: false);
      _screen(c, slit, 0, round: .14);
      if (key) {
        final f = keycap(c, Rect.fromLTRB(right + 3, 9, size.width - 8, h - 34), light: _light, press: _press), m = f.center + Offset(0, _press * 1.5);
        c.drawPath(poly([m + const Offset(-6, -9), m + const Offset(9, 0), m + const Offset(-6, 9)]), flat(steelInk));
      }
    });
    c.restore();
  }

  // ------------------------------------------------------------- words

  @override
  Widget build(BuildContext context) {
    final p = colors, part = d.part, scale = MediaQuery.textScalerOf(context);
    return LayoutBuilder(builder: (context, room) {
      final whole = room.maxHeight.isFinite && room.maxHeight >= 200 && room.maxWidth >= 240, tone = (TextScaler size, int lines) => Struck(() => hit, _draw, p, child: ListenableBuilder(listenable: _draw, builder: (context, _) => Text(d.label, maxLines: lines, textScaler: size, overflow: TextOverflow.ellipsis, style: T.labelL.copyWith(color: _flash ? steelInk : _light, fontWeight: FontWeight.w800, height: 1.2))));
      Widget face;
      if (whole) {
        final line = scale.scale(14) * 1.2, most = min(room.maxHeight, 360.0), w = min(min(room.maxWidth, 380.0), most * 1.16);
        // As many lines as the words need on this glass.
        final free = _x(.7298, w, w / 1500 * .8) - _x(.3138, w, w / 1500 * .8);
        TextPainter set(TextScaler s, double wide) => TextPainter(textDirection: TextDirection.ltr, textScaler: s, text: TextSpan(text: d.label, style: T.labelL.copyWith(fontWeight: FontWeight.w800, height: 1.2)))..layout(maxWidth: wide);
        var text = set(scale, free - 60), fits = scale;
        // Words come before the meter, and a word that is wider than the glass gets smaller letters.
        final tight = text.height > line * 3 + 1 || text.minIntrinsicWidth > free - 60;
        if (tight) {
          final wide = free - 22;
          if (text.minIntrinsicWidth > wide) fits = TextScaler.linear(scale.scale(14) / 14 * wide / text.minIntrinsicWidth * .99);
          text.dispose();
          text = set(fits, wide);
        }
        final glass = max(line * 2, min(line * 4, text.height)) + 14, size = Size(w, min(most, w * .86 + max(0, glass - 48)));
        text.dispose();
        final at = _place(size, glass);
        face = Center(
          heightFactor: 1,
          child: CustomPaint(
            painter: FxPainter((c, s) => _stand(c, s, p, glass, tight), _draw),
            child: SizedBox.fromSize(
              size: size,
              child: Stack(children: [Positioned.fromRect(rect: Rect.fromLTRB(at.glass.left + 11, at.glass.top, at.glass.right - (tight ? 11 : 47), at.glass.bottom - (part == null ? 0 : 6)), child: Align(alignment: Alignment.centerLeft, child: tone(fits, 4)))]),
            ),
          ),
        );
      } else {
        face = CustomPaint(
          painter: FxPainter((c, s) => _row(c, s, p), _draw),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 104, minWidth: double.infinity),
            child: Padding(padding: EdgeInsets.fromLTRB(112, 20, d.onTap == null ? 22 : 70, 48), child: Align(alignment: Alignment.centerLeft, heightFactor: 1, child: tone(scale, 3))),
          ),
        );
      }
      void press(bool on) {
        _held = on;
        wake();
      }

      if (d.onTap case final tap?) return Touch(label: d.label, radius: 12, onTap: tap, onDown: (_) => press(true), onCancel: () => press(false), onUp: (_) => press(false), child: face);
      return Semantics(container: true, liveRegion: true, label: d.label, value: part == null ? null : '${(part * 100).floor()}%', child: ExcludeSemantics(child: face));
    });
  }
}

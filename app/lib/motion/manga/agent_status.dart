import 'dart:math';

import '../kit.dart';

final mangaAgentStatus = Control(
  Style.manga,
  'agent-status',
  words: ['gogo', 'bachi', 'shubaba', 'kira'],
  skins: [Skin<WorkData>(MangaAgentStatus.new)],
  film: Film(
    (toy) {
      const says = ['Ready', 'Thinking', 'Looking it up', 'Reading', 'Writing it down', 'Which chapter?', 'Done', 'That went wrong'];
      return WorkData(Work.values[toy.index], says[toy.index], part: toy.index == 3 ? toy.value : null, role: toy.role);
    },
    acts: [
      for (final (i, t) in const [.05, 1.15, 2.05, 3.05, 3.95, 4.75, 5.75].indexed) (t, (f) => f.toy.index = i + 1),
      ...run(2.05, .9, .2, .7),
    ],
    start: (toy) => toy.index = 0,
    pose: (toy) => toy.index = 1,
    shots: const [0, .15, .3, .75, 1.22, 1.35, 2.15, 2.3, 3.2, 3.4, 4.1, 4.85, 5.1, 5.85, 6],
    size: const Size(270, 270),
  ),
);

/// A pill that says what is going on. Each kind of work takes hold of it in its own way: stones rise round it, lightning
/// goes through it, it leans into the wind, ink runs under it. After a while without news it sits still.
class MangaAgentStatus extends StatefulWidget {
  const MangaAgentStatus(this.data, {super.key});
  final WorkData data;
  @override
  State<MangaAgentStatus> createState() => _MangaAgentStatusState();
}

class _MangaAgentStatusState extends State<MangaAgentStatus> with FxControl {
  static const _busy = {Work.thinking, Work.searching, Work.reading, Work.writing};
  static const _awake = 5.0;
  final _squash = Spring(1, 440, 15), _pop = Spring(1, 320, 13), _tilt = Spring(0, 260, 12), _hop = Spring(0, 300, 9), _mark = Spring(1, 420, 13);
  late final _part = Spring(d.part ?? 0, 120, 18);
  double _t = 0, _since = _awake, _next = 0;

  WorkData get d => widget.data;
  @override
  FxRole get role => d.work == Work.failed ? FxRole.danger : d.role;

  @override
  void initState() {
    super.initState();
    if (_busy.contains(d.work)) {
      _since = 0;
      WidgetsBinding.instance.addPostFrameCallback((_) => wake());
    }
  }

  @override
  void didUpdateWidget(MangaAgentStatus old) {
    super.didUpdateWidget(old);
    _part.to = d.part ?? 0;
    if (d.work != old.data.work) {
      _part.x = _part.to;
      _since = _next = 0;
      _begin();
    } else if (d.label != old.data.label && _busy.contains(d.work)) {
      _since = min(_since, _awake - 1.5);
      _squash.x = .92;
    }
    wake();
  }

  /// Half the pill of the original is 88 wide. What it throws keeps its distance to ours.
  double get _u => ((box?.width ?? 176) / 176).clamp(.7, 2.2);

  void _begin() {
    final w = d.work;
    _tilt.to = 0;
    _mark.x = .1;
    _squash.x = switch (w) { Work.thinking => .88, Work.reading || Work.writing => .9, Work.idle => .94, _ => .78 };
    if (w == Work.done || w == Work.searching || w == Work.failed) _pop.x = 1.14;
    if (w == Work.reading) {
      _tilt.to = -4.5 / _u;
      _tilt.v = -150 / _u;
      _pop.x = 1.08;
    }
    if (w != Work.idle) Haptic.beat();
    // The new words have to be laid out first: the pill is as wide as they are.
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted && d.work == w ? _throw(w) : null);
  }

  void _throw(Work w) {
    final power = strike(), s = box;
    if (power == 0 || s == null) return;
    final c = s.center(Offset.zero), u = _u;
    switch (w) {
      case Work.thinking:
        _think(c, u);
      case Work.searching:
        _tilt.x = -5 / u;
        _zap(c, u, front);
        front.sfx('bachi', c + const Offset(-38, -68), or: c + const Offset(-38, 70), size: 116, rot: -.14, life: .56);
      case Work.reading:
        _rush(c, u);
      case Work.writing:
        _scribble(c, u);
      case Work.asking:
        _hop.v = -330;
        after(.36, () => d.work == w ? _hop.v = -190 : null);
        front
          ..wob(Offset(-8, c.dy), dir: -1)
          ..wob(Offset(s.width + 8, c.dy))
          ..ticks(Offset(24, -4), dir: -pi / 2 - .3, r: 6, len: 15, n: 3, fan: .5, life: .5)
          ..puff(Offset(c.dx - 40 * u, s.height + 2), size: 7, n: 3, v: const Offset(-24, -3), life: .5)
          ..puff(Offset(c.dx + 40 * u, s.height + 2), size: 7, n: 3, v: const Offset(24, -3), life: .5);
      case Work.done:
        shout(c);
        rear.puff(c + Offset(-58 * u, 38), size: 10.5, n: 4, v: const Offset(-12, 6), life: .76);
        after(.06, () => rear.puff(c + Offset(-82 * u, 52), size: 6.2, n: 3, v: const Offset(-10, 8), life: .64));
        front.kira(Offset(s.width - 6, c.dy - 20), r: 28, life: .98, edge: colors.ink);
        after(.055, () => front.kira(Offset(s.width - 40, c.dy - 38), r: 11, life: .74));
        front.sfx('kira', c + const Offset(-8, -66), or: c + const Offset(-8, 68), size: 122, rot: -.1, life: .88, look: WordLook.hollow);
      case Work.failed:
        shout(c);
        _tilt
          ..x = 7 / u
          ..v = -260 / u;
        _zap(c, u, front.sized(.72));
        front
          ..shards(c + const Offset(0, 26), n: 9, speed: 190, size: 7, dir: pi / 2, arc: 2.6, grav: 420, life: .8)
          ..puff(Offset(20, -2), size: 9, n: 4, v: const Offset(-8, -34), life: .9)
          ..sfx('bachi', c + const Offset(-20, -64), or: c + const Offset(-20, 66), size: 104, rot: -.1, life: .5);
        rear.burst(c, r: 74 * min(1.3, u), spikes: 13, life: .3);
      case Work.idle:
        front.puff(Offset(8, s.height), size: 5, n: 3, v: const Offset(-18, -4), life: .4);
    }
  }

  /// It lifts itself and the ground with it.
  void _think(Offset c, double u) {
    for (final (x, y, size, up) in [(-56.0, -16.0, rnd(8.2, 10), rnd(26, 36)), (50.0, 24.0, rnd(7.8, 9.4), rnd(16, 24)), (-6.0, 30.0, rnd(7, 8.6), rnd(22, 32))]) {
      rear.pebble(c + Offset(x * u, y), size: size, vy: -up, life: rnd(.58, .72), drift: 6);
    }
    for (final (x, y, size, up, drift) in [(42.0, -23.0, rnd(8.6, 10.4), rnd(14, 22), 5.0), (-42.0, 25.0, rnd(8, 9.6), rnd(2, 6), 10.0), (-16.0, -42.0, rnd(5.6, 7), rnd(18, 28), 6.0), (-98.0, 4.0, rnd(6.4, 8), rnd(20, 32), 5.0), (102.0, 8.0, rnd(6.6, 8.2), rnd(20, 32), 5.0)]) {
      front.pebble(c + Offset(x * u, y), size: size, vy: -up, life: rnd(.54, .64), drift: drift);
    }
    rear
      ..auraSwirl(c + const Offset(0, 12), halfW: 95 * u, life: .72)
      ..lines(c + const Offset(0, 6), n: 7, dir: -pi / 2, len: 64, spread: 88 * u, life: .52, color: colors.shade);
    front
      ..puff(c + Offset(-66 * u, 26), size: 8.5, n: 3, v: const Offset(-18, -2), life: .56)
      ..puff(c + Offset(66 * u, 26), size: 8.5, n: 3, v: const Offset(18, -2), life: .56)
      ..lines(c - const Offset(0, 40), n: 5, dir: -pi / 2, len: 34, spread: 78 * u, life: .46, color: colors.shade)
      ..sfx('gogo', c + const Offset(6, -80), or: c + const Offset(6, 82), size: 118, rot: -.06, life: .64);
  }

  /// Lightning comes in at the lower left and goes out at the upper right.
  void _zap(Offset c, double u, Fx f) {
    f
      ..animeBolt(c + Offset(12 * u, -24), c + Offset(88 * u, -108), width: 15, life: .44)
      ..animeBolt(c + Offset(-10 * u, 24), c + Offset(-78 * u, 94), width: 14, life: .42);
    final by = f.scale, tone = f.p.accent, jig = rnd(-.08, .08);
    f.add(.36, (canvas, k, t) {
      final s = back(clamp01(t / .06)) * fall(k, .5);
      if (s < .08) return;
      for (final (x, y, a, l, w) in const [(-26.0, -32.0, -2.22, 34.0, 9.5), (-46.0, -24.0, -2.65, 22.0, 6.5), (68.0, -20.0, -.52, 26.0, 7.5), (76.0, -10.0, -.22, 18.0, 5.5), (30.0, 32.0, .92, 34.0, 9.5), (-60.0, 20.0, 2.65, 24.0, 6.8)]) {
        final from = c + Offset(x * u, y), way = polar(a + jig, l * s * by), side = polar(a + jig + pi / 2, w * .5 * s * by);
        canvas.drawPath(poly([from, from + way + side, from + way - side]), flat(tone));
      }
    }, loud: true);
  }

  /// It leans forward and everything flies past.
  void _rush(Offset c, double u) {
    const lean = -.17;
    front
      ..lines(c + Offset(-108 * u, 4), n: 8, dir: lean, len: 64, spread: 24, life: .36)
      ..lines(c + const Offset(-8, -34), n: 3, dir: lean, len: 74, spread: 8, life: .36)
      ..lines(c + const Offset(-8, 34), n: 3, dir: lean, len: 74, spread: 8, life: .36)
      ..shards(c + Offset(-96 * u, 22), n: 3, speed: 125, size: 5.5, dir: pi - .18, arc: .62, grav: 36, life: .44)
      ..sfx('shubaba', c + const Offset(-4, -72), or: c + const Offset(-4, 74), size: 122, rot: -.15, life: .58);
    final tone = colors.accent;
    front.add(.46, (canvas, k, t) {
      final s = back(clamp01(t / .08)) * fall(k, .55), line = pen(tone, 3.2 * s);
      if (s < .08) return;
      for (final y in const [-42.0, 32.0]) {
        for (var i = 0; i < 3; i++) {
          final at = c + Offset(56 * u + i * 16 + k * 14, y - i * 2.5 - k * 2.4);
          canvas.drawPath(
              Path()
                ..moveTo(at.dx - 4 * s, at.dy - 5 * s)
                ..lineTo(at.dx + 3 * s, at.dy)
                ..lineTo(at.dx - 4 * s, at.dy + 5 * s),
              line);
        }
      }
    });
  }

  /// A line of ink runs along under the pill and is eaten up from behind.
  void _scribble(Offset c, double u) {
    final half = 78 * u, y = c.dy + 38, p = colors, ph = rnd(tau), big = front.scale;
    front.add(.72, (canvas, k, t) {
      final head = out(clamp01(k / .62)), tail = inn(clamp01((k - .4) / .6));
      if (head - tail < .02) return;
      const n = 60;
      final line = [
        for (var i = 0; i <= n; i++)
          if (lerp(tail, head, i / n) case final q) Offset(c.dx - half + half * 2 * q, y + sin(q * 34 * u + ph) * 7 * big * (1 - q * .55) + sin(q * 5) * 3),
      ];
      canvas.drawPath(ribbon(line, (i) => (1.1 + 2.2 * sin(i / n * pi)) * big), flat(p.bare));
      if (head > .98) return;
      final tip = line.last;
      canvas
        ..translate(tip.dx, tip.dy)
        ..rotate(-.95 + sin(t * 40) * .12)
        ..scale(big);
      final nib = poly(const [Offset(0, 0), Offset(9, -4.5), Offset(34, -4.5), Offset(34, 4.5), Offset(9, 4.5)]);
      cel(canvas, nib, p, lw: 1.5, light: const Offset(0, -3), line: p.ink);
      canvas.drawPath(poly(const [Offset(0, 0), Offset(6, -3), Offset(6, 3)]), flat(p.ink));
    });
    for (final (i, x) in const [-.3, .25, .8].indexed) {
      after(.1 + i * .12, () => d.work == Work.writing ? front.drops(Offset(c.dx + half * x, y), n: 2, fan: .7, v: (50, 90), r: (1.8, 3), grav: 200, life: .4) : null);
    }
  }

  @override
  bool move(double dt) {
    _t += dt;
    for (final s in [_squash, _pop, _tilt, _hop, _mark, _part]) {
      s.step(dt);
    }
    final live = lively && _busy.contains(d.work) && _since < _awake;
    if (live) {
      _since += dt;
      final u = _u, s = box;
      if (s != null && _since > .5) _loop(dt, s.center(Offset.zero), u);
      if (_since >= _awake) _tilt.to = 0;
    }
    return live || ![_squash, _pop, _tilt, _hop, _mark, _part].every((s) => s.rests);
  }

  void _loop(double dt, Offset c, double u) {
    final rate = switch (d.work) { Work.thinking => 4.0, Work.reading => 6.5, Work.writing => 1.35, _ => 1.1 };
    if ((_next += dt * rate) < 1) return;
    _next -= 1;
    final side = stage.random.nextBool() ? 1.0 : -1.0;
    switch (d.work) {
      case Work.thinking:
        final zone = rnd(1);
        if (zone < .34) {
          front.pebble(c + Offset(rnd(-72, 72) * u, -24), size: rnd(6.8, 9.6), vy: -rnd(16, 26), life: .58, drift: 7);
        } else if (zone < .62) {
          front.pebble(c + Offset(rnd(-66, 66) * u, 25), size: rnd(6.4, 8.8), vy: -rnd(2, 6), life: .54, drift: 10);
        } else {
          rear.pebble(c + Offset(rnd(-72, 72) * u, 32), size: rnd(6.6, 9.2), vy: -rnd(28, 44), life: .64, drift: 6);
        }
        if (rnd(1) < .28) {
          front.puff(c + Offset(side * rnd(44, 72) * u, rnd(22, 28)), size: rnd(6.5, 9.2), n: 3, v: Offset(side * rnd(16, 26), -2), life: .54);
        } else if (rnd(1) < .4) {
          rear.puff(c + Offset(rnd(-70, 70) * u, rnd(18, 28)), size: rnd(9, 13), n: 4, v: Offset(rnd(-22, 22), -6), life: .66);
        }
      case Work.searching:
        final from = c + Offset(side * 84 * u, side * rnd(-24, -10));
        front
          ..kutsunaBolt(from, from + Offset(side * rnd(22, 34), rnd(-34, 34)), width: 5, jag: 8, branches: 0, life: .22)
          ..ticks(from, dir: side < 0 ? pi : 0, n: 2, r: 5, len: 10, life: .28);
        _squash.x = min(_squash.x, .95);
      case Work.reading:
        front.lines(c + Offset(-104 * u, rnd(-16, 20)), n: 2, dir: -.17, len: rnd(42, 62), spread: 12, life: .28);
        if (rnd(1) < .4) front.shards(c + Offset(-58 * u, 24), n: 1, speed: 95, size: 4.5, dir: pi - .2, arc: .5, grav: 30, life: .42);
      default:
        _scribble(c, u);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, part = d.part;
    final pill = staged(ListenableBuilder(
      listenable: frame,
      builder: (context, child) => Transform(
        transform: Matrix4.translationValues(0, _hop.x, 0)
          ..rotateZ(_tilt.x * pi / 180)
          ..scaleByDouble((1 + (1 - _squash.x) * .24) * _pop.x, _squash.x * _pop.x, 1, 1),
        alignment: Alignment.center,
        transformHitTests: false,
        child: child,
      ),
      child: Container(
        constraints: const BoxConstraints(minHeight: 46),
        decoration: mangaCard(c, colors, radius: 23, shadow: const Offset(3.5, 4)),
        child: CustomPaint(
          painter: FxPainter((canvas, size) => _fill(canvas, size, role.box(c)), frame),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 7, 20, 7),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              ListenableBuilder(listenable: frame, builder: (context, child) => Transform.rotate(angle: _swing, child: Transform.scale(scale: max(0, _mark.x), child: child)), child: _sign(c)),
              const SizedBox(width: 10),
              Flexible(child: Text(d.label, maxLines: 2, overflow: TextOverflow.ellipsis, style: T.titleM.copyWith(color: c.text, fontWeight: FontWeight.w700, height: 1.15))),
            ]),
          ),
        ),
      ),
    ));
    if (d.onTap case final tap?) return Touch(label: d.label, radius: 23, onTap: tap, onDown: (_) => _press(.8), onCancel: () => _press(1), onUp: (_) => _press(1), child: pill);
    return Semantics(container: true, liveRegion: true, label: d.label, value: part == null ? null : '${(part * 100).floor()}%', child: ExcludeSemantics(child: pill));
  }

  void _press(double to) {
    _squash.to = to;
    wake();
  }

  /// The glass looks left and right, the pencil scribbles.
  double get _swing => _since >= _awake || !lively ? 0 : switch (d.work) { Work.searching => sin(_t * 7) * .32, Work.writing => sin(_t * 22) * .16, _ => 0 };

  void _fill(Canvas canvas, Size size, Color tone) {
    if (_part.x < .005) return;
    canvas
      ..clipRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(21)))
      ..drawPath(poly([Offset.zero, Offset(size.width * _part.x + 7, 0), Offset(size.width * _part.x - 7, size.height), Offset(0, size.height)]), flat(tone));
  }

  Widget _sign(A4Colors c) {
    final tone = role == FxRole.listen ? c.listenText : role.main(c);
    final icon = switch (d.work) { Work.searching => A4Icons.search, Work.reading => A4Icons.bookOpen, Work.writing => A4Icons.pencil, _ => null };
    return icon != null ? A4Icon(icon, size: 21, color: tone) : CustomPaint(size: const Size(20, 20), painter: _Sign(d.work, tone, mangaInk(c, colors)));
  }
}

class _Sign extends CustomPainter {
  _Sign(this.work, this.tone, this.ink);
  final Work work;
  final Color tone, ink;

  @override
  void paint(Canvas c, Size s) {
    final mid = s.center(Offset.zero);
    switch (work) {
      case Work.thinking:
        c.drawCircle(mid, 7.5, flat(tone));
      case Work.asking:
        c
          ..drawPath(poly([mid + const Offset(-3.6, -10), mid + const Offset(3.6, -10), mid + const Offset(1.6, 3.5), mid + const Offset(-1.6, 3.5)]), flat(tone))
          ..drawCircle(mid + const Offset(0, 8), 2.7, flat(tone));
      case Work.done:
        c.drawPath(
            Path()
              ..moveTo(1, s.height * .52)
              ..lineTo(s.width * .37, s.height * .8)
              ..lineTo(s.width - 1, s.height * .2),
            pen(tone, 4.2));
      case Work.failed:
        c
          ..drawLine(const Offset(4, 4), const Offset(16, 16), pen(tone, 4))
          ..drawLine(const Offset(16, 4), const Offset(4, 16), pen(tone, 4));
      default:
        c.drawCircle(mid, 7, pen(ink, 2.6));
    }
  }

  @override
  bool shouldRepaint(_Sign old) => old.work != work || old.tone != tone || old.ink != ink;
}

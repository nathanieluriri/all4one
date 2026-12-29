import 'dart:math';

import '../kit.dart';
import 'toggle_poses.dart';

final mangaToggle = Control(
  Style.manga,
  'toggle',
  words: ['kachi'],
  skins: [Skin<ToggleData>(MangaToggle.new)],
  film: Film(
    (toy) => ToggleData(toy.on, onChanged: (v) => toy.on = v, label: 'Notifications', role: toy.role),
    acts: [...tap(.05, hold: .07), ...tap(1.9, hold: .07)],
    shots: const [0, .12, .22, .34, .5, .64, .8, 1.02, 1.6, 2.05, 2.2, 2.4],
    size: const Size(170, 170),
  ),
);

/// A switch whose flip is drawn by hand: the knob smears across with a torn tail, lands in a crown of water, and the
/// track floods. Off, the water drains. On is the filled accent, off the empty outline.
class MangaToggle extends StatefulWidget {
  const MangaToggle(this.data, {super.key});
  final ToggleData data;
  @override
  State<MangaToggle> createState() => _MangaToggleState();
}

const _onEnd = 48.0, _offEnd = 19.0, _onHit = 12.5, _offHit = 8.5;

/// One way across: which way, how far in drawings, and how fast.
class _Flip {
  _Flip(this.on, this.f, {this.seed = 0, this.from = 160, this.held = false});
  final bool on;
  final double seed, from;
  double f, rate = 1, k = 1;
  bool held;
  double get end => on ? _onEnd : _offEnd;
}

class _MangaToggleState extends State<MangaToggle> with FxControl {
  static const _box = Size(56, 32), _scale = .27;
  final _drawn = FxFrame();
  late _Flip _now = _Flip(widget.data.on, widget.data.on ? _onEnd : _offEnd);
  _Flip? _was;
  double _beat = 0;
  ValueNotifier<bool>? _row;

  @override
  FxRole get role => widget.data.role;
  bool get _still => _was == null && _now.rate > 0 && _now.f >= _now.end;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final row = widget.data.onChanged == null ? Pressed.of(context) : null;
    if (row == _row) return;
    _row?.removeListener(_pressed);
    _row = row?..addListener(_pressed);
  }

  void _pressed() => _row!.value ? _wind() : _unwind();

  @override
  void didUpdateWidget(MangaToggle old) {
    super.didUpdateWidget(old);
    if (old.data.on != widget.data.on) _flip(widget.data.on);
  }

  // The wind-up starts under the finger, so the dash leaves the moment it lifts.
  void _wind() {
    if (!lively || !_still) return;
    _now = _Flip(!_now.on, 0, seed: rnd(1000), held: true);
    wake();
  }

  void _unwind() {
    final n = _now;
    if (n.held) {
      after(.08, () {
        if (_now != n || !n.held) return;
        n
          ..held = false
          ..rate = -1;
        wake();
      });
    }
  }

  void _flip(bool on) {
    final n = _now;
    if (!lively) {
      _rest(on);
      return _drawn.next();
    }
    strike();
    if (n.held && n.on == on) {
      n.held = false;
    } else if (n.f < (n.on ? _onHit : _offHit)) {
      n.rate = n.on == on ? 1 : -1.5;
    } else {
      final from = n.on && n.f < 29 ? _floodTop(n.f) : 160.0;
      _was = _still ? null : n;
      _now = _Flip(on, 0, seed: rnd(1000), from: from);
      _beat = 0;
    }
    wake();
  }

  void _rest(bool on) {
    _now = _Flip(on, on ? _onEnd : _offEnd);
    _was = null;
    _beat = 0;
  }

  @override
  bool move(double dt) {
    if (!lively && !_still) {
      _rest(widget.data.on);
      _drawn.next();
      return false;
    }
    // Thirty drawings a second, whatever the screen does.
    for (_beat += dt * 30; _beat >= .97; _beat--) {
      final n = _now, was = n.f;
      n.f = min(n.held ? (n.on ? 3 : 1) : n.end, n.f + n.rate);
      if (n.f <= 0 && n.rate < 0) {
        final w = _was;
        _rest(!n.on);
        _was = w;
      }
      _land(n, was);
      if (_was case final w?) {
        w.f += 1;
        if (w.on) w.k -= .2;
        if (w.f >= w.end || w.k <= .01) _was = null;
      }
      _drawn.next();
    }
    return !_still && !(_now.held && _now.f >= (_now.on ? 3 : 1));
  }

  void _land(_Flip n, double was) {
    bool at(double f) => was < f && n.f >= f && n.rate > 0;
    if (n.on && at(13)) {
      Haptic.beat();
      shout(_box.center(Offset.zero));
    }
    if (n.on && at(17)) front.sfx('kachi', const Offset(34, -44), or: const Offset(34, 60), size: 68, rot: -.1, life: .62);
    if (!n.on && at(9)) {
      Haptic.tick();
      front.puff(const Offset(-3, 22), size: 5, n: 3, v: const Offset(-26, -6), life: .5);
    }
  }

  @override
  void dispose() {
    _row?.removeListener(_pressed);
    _drawn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data, change = d.onChanged, c = context.c, p = colors;
    final art = CustomPaint(size: _box, painter: _TogglePainter(this, _Dyes(c, p, role), _drawn));
    if (change == null) return art;
    return Touch(onTap: () => change(!d.on), onDown: (_) => _wind(), onCancel: _unwind, label: d.label, toggled: d.on, button: false, radius: 16, child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: art));
  }
}

/// What the parts of the drawing are painted with.
class _Dyes {
  _Dyes(A4Colors c, FxColors p, FxRole role)
      : ink = mangaInk(c, p),
        inner = p.ink,
        empty = c.dark ? c.surface2 : c.surface,
        full = role.main(c),
        card = p.fill,
        soft = p.shade,
        deep = p.deep,
        line = p.line,
        mark = p.bare,
        accent = p.accent;
  final Color ink, inner, empty, full, card, soft, deep, line, mark, accent;
}

class _TogglePainter extends CustomPainter {
  _TogglePainter(this.s, this.dyes, FxFrame drawn) : super(repaint: drawn);
  final _MangaToggleState s;
  final _Dyes dyes;

  @override
  void paint(Canvas canvas, Size size) {
    FxPainter.cost.start();
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2)
      ..scale(_MangaToggleState._scale)
      ..translate(-150, -230.75);
    _Drawing(canvas, dyes).draw(s._now, s._was);
    canvas.restore();
    FxPainter.cost.stop();
  }

  @override
  bool shouldRepaint(_TogglePainter old) => old.dyes.full != dyes.full || old.dyes.empty != dyes.empty || old.dyes.ink != dyes.ink;
}

// ---------------------------------------------------------------- from poses to lines

double _dice(double s) {
  final v = sin(s * 127.1 + 11.7) * 43758.5453;
  return v - v.floor();
}

double _soft(double t) => t * t * (3 - 2 * t);

double _table(double f, List<(double, double)> rows) {
  if (f <= rows.first.$1) return rows.first.$2;
  for (var i = 1; i < rows.length; i++) {
    if (f <= rows[i].$1) return lerp(rows[i - 1].$2, rows[i].$2, span(f, rows[i - 1].$1, rows[i].$1));
  }
  return rows.last.$2;
}

/// The pose at [f]: a smooth curve through the keyed ones, so that a finger of water that was rising keeps rising.
List<double> _key(List<Pose> rows, double f) {
  final n = rows.length - 1;
  if (f <= rows.first.$1) return rows.first.$2;
  if (f >= rows[n].$1) return rows[n].$2;
  var i = 0;
  while (f > rows[i + 1].$1) {
    i++;
  }
  final (fa, a) = rows[i];
  final (fb, b) = rows[i + 1];
  final p = i > 0 ? rows[i - 1] : null, q = i + 2 <= n ? rows[i + 2] : null;
  final h = fb - fa, u = (f - fa) / h, h1 = 2 * u * u * u - 3 * u * u + 1, h2 = u * u * u - 2 * u * u + u, h3 = 1 - h1, h4 = u * u * u - u * u;
  return [
    for (var j = 0; j < a.length; j++)
      h1 * a[j] + h3 * b[j] + h2 * (p != null ? (b[j] - p.$2[j]) / (fb - p.$1) * h : b[j] - a[j]) + h4 * (q != null ? (q.$2[j] - a[j]) / (q.$1 - fa) * h : b[j] - a[j]),
  ];
}

typedef _Dot = (Offset at, double along);

/// A rounded line through the points, sharp at the ones in [cut].
List<_Dot> _trace(List<double> p, [Set<int> cut = const {}]) {
  final n = p.length ~/ 2, res = <_Dot>[];
  Offset at(int i) => Offset(p[(i + n) % n * 2], p[(i + n) % n * 2 + 1]);
  for (var i = 0; i < n; i++) {
    final a = at(i), b = at(i + 1), z = cut.contains(i) ? a * 2 - b : at(i - 1), c = cut.contains((i + 1) % n) ? b * 2 - a : at(i + 2);
    final d1 = max(.05, (z - a).distance), d2 = max(.05, (a - b).distance), d3 = max(.05, (b - c).distance), s1 = sqrt(d1), s2 = sqrt(d2), s3 = sqrt(d3);
    final c1 = (b * d1 - z * d2 + a * (2 * d1 + 3 * s1 * s2 + d2)) / (3 * s1 * (s1 + s2)), c2 = (a * d3 - c * d2 + b * (2 * d3 + 3 * s3 * s2 + d2)) / (3 * s3 * (s3 + s2));
    for (var j = 0, m = (d2 / 4).ceil().clamp(2, 9); j < m; j++) {
      final t = j / m, r = 1 - t;
      res.add((a * (r * r * r) + c1 * (3 * r * r * t) + c2 * (3 * r * t * t) + b * (t * t * t), i + t));
    }
  }
  return res;
}

Path _path(List<_Dot> dots) => poly([for (final d in dots) d.$1]);

double _floodTop(double f) => _table(f, const [(25.5, 292), (26, 262), (27, 236), (28, 202), (29, 160)]);

const _teeth = {7, 8, 9, 11, 13, 14, 15, 0}, _tornTeeth = {2, 3, 7, 10, 11}, _crownCuts = {3, 5, 10, 14, 17, 22, 24};
const _fingers = [[12, 13, 14, 15, 16], [19, 20, 21], [24, 25, 26], [31, 32, 33], [38, 39, 40]];

/// The original paper is 300 by 325 with the switch round (150, 231). Ours is drawn at about a quarter of that, so its
/// lines are heavier.
class _Drawing {
  _Drawing(this.c, this.d);
  final Canvas c;
  final _Dyes d;
  static const _heavy = 1.35;
  static final _house = RRect.fromLTRBR(46.9, 183.4, 253.1, 278.1, const Radius.circular(47.6)), _inside = RRect.fromLTRBR(48.5, 185, 251.5, 276.5, const Radius.circular(46));

  /// Ink round a shape: heavier where it faces down, and lifting off the paper where [press] says so.
  void _ink(List<_Dot> pts, double w, Color color, {double Function(double along)? press, double seed = 0}) {
    var area = 0.0;
    for (var i = 0; i < pts.length; i++) {
      final a = pts[i].$1, b = pts[(i + 1) % pts.length].$1;
      area += a.dx * b.dy - b.dx * a.dy;
    }
    final turn = area > 0 ? 1 : -1;
    var lw = -1.0, run = 0.0;
    Path? path;
    void end() {
      if (path != null && lw > 0) c.drawPath(path!, pen(color, lw));
      path = null;
    }

    for (var i = 0; i <= pts.length; i++) {
      final a = pts[i % pts.length].$1, b = pts[(i + 1) % pts.length].$1, e = b - a, l = max(.001, e.distance);
      run += l;
      final down = turn * (e.dy * .35 - e.dx * .94) / l;
      final q = i == pts.length ? -2.0 : (w * _heavy * (.94 + .24 * down + .14 * sin(run * .09 + seed)) * (press?.call(pts[i % pts.length].$2) ?? 1) * 1.5).round() / 1.5;
      if (q == lw) {
        path?.lineTo(a.dx, a.dy);
        continue;
      }
      path?.lineTo(a.dx, a.dy);
      end();
      lw = q;
      if (q > 0) path = Path()..moveTo(a.dx, a.dy);
    }
    end();
  }

  /// One stroke of the pen from [a] to [b], bending through [m], thin at both ends.
  void _stroke(Offset a, Offset m, Offset b, double w, Color color) {
    const n = 12;
    final line = [for (var i = 0; i <= n; i++) if (i / n case final t) a * ((1 - t) * (1 - t)) + m * (2 * t * (1 - t)) + b * (t * t)];
    c.drawPath(ribbon(line, (i) => w * _heavy / 2 * pow(sin(pi * i / n), .75)), flat(color));
  }

  void _knob(double x, double y, double rx, double ry, double lw, [double shine = 0, double lean = 0]) {
    final oval = Rect.fromCenter(center: Offset(x, y), width: rx * 2, height: ry * 2);
    c
      ..drawOval(oval, flat(d.soft))
      ..save()
      ..clipPath(Path()..addOval(oval))
      ..drawOval(Rect.fromCenter(center: Offset(x - rx * .42, y - ry * .51), width: rx * 2.44, height: ry * 2.44), flat(d.card));
    c.restore();
    if (shine > .02) _glare(x - rx * .27, y - ry * .45, shine, -.66 + lean);
    c.drawOval(oval, pen(d.inner, lw * _heavy));
  }

  void _glare(double x, double y, double s, double turn) => c
    ..save()
    ..translate(x, y)
    ..rotate(turn)
    ..drawOval(Rect.fromCenter(center: Offset.zero, width: 27 * s, height: 11.6 * s), flat(d.soft))
    ..drawOval(Rect.fromCenter(center: Offset(-3.5 * s, -.4 * s), width: 9.2 * s, height: 5.4 * s), flat(d.card))
    ..restore();

  void _flipped(bool flip) {
    c.save();
    if (flip) {
      c
        ..translate(305.5, 0)
        ..scale(-1, 1);
    }
  }

  void _smear(double m, bool flip) {
    _flipped(flip);
    if (m < 5.5) {
      final s = _trace(torn, _tornTeeth), path = _path(s);
      c
        ..drawPath(path, flat(d.card))
        ..save()
        ..clipPath(path)
        ..drawPath(_path(_trace(const [58, 254, 72, 259, 88, 259, 112, 251, 134, 240, 160, 226, 175, 240, 150, 285, 60, 285], const {0, 5, 6, 7, 8})), flat(d.soft))
        ..restore();
      _ink(s, 3, d.inner);
    } else {
      final s = _trace(_key(smear, m), m > 11.5 ? const {} : _teeth), path = _path(s), h = _key(smearShade, m);
      for (final (row, w) in [(streakA, 3.4), (streakB, 3.2)]) {
        final q = _key(row, m);
        _stroke(Offset(q[0], q[1]), Offset(q[2], q[3]), Offset(q[4], q[5]), w, d.card);
      }
      c
        ..drawPath(path, flat(d.card))
        ..save()
        ..clipPath(path)
        ..drawPath(_path(_trace([...h, 262, 215, 262, 290, h[0] - 30, 290, h[0] - 26, h[1] + 9], const {0, 6, 7, 8, 9, 10})), flat(d.soft))
        ..restore();
      _ink(s, 2.5, d.inner, press: (i) => i > 15.55 || i < .02 ? .55 : 1, seed: m);
    }
    c.restore();
  }

  void _speed(double m, bool flip) {
    final s = span(m, 4.4, 12.6);
    if (s <= 0 || s >= 1) return;
    _flipped(flip);
    for (final (x, y, long, w, lag) in const [(80.0, 166.0, 92.0, 3.0, 0.0), (64.0, 172.6, 80.0, 2.5, .1), (96.0, 160.5, 56.0, 1.8, .2), (46.0, 291.0, 86.0, 3.0, .02), (66.0, 297.5, 80.0, 2.4, .12)]) {
      final t = span(s, lag, .86 + lag * .6);
      if (t <= 0 || t >= 1) continue;
      final head = x + long * (.55 + .6 * sqrt(t)), tail = x + long * .78 * t * t;
      _stroke(Offset(tail, y + .6), Offset((head + tail) / 2, y - .6), Offset(head, y - .4), w * 1.3 * min(1, 3.2 * (1 - t)), d.mark);
    }
    c.restore();
  }

  // ---------------------------------------------------------------- water

  static List<double> _pull(List<double> p, double k, double x, double y) => k >= 1 ? p : [for (final (i, v) in p.indexed) lerp(i.isOdd ? y : x, v, k)];

  (List<double>, List<double>) _crownAt(double f, double seed, double k) {
    var p = [..._key(crown, f)], s = [..._key(crownShade, f)];
    if (f > 25) {
      final t = f - 25;
      for (var i = 0; i < p.length; i += 2) {
        final under = 199 + pow(max(0.0, p[i] - 112), 1.6) * .045;
        p[i + 1] = lerp(p[i + 1], min(p[i + 1], under), .5 * t) + 9 * t * t;
        if (i > 24 && i < 86) p[i + 1] = lerp(p[i + 1], under + 9 * t * t, .62 * t);
      }
      s = _pull(s, 1 - t * .5, 150, 204 + 9 * t * t);
    }
    // Shaken a little, so that no two crowns are the same.
    final amp = 9 * span(f, 15, 18) * (1 - span(f, 22, 25));
    if (amp > 0) {
      for (final (j, ids) in _fingers.indexed) {
        for (final i in ids) {
          p[i * 2] += (_dice(seed + j * 3) - .5) * amp;
          p[i * 2 + 1] += (_dice(seed + j * 3 + 1) - .5) * amp * 1.5;
        }
      }
    }
    return (_pull(p, k, 178, 208), _pull(s, k, 178, 208));
  }

  static double _swellAt(double f, double x) => (x - 82 - 5.4 * (f - 25)) / _table(f, const [(25, 59), (31, 68), (38, 80)]) * tau;

  static double _swell(double f, double x) {
    final level = _table(f, const [(24, 247), (26, 244), (28, 246), (30, 244), (32, 243), (34, 248), (36, 255), (37, 262), (38, 272), (39, 290)]);
    final amp = _table(f, const [(24, 5.6), (25, 6.4), (27, 7.6), (30, 6.4), (32, 7), (34, 5), (36, 3), (38, 1.2)]);
    final th = _swellAt(f, x), tilt = _table(f, const [(24, 0), (28, 3), (31, -4), (34, 2), (37, 0)]);
    return level - amp * (cos(th) - .1 * cos(3 * th) - .13 * sin(2 * th)) - tilt * (x - 110) / 60;
  }

  /// Foam and body under a surface. [turn] says where a point is in its wave, so that the paint follows the crests.
  void _water(double Function(double x) top, double Function(double x) turn, double x0, double x1, {double foam = 10, required Color body, bool currents = true}) {
    const step = 5.0;
    Path under(double Function(double x) f) {
      final p = Path()..moveTo(x0, 300);
      for (var x = x0; x <= x1; x += step) {
        p.lineTo(x, f(x));
      }
      return p
        ..lineTo(x1, 300)
        ..close();
    }

    final half = pi / (turn(x0 + 1) - turn(x0));
    double lying(double x, double n) => lerp((top(x) + top(x + half)) / 2, top(x), n);
    double saw(double v) {
      final t = (v / tau) % 1;
      return t < .86 ? t / .86 : (1 - t) / .14;
    }

    c
      ..drawPath(under(top), flat(d.card))
      ..drawPath(under((x) {
        final t = turn(x), q = saw(t + 2.2);
        return lying(x, .86) + foam * (.52 + .22 * cos(t + .7) + .5 * q * q + .16 * saw(t * 3 + 1));
      }), flat(body));
    if (currents) {
      final s = ((277 - lying((x0 + x1) / 2, 0)) / 32).clamp(0.0, 1.3);
      void band(double from, double long, double drop, double thick, double n, Color color) {
        final w0 = ((turn(x0) - from) / tau).floor() - 1, w1 = ((turn(x1) - from) / tau).ceil();
        for (var w = w0; w <= w1; w++) {
          final a = x0 + (from + w * tau - turn(x0)) / pi * half, len = long * 2 * half;
          Offset at(int i, double side) {
            final u = i / 16, x = a + len * u;
            return Offset(x, lying(x, n) + foam + drop + (u - .5) * 2.4 + side * thick * (.86 + .28 * _dice(w * 5 + 40)) * pow(sin(pi * pow(u, .8)), .9));
          }

          c.drawPath(poly([for (var i = 0; i <= 16; i++) at(i, -.62), for (var i = 16; i >= 0; i--) at(i, .38)]), flat(color));
        }
      }

      band(1.1, .86, 11 * s, 11 * s, .62, d.deep);
      band(1.7, .5, 6.4 * s, 5 * s, .34, d.card);
    }
    final line = Path();
    for (var x = x0; x <= x1; x += step) {
      x == x0 ? line.moveTo(x, top(x)) : line.lineTo(x, top(x));
    }
    c.drawPath(line, pen(d.line, 2.1 * _heavy));
  }

  void _drops(List<List<double>> list, double f, double seed, double k, Offset from) {
    for (final (i, r) in list.indexed) {
      final [f0, x0, y0, fp, xp, yp, vx, down, size, fe, long] = r;
      if (f < f0 || f >= fe) continue;
      double j(int n) => _dice(seed + i * 7 + n) - .5;
      final s = span(f, f0, fp), t = max(0.0, f - fp), far = 1 - pow(1 - s, 4), high = 1 - pow(1 - s, 2.1);
      final at = Offset(lerp(x0, xp + j(1) * 12, far.toDouble()) + vx * t, lerp(y0, yp + j(2) * 12, high.toDouble()) + down * t * t);
      final q = size * 1.25 * (1 + j(3) * .3) * (.4 + .6 * span(f, f0, f0 + 3)) * pow(1 - span(f, fp + 1.5, fe + 1.4), .6) * (1 - span(f, fe - 2, fe)) * k;
      if (q < .7) continue;
      final e = long * (1 - .72 * span(f, fp - 1, fp + 8)), l = 1.12 + 1.5 * e;
      drop(c, at, (at - from).direction, q, _colors, lw: min(2.2, 1.1 + q * .13) * .75, tail: l);
    }
  }

  late final _colors = FxColors(d.card, d.soft, d.deep, d.line, d.accent, d.inner, d.card, d.deep);

  void _wedges(double f, double k) {
    final grow = _table(f, const [(11.4, 0), (12, .5), (13, 1.05), (14, .98), (15, 1), (26.4, 1)]) * k, go = pow(span(f, 26.4, 28.9), 1.4).toDouble();
    if (grow < .05 || go >= 1) return;
    for (final (i, r) in wedges.indexed) {
      final s = grow * (1 + .035 * const [0, 1, -1][(f ~/ 2 + i) % 3]), tip = Offset(r[0], r[1]), a = Offset.lerp(tip, Offset(r[2], r[3]), s)!, b = Offset.lerp(tip, Offset(r[4], r[5]), s)!, m = (a + b) / 2;
      c.drawPath(poly([Offset.lerp(tip, m, go)!, Offset.lerp(m, a, 1 - go)!, Offset.lerp(m, b, 1 - go)!]), flat(d.accent));
    }
  }

  void _arcs(double f, bool flip, [double shift = 0]) {
    for (final r in arcs) {
      final t = span(f + shift, r[7] - .6, r[8]);
      if (t <= 0 || t >= 1) continue;
      final grow = min(1.0, .5 + t * 2.4), o = 3 * t * (flip ? -1 : 1), up = r[3] < 220 ? -3 * t : 3 * t;
      Offset to(double x, double y) => Offset((flip ? 300 - x : x) + o, y + up);
      _stroke(to(lerp(r[2], r[0], grow), lerp(r[3], r[1], grow)), to(r[2], r[3]), to(lerp(r[2], r[4], grow), lerp(r[3], r[5], grow)), (r[6] + 1.4) * (1 - t * t * t), d.mark);
    }
  }

  void _glint(double f, double k) {
    final s = _table(f, const [(38.4, 0), (40, .55), (41, .85), (42, 1.06), (43, 1), (44, .86), (45, .6), (46, .3), (47, 0)]) * k * 1.3;
    if (s < .05) return;
    c
      ..save()
      ..translate(236, 168)
      ..rotate((1 - s) * .5 * (f < 42 ? -1 : 1))
      ..drawPath(spark(25 * s, wide: .88, waist: .064), pen(d.inner, 4 * s))
      ..drawPath(spark(25 * s, wide: .88, waist: .064), flat(d.accent))
      ..drawPath(spark(17 * s, wide: .82, waist: .06), flat(d.card))
      ..restore();
  }

  // ---------------------------------------------------------------- one drawing

  void draw(_Flip now, _Flip? was) {
    final f = now.f, sp = now.on ? now : (was != null && was.on ? was : null), dr = !now.on ? now : (was != null && !was.on ? was : null), k = sp != null && sp == was ? was!.k : 1.0, s = sp?.f ?? 0, wet = sp != null && s >= 11.6 && s < 39;
    final hit = now.on ? _table(f, const [(11.5, 0), (12, 2.6), (13, 1.6), (14, -1), (15, .4), (16, 0)]) : -_table(f, const [(8, 0), (9, 2.2), (10, -.8), (11, 0)]);
    final full = now.on && f >= 29, empty = !now.on && f >= 14.5;
    c
      ..save()
      ..translate(hit * 1.6, 0)
      ..drawRRect(_house, flat(d.empty))
      ..save()
      ..clipRRect(_inside)
      ..drawRect(const Rect.fromLTWH(40, 176, 224, 110), flat(full ? d.full : d.empty));
    if (dr != null && !empty && dr.f < 14.5) {
      final t = dr.f, y = t < 1.5 ? dr.from : lerp(dr.from, 296, pow(_soft(span(t, 1.5, 14)), .9).toDouble());
      if (y < 172) {
        c.drawRect(const Rect.fromLTWH(40, 176, 224, 110), flat(d.full));
      } else {
        double turn(double x) => (x + t * 12) / 64 * tau;
        _water((x) => y - 5.5 * cos(turn(x)) * span(t, 2, 5) * (1 - span(t, 8.6, 11.4)) + (x - 150) * .16 * sin(t * .52), turn, 44, 257, foam: 7, body: d.full);
      }
    }
    if (sp == now && s > 25.5 && s < 29) {
      final y = _floodTop(s);
      double turn(double x) => (x - s * 11) / 74 * tau;
      _water((x) => y - 5 * cos(turn(x)) + (150 - x) * .2, turn, 44, 257, foam: 4.5, body: d.full, currents: false);
    }
    List<_Dot>? wave_;
    final loose = wet && s >= 24;
    if (wet && !loose) {
      final p = [for (final (i, v) in _key(wave, s).indexed) i.isOdd ? v + (1 - k) * 46 : v, 214.0, 292.0, 40.0, 292.0];
      wave_ = _trace(p, const {0, 25, 26, 27});
      _ink(wave_, 4.4, d.line, press: (i) => i > 25 ? 0 : 1, seed: s);
    }
    c.restore();
    c.drawRRect(_house, pen(d.ink, 6.8 * _heavy));
    // All the ink goes down before the white does, so where two waters meet there is no line.
    final cr = sp != null && s >= 14.6 && s < 26 && k > .04 ? _crownAt(s, sp.seed, k) : null, cp = cr == null ? null : _trace(cr.$1);
    if (cp != null) {
      final gaps = [for (final (j, g) in const [17.4, 29.2, 42.0].indexed) g + 1.6 * (_dice(sp!.seed + j + (s ~/ 2) * 7) - .5)];
      _ink(cp, 4.5, d.line, press: (i) => i < .75 || i > 43 ? 0 : (i < 5.4 ? 1.45 : (gaps.any((g) => (i - g).abs() < .22) ? 0 : 1)), seed: sp!.seed + s ~/ 2);
    }
    c
      ..save()
      ..clipRRect(_inside);
    if (loose) _water((x) => _swell(s, x) + (1 - k) * 46, (x) => _swellAt(s, x), 44, 206, foam: _table(s, const [(25, 10), (32, 9.5), (36, 5), (38, 3)]), body: d.soft);
    if (wave_ != null) {
      final path = _path(wave_);
      c
        ..drawPath(path, flat(d.card))
        ..clipPath(path);
      if (s >= 12.6) {
        c.translate(0, (1 - k) * 46);
        for (final (row, cut) in const [(curlShade, {2, 0}), (floorShade, {0, 2, 3, 7, 8}), (knobShade, {0, 5, 6})]) {
          c.drawPath(_path(_trace(_key(row, s), cut)), flat(d.soft));
        }
      } else {
        c
          ..drawPath(_path(_trace(const [112, 251, 134, 250, 156, 257, 190, 262, 190, 290, 125, 290, 142, 264, 126, 255], const {0, 3, 4, 5, 6})), flat(d.soft))
          ..drawPath(_path(_trace(const [128, 279, 146, 271, 142, 264, 156, 260, 175, 264, 196, 279], const {0, 2, 5})), flat(d.deep));
      }
      if (s > 21.5) c.drawPath(_path(_trace(const [104, 279, 118, 269, 134, 270, 150, 267, 164, 271, 184, 279], const {0, 5})), flat(d.deep));
    }
    c.restore();
    if (cp != null) {
      final path = _path(cp);
      c
        ..drawPath(path, flat(d.card))
        ..save()
        ..clipPath(path)
        ..drawPath(_path(_trace(cr!.$2, _crownCuts)), flat(d.soft))
        ..restore();
    }
    if (now.on) {
      if (f < 5) {
        final r = _table(f, const [(0, 139), (1, 139.6), (2, 141.5), (3, 146), (4, 156)]) - 1, rx = (r - 54.5) / 2;
        _speed(f, false);
        _knob(54.5 + rx, 230.6, rx, 42.6 - .12 * (rx - 41.8), 3.1);
      } else if (f < _onHit) {
        _smear(f, false);
      } else {
        final q = _table(f, const [(12.5, .92), (13, .93), (14, 1.03), (15, .99), (16, 1), (30, 1), (31, .985), (32.5, 1.012), (34, .994), (36, 1)]), rx = 45.4 * q;
        _knob(254.4 - rx, 229.4, rx, 45.4 * (1 + (1 - q) * .35), 4.4, _table(f, const [(28, 0), (29, .7), (30, 1.08), (31, 1)]), .12 * sin((f - 30) * 1.3) * (1 - span(f, 31, 37)));
      }
    } else {
      if (f < 2) {
        final rx = _table(f, const [(0, 45.4), (1, 49), (2, 53)]), r = _table(f, const [(0, 254.4), (1, 252.6)]);
        _knob(r - rx, _table(f, const [(0, 229.4), (1, 230.6)]), rx, _table(f, const [(0, 45.4), (1, 42.4)]), _table(f, const [(0, 4.4), (1, 3.2)]), was != null ? 0 : 1 - f * .6);
      } else if (f < _offHit) {
        _smear(_table(f, const [(2, 5), (3, 6), (4, 7), (5, 8), (6, 9), (7, 10.4), (8, 11.6), (9, 12)]), true);
      } else {
        final q = _table(f, const [(8.5, .9), (9, .92), (10, 1.05), (11, .985), (12.5, 1)]), rx = 41.8 * q;
        _knob(54.5 + rx, 230.6, rx, 42.6 * (1 + (1 - q) * .3), 3.1);
      }
    }
    c.restore();
    now.on ? _speed(f, false) : _speed(_table(f, const [(1, 4.4), (2, 5), (6, 9), (9, 12.6)]), true);
    if (sp != null) {
      _drops(drops, s, sp.seed, k, const Offset(168, 214));
      _wedges(s, k);
      if (sp == now) _arcs(s, false);
      _glint(s, k);
    }
    if (!now.on) {
      _drops(offDrops, f, now.seed, 1, const Offset(96, 214));
      _arcs(f, true, 22);
    }
  }
}

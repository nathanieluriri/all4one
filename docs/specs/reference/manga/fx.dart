// Flat two-tone drawings with a dark line, thrown onto sheets that one clock moves on.
//
// Ported from Sakuga VFX, Copyright (c) 2026 Justin Finkelman, MIT licence. Names, arguments
// and numbers are those of its core.js, so its calls can be copied over.
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../theme/icon.dart' show parseSvgPath;
import '../theme/tokens.dart';
import 'words.dart';

// ---------------------------------------------------------------- colours

class FxColors {
  const FxColors(this.fill, this.shade, this.deep, this.line, this.accent, this.ink, this.word, this.edge, {this.night = false});
  final Color fill, shade, deep, line, accent, ink, word, edge;
  final bool night;

  /// For strokes that stand on the page by themselves: ink would vanish on a dark one.
  Color get bare => night ? accent : ink;
}

enum FxRole {
  read(
    FxColors(Color(0xFFF2F1F6), Color(0xFFA98BFF), Color(0xFF6E48DB), Color(0xFF2F1D66), Color(0xFFC9B5FF), Color(0xFF1E1640), Color(0xFFF2F1F6), Color(0xFF6E48DB), night: true),
    FxColors(Color(0xFFFFFFFF), Color(0xFFD3C4FF), Color(0xFFA98BFF), Color(0xFF4A2BA8), Color(0xFF6E48DB), Color(0xFF1E1640), Color(0xFF1E1640), Color(0xFFFFFFFF)),
  ),
  listen(
    FxColors(Color(0xFFFFF6E3), Color(0xFFFFC15C), Color(0xFFC47F17), Color(0xFF3A2604), Color(0xFFFFD58A), Color(0xFF3A2604), Color(0xFFFFF6E3), Color(0xFFC47F17), night: true),
    FxColors(Color(0xFFFFFDF6), Color(0xFFFFD58A), Color(0xFFF5A524), Color(0xFF7A4E08), Color(0xFFC47F17), Color(0xFF3A2604), Color(0xFF3A2604), Color(0xFFFFFFFF)),
  ),
  danger(
    FxColors(Color(0xFFFFF1F0), Color(0xFFFF7A7A), Color(0xFFC22F3A), Color(0xFF4A0F16), Color(0xFFFFB0AE), Color(0xFF3A0B11), Color(0xFFFFF1F0), Color(0xFFC22F3A), night: true),
    FxColors(Color(0xFFFFFFFF), Color(0xFFFFC4C2), Color(0xFFFF7A7A), Color(0xFF8E1D26), Color(0xFFD93A40), Color(0xFF3A0B11), Color(0xFF3A0B11), Color(0xFFFFFFFF)),
  ),
  done(
    FxColors(Color(0xFFEFFFF6), Color(0xFF5BD69B), Color(0xFF1F9A62), Color(0xFF0B3B25), Color(0xFFA8F0CB), Color(0xFF0B3B25), Color(0xFFEFFFF6), Color(0xFF1F9A62), night: true),
    FxColors(Color(0xFFFFFFFF), Color(0xFFB5EFD0), Color(0xFF5BD69B), Color(0xFF125C3A), Color(0xFF1F9A62), Color(0xFF0B3B25), Color(0xFF0B3B25), Color(0xFFFFFFFF)),
  );

  const FxRole(this._night, this._day);
  final FxColors _night, _day;
  FxColors colors(A4Colors c) => c.dark ? _night : _day;

  /// The app's own colour for this role, for the parts of a control that stay.
  Color main(A4Colors c) => switch (this) { read => c.accent, listen => c.listen, danger => c.error, done => c.success };
}

// ---------------------------------------------------------------- numbers

const tau = pi * 2;
double rnd(double a, [double? b]) => b == null ? stage.random.nextDouble() * a : a + stage.random.nextDouble() * (b - a);
double clamp01(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);
double lerp(double a, double b, double t) => a + (b - a) * t;
double inn(double t) => t * t * t;
double out(double t) => 1 - inn(1 - t);
double back(double t) => 1 + 2.70158 * inn(t - 1) + 1.70158 * (t - 1) * (t - 1);

/// 1 until [from], then down to 0 at the end of its life.
double fall(double k, double from) => 1 - inn(clamp01((k - from) / (1 - from)));

/// Chases [to], which may change at any time.
class Spring {
  Spring(this.x, this.k, this.d) : to = x;
  double x, to, v = 0;
  final double k, d;

  double step(double dt) {
    final n = (dt / .008).ceil(), h = dt / n;
    for (var i = 0; i < n; i++) {
      v += (k * (to - x) - d * v) * h;
      x += v * h;
    }
    return x;
  }

  bool get still => (x - to).abs() < .001 && v.abs() < .01;
}

// ---------------------------------------------------------------- the clock and the sheets

typedef Draw = void Function(Canvas c, double k, double t);

class _Cel {
  _Cel(this.life, this.draw);
  final double life;
  final Draw draw;
  double t = 0;
}

/// A sheet that drawings live on for a moment.
class FxLayer extends ChangeNotifier {
  final _live = <_Cel>[];
  bool get busy => _live.isNotEmpty;

  /// [draw] gets its age as a part of its life, from 0 to 1, and in seconds. It must depend on
  /// nothing else, because a frame can be painted twice or not at all.
  void add(double life, Draw draw) => _live.add(_Cel(life, draw));

  void step(double dt) {
    if (_live.isEmpty) return;
    for (final cel in _live) {
      cel.t += dt;
    }
    _live.removeWhere((cel) => cel.t >= cel.life);
    notifyListeners();
  }

  void paint(Canvas c, Size size) {
    for (final cel in _live) {
      c.save();
      cel.draw(c, cel.t / cel.life, cel.t);
      c.restore();
    }
  }
}

/// The one clock of all effects, and the sheet in front of the whole app.
class FxStage {
  final front = FxLayer();
  Random random = Random();
  double now = 0;

  /// Set while pictures or tests call [advance] themselves.
  bool manual = false;

  /// Set when the reader asked for less motion. Nothing is thrown then.
  bool calm = false;

  final _movers = <bool Function(double dt)>[];
  var _later = <(double, VoidCallback)>[];
  VoidCallback? _start;
  RenderBox? _box;

  void wake() {
    if (!manual) _start?.call();
  }

  /// Like a timer, but counted by this clock.
  void later(double seconds, VoidCallback run) {
    _later.add((now + seconds, run));
    wake();
  }

  /// An empty stage where the same things happen every time.
  void reset(int seed) {
    now = 0;
    random = Random(seed);
    _later = [];
    front._live.clear();
  }

  /// Where a point of a widget lies on the front sheet.
  Offset spot(BuildContext context, [Alignment at = Alignment.center]) {
    final box = context.findRenderObject()! as RenderBox;
    return box.localToGlobal(at.alongSize(box.size), ancestor: _box);
  }

  /// Moves everything on and answers whether it has to be called again.
  bool advance(double dt) {
    now += dt;
    final due = [for (final e in _later) if (e.$1 <= now) e]..sort((a, b) => a.$1.compareTo(b.$1));
    _later = [for (final e in _later) if (e.$1 > now) e];
    for (final (_, run) in due) {
      run();
    }
    var busy = false;
    for (final move in [..._movers]) {
      if (move(dt)) busy = true;
    }
    front.step(dt);
    return busy || front.busy || _later.isNotEmpty;
  }
}

final stage = FxStage();

/// Goes round the whole app, in the builder of the app widget, so that effects fly over every page and dialog.
class FxOverlay extends StatefulWidget {
  const FxOverlay({super.key, required this.child});
  final Widget child;
  @override
  State<FxOverlay> createState() => _FxOverlayState();
}

class _FxOverlayState extends State<FxOverlay> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  var _last = Duration.zero;

  @override
  void initState() {
    super.initState();
    stage._start = () {
      if (_ticker.isActive) return;
      _last = Duration.zero;
      _ticker.start();
    };
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) stage._box = context.findRenderObject() as RenderBox?;
    });
  }

  void _tick(Duration now) {
    // After a late frame the drawings go on from where they were instead of jumping ahead.
    final dt = min(.034, (now - _last).inMicroseconds / 1e6);
    _last = now;
    if (!stage.advance(dt)) _ticker.stop();
  }

  @override
  void dispose() {
    _ticker.dispose();
    stage
      .._start = null
      .._box = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    stage.calm = MediaQuery.disableAnimationsOf(context);
    return Stack(children: [
      widget.child,
      Positioned.fill(
        child: IgnorePointer(child: RepaintBoundary(child: CustomPaint(painter: FxPainter(stage.front.paint, stage.front)))),
      ),
    ]);
  }
}

/// Paints with a function, again whenever [moves] says so. No widget is built for a frame.
class FxPainter extends CustomPainter {
  FxPainter(this.draw, Listenable moves) : super(repaint: moves);
  final void Function(Canvas c, Size size) draw;

  /// The time spent in all paint calls.
  static final cost = Stopwatch();

  @override
  void paint(Canvas canvas, Size size) {
    cost.start();
    draw(canvas, size);
    cost.stop();
  }

  @override
  bool shouldRepaint(FxPainter old) => old.draw != draw;
}

/// Tells painters that something moved.
class FxFrame extends ChangeNotifier {
  void next() => notifyListeners();
}

/// Gives a control the clock and a sheet of its own to put behind its child.
mixin FxControl<W extends StatefulWidget> on State<W> {
  /// Counted in this control's own coordinates, while the front sheet covers the app.
  final behind = FxLayer();
  final frame = FxFrame();
  bool _moved = false;
  FxRole get role;
  FxColors get colors => role.colors(context.c);

  /// Moves the control on and answers whether it needs another frame.
  bool move(double dt);

  bool _move(double dt) {
    final busy = move(dt);
    if (busy || _moved) frame.next();
    _moved = busy;
    behind.step(dt);
    return busy || behind.busy;
  }

  @override
  void initState() {
    super.initState();
    stage._movers.add(_move);
  }

  @override
  void dispose() {
    stage._movers.remove(_move);
    behind.dispose();
    frame.dispose();
    super.dispose();
  }

  Fx get front => Fx(stage.front, colors);
  Fx get rear => Fx(behind, colors);
}

// ---------------------------------------------------------------- flat shapes

Paint flat(Color color) => Paint()..color = color;

/// Never ask for a width of 0: a canvas on the web draws nothing then, but here it is a hairline.
Paint pen(Color color, double width) => Paint()
  ..color = color
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

/// A two-tone shape: its line, its shade, and on top its light part, moved towards the light.
void cel(Canvas c, Path path, FxColors p, {double lw = 1.5, Offset light = const Offset(-2.1, -3), Color? fill, Color? shade, Color? line}) {
  c
    ..drawPath(path, pen(line ?? p.line, lw * 2))
    ..drawPath(path, flat(shade ?? p.shade))
    ..save()
    ..clipPath(path)
    ..translate(light.dx, light.dy)
    ..drawPath(path, flat(fill ?? p.fill))
    ..restore();
}

/// Circles melted into one cloud. The size of the first one sets how far the light part is moved.
void blob(Canvas c, List<(Offset, double)> lobes, FxColors p, {double lw = 1.5, double lx = -1, bool arcs = false, double deep = 1}) {
  final all = Path(), creases = Path();
  for (final (at, r) in lobes) {
    if (r > .3) all.addOval(Rect.fromCircle(center: at, radius: r));
    if (r > 3) creases.addArc(Rect.fromCircle(center: at, radius: r), -2.7, 2.2);
  }
  final r = lobes.first.$2 * deep;
  cel(c, all, p, lw: lw, light: Offset(lx * r * .2, -r * .26));
  if (arcs) c.drawPath(creases, pen(p.line, lw * .75));
}

/// A sparkle with four points round the origin.
Path spark(double r, {double wide = .72, double waist = .16}) {
  final q = r * waist, w = r * wide;
  return Path()
    ..moveTo(0, -r)
    ..quadraticBezierTo(q, -q, w, 0)
    ..quadraticBezierTo(q, q, 0, r)
    ..quadraticBezierTo(-q, q, -w, 0)
    ..quadraticBezierTo(-q, -q, 0, -r)
    ..close();
}

/// The impact frame, for an [ImageFiltered]: only two colours are left, and light and dark have changed places.
ui.ImageFilter impact(FxColors p) {
  const gain = 3.0, grey = [.2126 * gain, .7152 * gain, .0722 * gain, 0.0, (.5 - gain / 2) * 255];
  List<double> row(double light, double dark) => [dark - light, 0, 0, 0, light * 255];
  return ui.ImageFilter.compose(
    outer: ColorFilter.matrix([...row(p.fill.r, p.ink.r), ...row(p.fill.g, p.ink.g), ...row(p.fill.b, p.ink.b), 0, 0, 0, 1, 0]),
    inner: const ColorFilter.matrix([...grey, ...grey, ...grey, 0, 0, 0, 1, 0]),
  );
}

// ---------------------------------------------------------------- solids

typedef _P3 = (double, double, double);

class _Mesh {
  const _Mesh(this.points, this.faces);
  final List<_P3> points;
  final List<List<int>> faces;
}

const _cube = _Mesh(
  [(-1, -1, -1), (1, -1, -1), (1, 1, -1), (-1, 1, -1), (-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1)],
  [[0, 1, 2, 3], [4, 7, 6, 5], [0, 4, 5, 1], [2, 6, 7, 3], [0, 3, 7, 4], [1, 5, 6, 2]],
);
const _stump = _Mesh(
  [(-.64, -.82, -.64), (.64, -.82, -.64), (.64, -.82, .64), (-.64, -.82, .64), (-1.04, .92, -1.04), (1.04, .92, -1.04), (1.04, .92, 1.04), (-1.04, .92, 1.04)],
  [[0, 1, 2, 3], [4, 7, 6, 5], [0, 4, 5, 1], [1, 5, 6, 2], [2, 6, 7, 3], [3, 7, 4, 0]],
);
const _pyramid = _Mesh(
  [(.06, -1.25, .04), (-.98, .72, -.92), (.96, .72, -.92), (.96, .72, .94), (-.98, .72, .94)],
  [[1, 4, 3, 2], [0, 1, 2], [0, 2, 3], [0, 3, 4], [0, 4, 1]],
);

_P3 _turned(_P3 v, _P3 by) {
  var (x, y, z) = v;
  var (s, c) = (sin(by.$1), cos(by.$1));
  (y, z) = (y * c - z * s, y * s + z * c);
  (s, c) = (sin(by.$2), cos(by.$2));
  (x, z) = (x * c + z * s, z * c - x * s);
  (s, c) = (sin(by.$3), cos(by.$3));
  return (x * c - y * s, x * s + y * c, z);
}

_P3 _less(_P3 a, _P3 b) => (a.$1 - b.$1, a.$2 - b.$2, a.$3 - b.$3);
_P3 _cross(_P3 a, _P3 b) => (a.$2 * b.$3 - a.$3 * b.$2, a.$3 * b.$1 - a.$1 * b.$3, a.$1 * b.$2 - a.$2 * b.$1);

/// A turn that never shows a face straight on.
double _askew() => (stage.random.nextBool() ? 1 : -1) * rnd(.45, 1.05) + (stage.random.nextBool() ? 0 : pi);

/// A solid in flat tones, by how much light each face gets. [eye] is how far away the reader is,
/// for solids that come closer by [near].
void _solid(Canvas c, Offset at, _Mesh mesh, _P3 size, _P3 turn, FxColors p, double lw, {double eye = 0, double near = 0, bool accent = false}) {
  final v = [for (final q in mesh.points) _turned((q.$1 * size.$1, q.$2 * size.$2, q.$3 * size.$3), turn)];
  final seen = <(double, List<int>)>[];
  for (final f in mesh.faces) {
    final (nx, ny, nz) = _cross(_less(v[f[1]], v[f[0]]), _less(v[f[2]], v[f[0]]));
    var (mx, my, mz) = (0.0, 0.0, 0.0);
    for (final i in f) {
      mx += v[i].$1 / f.length;
      my += v[i].$2 / f.length;
      mz += v[i].$3 / f.length;
    }
    // The way the face looks: away from the middle of the solid.
    final l = sqrt(nx * nx + ny * ny + nz * nz) * (nx * mx + ny * my + nz * mz < 0 ? -1 : 1);
    final x = nx / l, y = ny / l, z = nz / l;
    // A solid without hollows needs no sorting by depth: the faces that look at the reader never overlap.
    if (eye > 0 ? z * (eye - mz - near) <= x * mx + y * my : z <= .04) continue;
    seen.add((-.52 * x - .68 * y + .52 * z, f));
  }
  if (seen.isEmpty) return;
  seen.sort((a, b) => b.$1.compareTo(a.$1));
  final n = seen.length, first = seen.first.$1;
  for (final (i, (light, f)) in seen.indexed) {
    final tone = accent
        ? (i == 0 ? p.fill : p.accent)
        : i == 0
            ? (light > (n == 1 ? .15 : n == 2 ? .05 : -.1) ? p.fill : p.shade)
            : n == 2
                ? (light < -.15 || first <= .05 ? p.deep : p.shade)
                : (i == n - 1 || light < -.25 ? p.deep : light > .36 ? p.fill : p.shade);
    final face = Path()
      ..addPolygon([
        for (final q in f) at + Offset(v[q].$1, v[q].$2) * (eye > 0 ? eye / max(46, eye - v[q].$3 - near) : 1),
      ], true);
    c
      ..drawPath(face, flat(tone))
      ..drawPath(face, pen(p.ink, lw));
  }
}

// ---------------------------------------------------------------- lettering

enum WordLook { solid, hollow, dotted }

/// A brushed word. Its outline is read once, and that takes about as long as a frame may: ask for it before it is needed.
class Word {
  Word._((double, double, String) from) : size = Size(from.$1, from.$2), path = parseSvgPath(from.$3);
  factory Word(String name) => _read[name] ??= Word._(words[name]!);
  static final _read = <String, Word>{};
  final Size size;
  final Path path;

  late final _dots = Float32List.fromList([
    for (var y = 0; y <= size.height; y += 22)
      for (var x = y % 44 / 4; x <= size.width; x += 22) ...[x, y.toDouble()],
  ]);

  /// Paints it round the origin, [width] wide.
  void paint(Canvas c, double width, FxColors p, [WordLook look = WordLook.solid]) {
    final solid = look == WordLook.solid, edge = solid ? p.edge : p.ink;
    c
      ..save()
      ..scale(width / size.width)
      ..translate(-size.width / 2, -size.height / 2)
      ..drawPath(path, pen(edge, size.width * .072))
      ..drawPath(path, flat(solid ? p.word : p.fill));
    if (look == WordLook.dotted) {
      c
        ..clipPath(path)
        ..drawRawPoints(ui.PointMode.points, _dots, pen(edge, 10.4));
    }
    c.restore();
  }
}

// ---------------------------------------------------------------- effects

/// Throws drawings onto a sheet in one set of colours.
class Fx {
  const Fx(this.layer, this.p);
  final FxLayer layer;
  final FxColors p;

  void add(double life, Draw draw) {
    if (stage.calm) return;
    layer.add(life, draw);
    stage.wake();
  }

  /// A little cloud that boils, drifts by [v] and shrinks away.
  void puff(Offset at, {int n = 5, double size = 13, Offset v = const Offset(0, -18), double life = .8, double spread = 1}) {
    final lobes = [
      (a: 0.0, d: 0.0, r: size, ph: 0.0, sp: 1.0),
      for (var i = 0; i < n; i++) (a: i / n * tau + rnd(.6), d: rnd(.25, .9) * size * spread, r: rnd(.55, 1) * size, ph: rnd(tau), sp: rnd(.6, 1.3)),
    ];
    add(life, (c, k, t) {
      final o = out(k), grow = back(clamp01(t / .22)) * fall(k, .55), mid = at + v * (o * life);
      blob(c, [
        for (final l in lobes) (mid + Offset.fromDirection(l.a + t * .9 * l.sp, l.d * (.5 + o * .9)) - Offset(0, o * 5 * l.sp), l.r * grow * (1 + sin(t * 9 + l.ph) * .05)),
      ], p, lx: .5, arcs: size > 6.5, deep: 1.5);
    });
  }

  /// A star that jumps out and is eaten up from inside.
  void burst(Offset at, {double r = 44, int spikes = 13, double life = .34}) {
    final tips = [for (var i = 0; i < spikes * 2; i++) i.isOdd ? rnd(.34, .5) : rnd(.75, 1.15)], turn = rnd(tau);
    final pins = [for (var i = 0; i < 8; i++) (a: i / 8 * tau + rnd(.5), l: rnd(1.25, 1.75), w: rnd(.03, .055))];
    Path star(double r, double by, double inner) => Path()
      ..addPolygon([
        for (final (i, m) in tips.indexed) at + Offset.fromDirection(turn + by + i / tips.length * tau, r * m * (i.isOdd ? inner : 1)),
      ], true);
    add(life, (c, k, t) {
      final R = r * out(clamp01(k / .3)), hollow = 1 + (1 - fall(k, .35)) * 1.3, from = R * .6 * min(1.9, hollow);
      final needles = Path(), big = star(R * 1.16, .19, hollow);
      for (final n in pins) {
        if (R * n.l > from) needles.addPolygon([at + Offset.fromDirection(n.a - n.w, from), at + Offset.fromDirection(n.a, R * n.l), at + Offset.fromDirection(n.a + n.w, from)], true);
      }
      c
        ..drawPath(needles, flat(p.accent))
        ..drawPath(big, flat(p.shade))
        ..drawPath(big, pen(p.line, 1.2));
      cel(c, star(R * .84, 0, hollow), p, lw: 1.4);
    });
  }

  /// Chips of stone that tumble and fall.
  void shards(Offset at, {int n = 7, double speed = 190, double size = 5, double life = .75, double dir = -pi / 2, double arc = pi, double grav = 420}) {
    for (var i = 0; i < n; i++) {
      final v = Offset.fromDirection(dir + rnd(-arc, arc) / 2, speed * rnd(.5, 1.15)), s = size * rnd(.85, 1.38), pick = rnd(1);
      final mesh = pick < .45 ? _pyramid : (pick < .8 ? _stump : _cube), wide = pick < .45 ? (1.05, 1.15, .92) : (1.08, .88, .92);
      final from = (_askew(), _askew(), rnd(tau)), spin = (rnd(-6.2, 6.2), rnd(-6.2, 6.2), rnd(-5, 5));
      add(life * rnd(.72, 1.04), (c, k, t) {
        final q = s * back(clamp01(t / .1)) * fall(k, .58), held = _onTwos(t);
        if (q < 1.2) return;
        _solid(c, at + v * t + Offset(0, grav * t * t), mesh, (q * wide.$1, q * wide.$2, q * wide.$3), _spun(from, spin, held), p, (q * .21).clamp(1.1, 1.85));
      });
    }
  }

  /// Blocks thrown at the reader: every fourth one is big and comes close.
  void cubes(Offset at, {int n = 12, double speed = 260, double size = 16, double life = .88, double grav = 380, double spread = 32}) {
    const eye = 200.0;
    const kinds = [(_cube, (1.0, 1.0, 1.0)), (_cube, (1.38, .76, .86)), (_cube, (.76, 1.35, .88)), (_stump, (1.05, .96, 1.02)), (_pyramid, (.95, 1.15, .92))];
    for (var i = 0; i < n; i++) {
      final big = i % 4 == 0, tiny = i % 4 == 3;
      final (mesh, wide) = kinds[big ? 0 : (tiny ? 4 : i % 5)];
      final way = Offset.fromDirection(i / n * tau + rnd(-.24, .24)), off = rnd(8, spread);
      final s = size * (big ? rnd(1.18, 1.56) : (tiny ? rnd(.46, .72) : rnd(.76, 1.08))) * .56;
      final v = speed * (big ? rnd(.75, 1.12) : (tiny ? rnd(1.05, 1.48) : rnd(.58, 1.12))), vz = big ? rnd(55, 92) : (tiny ? rnd(-25, 25) : rnd(-10, 42));
      final from = (_askew(), _askew(), rnd(tau)), spin = (rnd(-5.8, 5.8), rnd(-5.8, 5.8), rnd(-4.6, 4.6));
      final lasts = life * (big ? rnd(.88, 1.08) : rnd(.72, 1)), accent = i % 8 == 7;
      add(lasts, (c, k, t) {
        final g = back(clamp01(t / .1)) * fall(k, .62), q = s * g, near = vz * out(k);
        if (g < .08) return;
        final to = at + way * ((off + v * out(k) * lasts * .62) * (.72 + .28 * eye / max(70, eye - near))) + Offset(0, grav * t * t * .44);
        _solid(c, to, mesh, (q * wide.$1, q * wide.$2, q * wide.$3), _spun(from, spin, _onTwos(t)), p, max(1.25, 2.1 * min(1, g)), eye: eye, near: near, accent: accent);
      });
    }
  }

  /// Turning is drawn 16 times a second, like animation on paper, while the way through the air stays smooth.
  static double _onTwos(double t) => (t * 16).floor() / 16;
  static _P3 _spun(_P3 from, _P3 spin, double t) => (from.$1 + spin.$1 * t, from.$2 + spin.$2 * t, from.$3 + spin.$3 * t);

  void ring(Offset at, {double rx = 40, double ry = 12, double rot = 0, double life = .5, double w = 5, Color? color, Color? line}) => add(life, (c, k, t) {
        final s = .28 + out(k), lw = w * fall(k, .25), oval = Rect.fromCenter(center: Offset.zero, width: rx * s * 2, height: ry * s * 2);
        if (lw < .3) return;
        c
          ..translate(at.dx, at.dy)
          ..rotate(rot)
          ..drawOval(oval, pen(line ?? p.ink, lw + 3.2))
          ..drawOval(oval, pen(color ?? p.fill, lw));
      });

  /// Speed lines that run towards [dir].
  void lines(Offset at, {int n = 7, double dir = pi, double len = 46, double spread = 26, double life = .3, Color? color}) {
    final way = Offset.fromDirection(dir), side = Offset.fromDirection(dir + pi / 2);
    for (var i = 0; i < n; i++) {
      final from = at + side * rnd(-spread, spread), l = len * rnd(.5, 1.3), wait = rnd(.25), w = rnd(1.1, 2.6);
      add(life, (c, k, t) {
        final q = clamp01((k - wait) / (1 - wait)), lw = w * (1 - inn(q));
        if (q > 0 && lw > .2) c.drawLine(from + way * (l * inn(q) * 1.4), from + way * (l * (.2 + out(q) * 1.2)), pen(color ?? p.bare, lw));
      });
    }
  }

  /// Small wedges that point away from [at].
  void ticks(Offset at, {int n = 3, double r = 16, double len = 9, double dir = -.9, double life = .4, double fan = .42, Color? color}) => add(life, (c, k, t) {
        final from = r + len * 1.25 * (1 - fall(k, .4)), to = r + len * 1.25 * out(clamp01(k / .5)), half = .07 + 2.2 / (to + 8), path = Path();
        if (to - from < .6) return;
        for (var i = 0; i < n; i++) {
          final a = dir + (i - (n - 1) / 2) * fan;
          path.addPolygon([at + Offset.fromDirection(a, from), at + Offset.fromDirection(a - half, to), at + Offset.fromDirection(a + half, to)], true);
        }
        c.drawPath(path, flat(color ?? p.accent));
      });

  /// A ring of smoke that drifts by [v].
  void donut(Offset at, {double r = 20, Offset v = const Offset(30, -50), double life = 1, double tilt = -.25}) {
    final ph = rnd(tau);
    add(life, (c, k, t) {
      final s = r * back(clamp01(t / .22)) * fall(k, .6), mid = at + v * (out(k) * life);
      if (s < .03 * r) return;
      Offset edge(double a, double q) {
        final x = cos(a) * q, y = sin(a) * q * .52;
        return mid + Offset(x * cos(tilt) - y * sin(tilt), x * sin(tilt) + y * cos(tilt));
      }

      final path = Path()..fillType = PathFillType.evenOdd;
      for (final (part, bump) in [(1.0, .09), (.42 + .22 * k, .05)]) {
        path.addPolygon([for (var i = 0; i < 48; i++) edge(i / 48 * tau, s * part * (1 + bump * sin(i / 48 * tau * 9 + ph + t * 2)))], true);
      }
      cel(c, path, p, light: Offset(r * .06, -r * .2));
    });
  }

  /// Two arcs beside something that shakes. [dir] is 1 on its right and -1 on its left.
  void wob(Offset at, {double dir = 1, double r = 16, double life = .45}) => add(life, (c, k, t) {
        final w = 2.2 * (1 - k), path = Path();
        if (w < .2) return;
        for (final d in const [0, 7]) {
          path.addArc(Rect.fromCircle(center: at - Offset(dir * r, 0), radius: r + d + out(k) * 8), (dir > 0 ? 0 : pi) - .45, .9);
        }
        c.drawPath(path, pen(p.bare, w));
      });

  void kira(Offset at, {double r = 9, double life = .6, Color? color, Color? edge}) => add(life, (c, k, t) {
        final s = r * pow(sin(k * pi), .6), path = spark(s.toDouble());
        if (s < .4) return;
        c
          ..translate(at.dx, at.dy)
          ..rotate(sin(t * 3) * .18)
          ..drawPath(path, flat(color ?? p.accent))
          ..drawPath(path, pen(edge ?? p.accent, 1.6));
      });

  /// A word that pops up and trembles, [size] wide.
  void sfx(String name, Offset at, {double size = 68, double rot = -.12, double life = .95, double shake = .8, WordLook look = WordLook.solid}) {
    final word = Word(name), pop = SpringSimulation(const SpringDescription(mass: 1, stiffness: 520, damping: 17), .2, 1, 0);
    add(life, (c, k, t) {
      final s = pop.x(t) * fall(k, .85);
      if (s < .01) return;
      c
        ..translate(at.dx + sin(t * 31) * shake, at.dy + cos(t * 27) * shake)
        ..rotate(rot + sin(t * 6) * .03);
      word.paint(c, size * s, p, look);
    });
  }
}

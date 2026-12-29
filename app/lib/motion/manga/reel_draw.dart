import 'dart:math';
import 'dart:ui' as ui;

import '../kit.dart';

/// The big reel is drawn at this size and scaled.
const reelRim = 46.0;
const _well = 39.5, _hub = 12.0;

/// From the front disc to the one behind it.
const reelDepth = Offset(3, -9);

/// How far out the tape reaches when a part of it is wound up. Every minute takes the same area.
double reelWound(double part) => sqrt(lerp(_hub * _hub, (_well - 2.2) * (_well - 2.2), clamp01(part)));

/// The front disc: a rim, a hub, and three bars between them.
final Path _disc = () {
  Path round(double r) => Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: r));
  var p = Path.combine(PathOperation.difference, round(reelRim), round(_well));
  for (var i = 0; i < 3; i++) {
    final bar = Path()
      ..moveTo(6, -5.2)
      ..quadraticBezierTo(24, -2.2, _well + 2, -6.4)
      ..lineTo(_well + 2, 6.4)
      ..quadraticBezierTo(24, 2.2, 6, 5.2)
      ..close();
    p = Path.combine(PathOperation.union, p, bar.transform(Matrix4.rotationZ(i * tau / 3).storage));
  }
  return Path.combine(PathOperation.union, p, round(_hub));
}();

/// What was wound up: a line for each tenth, and between them the words, as small as they are from here.
final List<(Path, Path)> _rings = () {
  final by = Random(5);
  return [
    for (var m = 0; m < 10; m++)
      () {
        final words = Path(), edge = Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: reelWound((m + 1) / 10)));
        final r = (reelWound(m / 10) + reelWound((m + 1) / 10)) / 2, from = by.nextDouble() * tau;
        for (var a = 0.0; a < tau - 6 / r;) {
          final long = (3 + by.nextDouble() * 8) / r;
          words.addArc(Rect.fromCircle(center: Offset.zero, radius: r), from + a, min(long, tau - a - 3 / r));
          a += long + (by.nextDouble() < .2 ? 7 : 3.6) / r;
        }
        return (edge, words);
      }(),
  ];
}();
final Path _nut = Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: 7.5));

/// Paints a reel of [radius] round the origin, turned by [turn], with [part] of its tape on it. [fresh] is how far the
/// newest layer got round, from 0 to 1.
void paintReel(Canvas c, FxColors p, {required double radius, double turn = 0, required double part, double fresh = 1}) {
  final small = radius < 24, k = radius / reelRim, light = Offset.fromDirection(-2.2 - turn, small ? 5 : 3.6), wound = reelWound(part);
  // Small ones keep a line that can be seen.
  final lw = small ? 1.3 / k : 2.0, tape = p.night ? p.shade : p.deep, groove = p.night ? p.deep : p.accent;
  c
    ..save()
    ..scale(k)
    // A thick line with round ends is the outline of two discs and all between them.
    ..drawLine(Offset.zero, reelDepth, pen(p.line, reelRim * 2 + lw * 2.4))
    ..drawLine(Offset.zero, reelDepth, pen(p.deep, reelRim * 2));
  if (!small) {
    final tread = Path();
    for (var i = 0; i < 24; i++) {
      final at = Offset.fromDirection(turn + i * tau / 24, reelRim);
      if (at.dx * reelDepth.dx + at.dy * reelDepth.dy > 0) {
        tread
          ..moveTo(at.dx, at.dy)
          ..lineTo(at.dx + reelDepth.dx, at.dy + reelDepth.dy);
      }
    }
    c.drawPath(tread, pen(p.line, 1.6));
  }
  c
    ..drawCircle(Offset.zero, _well + 2, flat(p.line))
    ..drawCircle(Offset.zero, wound, flat(tape));
  if (small) {
    c.drawCircle(Offset.zero, wound, pen(p.fill, 2));
  } else {
    c
      ..save()
      ..rotate(turn);
    final full = (clamp01(part) * 10 + 1e-6).floor();
    for (var i = 0; i < full; i++) {
      c
        ..drawPath(_rings[i].$2, pen(groove, 1.3))
        ..drawPath(_rings[i].$1, pen(groove, 1));
    }
    c
      ..restore()
      ..drawArc(Rect.fromCircle(center: Offset.zero, radius: wound), pi / 2, tau * fresh, false, pen(p.fill, fresh < 1 ? 3 : 1.6));
  }
  c
    ..save()
    ..rotate(turn);
  cel(c, _disc, p, lw: lw, light: light);
  if (!small) {
    for (var i = 0; i < 3; i++) {
      c.drawCircle(Offset.fromDirection(pi / 3 + i * tau / 3, reelRim - 3.4), 1.5, flat(p.line));
    }
    cel(c, _nut, p, lw: 1, light: light * .8, fill: p.shade, shade: p.deep);
    for (var i = 0; i < 3; i++) {
      c.drawLine(Offset.zero, Offset.fromDirection(i * tau / 3, 4.6), pen(p.line, 2.4));
    }
  } else {
    c.drawCircle(Offset.zero, 5, flat(p.line));
  }
  c
    ..restore()
    ..restore();
}

/// The reel alone and at rest, for the bar and for when animations are off.
class StillReel extends StatelessWidget {
  const StillReel(this.part, {super.key, this.radius = 14, this.role = FxRole.listen});
  final double part, radius;
  final FxRole role;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size(radius * 2.2, radius * 2.3), painter: _Still((part * 200).round() / 200, radius, role.colors(context.c)));
}

class _Still extends CustomPainter {
  _Still(this.part, this.radius, this.colors);
  final double part, radius;
  final FxColors colors;

  @override
  void paint(Canvas c, Size size) {
    c.translate(size.width / 2 - reelDepth.dx / reelRim * radius / 2, size.height / 2 - reelDepth.dy / reelRim * radius / 2);
    // It has turned a little further each time it is looked at.
    paintReel(c, colors, radius: radius, part: part, turn: part * 9);
  }

  @override
  bool shouldRepaint(_Still old) => old.part != part || old.radius != radius || old.colors != colors;
}

// ---------------------------------------------------------------- the tape

/// Something that rides on the tape: a word, or a full stop that somebody lost there.
class Rider {
  Rider(this.word, this.at, {required this.first, required this.last});
  final String word;

  /// From where the reel touches the tape to the near end of the word.
  double at;
  final bool first, last;

  /// The letter that is gone.
  int? eaten;
  TextPainter? _text, _lit;
  double wide = 0, tall = 0;

  void lay(TextStyle style, Color lit) {
    if (_text != null) return;
    TextPainter make(TextStyle s) => TextPainter(text: TextSpan(text: word, style: s), textDirection: TextDirection.ltr)..layout();
    _text = make(style);
    if (lit != style.color) _lit = make(style.copyWith(color: lit));
    wide = _text!.width;
    tall = _text!.height;
  }

  Rect letter(int i) {
    final b = _text!.getBoxesForSelection(TextSelection(baseOffset: i, extentOffset: i + 1)).firstOrNull;
    return b == null ? Rect.zero : b.toRect();
  }

  void forget() {
    _text?.dispose();
    _lit?.dispose();
    _text = _lit = null;
  }
}

/// The words on their way to the reel. They stand on a thin tape that comes from the right.
class Tape {
  Tape(this.sentence);

  /// Gives the words of the sentence that comes next, or none when there is nothing to show.
  final List<String> Function() sentence;
  final riders = <Rider>[];

  /// Full stops that lie on it.
  final dots = <double>[];
  var _waiting = <String>[];
  double went = 0;

  /// The tape is there between these two distances from the reel.
  double from = double.infinity, to = double.infinity;

  /// Pulls the tape in and says whether a sentence has ended.
  bool pull(double by, double length, double u) {
    went += by;
    from = max(0, min(from, length) - by);
    for (final r in riders) {
      r.at -= by;
    }
    for (var i = 0; i < dots.length; i++) {
      dots[i] -= by;
    }
    dots.removeWhere((x) => x < 0);
    for (var guard = 0; guard < 60 && (riders.isEmpty || riders.last.at + riders.last.wide < length); guard++) {
      final fresh = _waiting.isEmpty;
      if (fresh) _waiting = [...sentence()];
      if (_waiting.isEmpty) break;
      final r = Rider(_waiting.removeAt(0), 0, first: fresh, last: _waiting.isEmpty)..lay(style, lit);
      r.at = riders.isEmpty ? max(from + 16 * u, length - 40 * u) : riders.last.at + riders.last.wide + (fresh ? 30 : 6) * u;
      riders.add(r);
    }
    var over = false;
    while (riders.isNotEmpty && riders.first.at + riders.first.wide < 22 * u) {
      final r = riders.removeAt(0)..forget();
      over |= r.last;
    }
    return over;
  }

  TextStyle style = const TextStyle();
  Color lit = const Color(0xFFFFFFFF);

  /// Takes other colours or another size of letters.
  void wear(TextStyle s, Color lit) {
    if (s == style && lit == this.lit) return;
    final gaps = [for (var i = 1; i < riders.length; i++) riders[i].at - riders[i - 1].at - riders[i - 1].wide], by = (s.fontSize ?? 1) / (style.fontSize ?? s.fontSize ?? 1);
    for (final r in riders) {
      r.forget();
    }
    style = s;
    this.lit = lit;
    for (final (i, r) in riders.indexed) {
      r.lay(s, lit);
      if (i > 0) r.at = riders[i - 1].at + riders[i - 1].wide + gaps[i - 1] * by;
    }
  }

  /// [nip] is where the reel touches the ground, [lift] how high it hangs over it. [beam] is lit up.
  void paint(Canvas c, Offset nip, double length, FxColors p, double t, double u, {double lift = 0, (double, double)? beam}) {
    final a = nip.dx + from, b = nip.dx + min(to, length), thick = 8 * u;
    if (a >= b) return;
    final band = Rect.fromLTRB(a, nip.dy - thick, b, nip.dy);
    c
      ..drawRect(band.inflate(1.6), flat(p.line))
      ..drawRect(band, flat(p.shade))
      ..drawRect(Rect.fromLTRB(a, nip.dy - 2.6 * u, b, nip.dy), flat(p.deep));
    if (from > 50 * u && to > length) {
      // Torn off.
      final torn = Path()..moveTo(a - 1, nip.dy - thick - 2);
      for (var i = 1; i <= 4; i++) {
        torn.lineTo(a + (i.isOdd ? 6 : 0) * u, nip.dy - thick - 2 + (thick + 4) * i / 4);
      }
      c.drawPath(torn, pen(p.line, 2.4 * u));
    }
    final hole = 14 * u;
    c.drawPoints(
      ui.PointMode.points,
      [for (var x = hole - went % hole; x < length; x += hole) if (nip.dx + x > a + 3 && nip.dx + x < b - 3) Offset(nip.dx + x, nip.dy - thick / 2 - u)],
      pen(p.line, 2.6 * u),
    );
    for (final x in dots) {
      final at = Offset(nip.dx + x, nip.dy - thick - 3 * u);
      if (at.dx < a || at.dx > b) continue;
      final flatter = _room(x, thick, u, lift);
      if (flatter > .1) c.drawOval(Rect.fromCenter(center: at, width: 7 * u, height: 7 * u * flatter), flat(lit));
    }
    final far = reelRim * u;
    for (final (i, r) in riders.indexed) {
      final left = nip.dx + r.at;
      if (left > b || left + r.wide < a) continue;
      final foot = nip.dy - thick + u - max(0, sin(t * 7 + i * 1.9)) * 1.6 * u, hole = r.eaten == null ? null : r.letter(r.eaten!);
      void word(double from, double wide, double tall) {
        c
          ..save()
          ..clipRect(Rect.fromLTRB(left + from, nip.dy - 80, left + from + wide, nip.dy + 4), doAntiAlias: false)
          ..translate(left, foot);
        if (tall != 1) c.scale(1, tall);
        c.translate(0, -r.tall);
        if (hole != null) c.clipRect(hole, clipOp: ui.ClipOp.difference);
        r._text!.paint(c, Offset.zero);
        if (beam != null && r._lit != null && beam.$1 < left + r.wide && beam.$2 > left) {
          c.clipRect(Rect.fromLTRB(beam.$1 - left, -4, beam.$2 - left, r.tall + 4));
          r._lit!.paint(c, Offset.zero);
        }
        c.restore();
      }

      // Where the reel comes down on a word, it is painted in thin slices, each pressed as flat as it has to be.
      for (var x = 0.0; x < r.wide;) {
        final d = r.at + x, near = d < far + 3, wide = near ? 2.5 : r.wide - x, room = near ? _room(d, thick, u, lift) : 1.0;
        if (room > .06) word(x, wide, room);
        x += wide;
      }
    }
  }

  /// How tall a letter can still be, [d] away from where the reel touches the tape.
  static double _room(double d, double thick, double u, double lift) {
    final r = reelRim * u;
    return d < 0 ? 0 : d >= r ? 1 : clamp01((r - sqrt(max(0, r * r - d * d)) + lift - thick) / (15 * u));
  }

  void dispose() {
    for (final r in riders) {
      r.forget();
    }
  }
}

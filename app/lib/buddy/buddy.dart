import 'dart:math';

import 'package:flutter/widgets.dart';

import '../theme/icon.dart';
import '../theme/tokens.dart';
import 'shapes.g.dart';

enum Species { silk, pip, inko, tako, lumen }

Species speciesOf(String name) => Species.values.firstWhere((s) => s.name == name, orElse: () => Species.silk);

/// One leg at the size it has next to 24 px text, measured from the middle of
/// the body.
class Leg {
  const Leg(this.hip, this.rest, this.upper, this.lower, this.bend, this.group);
  final Offset hip, rest;
  final double upper, lower, bend;
  final int group;
}

const _silk = [
  Leg(Offset(6, -3.2), Offset(32.8, -12), 22.2, 12.9, -1, 0),
  Leg(Offset(3.9, -5.5), Offset(13.8, -12), 11.1, 7.2, -1, 1),
  Leg(Offset(-4.9, -5.5), Offset(-16.7, -12), 11.2, 7.3, 1, 0),
  Leg(Offset(-7.1, -3.3), Offset(-37.9, -12), 22.4, 13.1, 1, 1),
  Leg(Offset(6.1, 3), Offset(31.8, 12.1), 22.2, 11.8, 1, 1),
  Leg(Offset(3.9, 5.4), Offset(18.5, 12.3), 10.5, 6.7, 1, 0),
  Leg(Offset(-4.9, 5.3), Offset(-17.6, 12.1), 10.3, 6.4, -1, 1),
  Leg(Offset(-7.1, 3), Offset(-35.8, 12.2), 22.3, 11.9, -1, 0),
];

/// On the player's rail there is more room above and below.
const _silkRail = [
  Leg(Offset(9, -9.2), Offset(36.6, -13), 12.7, 20.5, 1, 0),
  Leg(Offset(1.6, -8.6), Offset(12.6, -20.6), 6.6, 12.3, 1, 1),
  Leg(Offset(1.6, -8.6), Offset(-10.4, -20.6), 6.6, 13.2, -1, 0),
  Leg(Offset(-7.6, -11), Offset(-34.4, -12.6), 11, 20.4, -1, 1),
  Leg(Offset(9, 9.2), Offset(36.6, 13), 12.7, 20.5, -1, 1),
  Leg(Offset(1.6, 8.6), Offset(12.6, 20.6), 6.6, 12.3, -1, 0),
  Leg(Offset(1.6, 8.6), Offset(-10.4, 20.6), 6.6, 13.2, 1, 1),
  Leg(Offset(-7.6, 11), Offset(-34.4, 12.6), 11, 20.4, 1, 0),
];

const _pip = [
  Leg(Offset(7.3, -1.7), Offset(26, -3.3), 9.2, 13.2, -1, 0),
  Leg(Offset(7.3, 1.6), Offset(24.4, 2.1), 9.2, 11.3, 1, 1),
  Leg(Offset(-15.9, -1.4), Offset(-26.2, -2.8), 8.6, 10.5, 1, 1),
  Leg(Offset(-15.4, 1), Offset(-23.2, 1.7), 8.4, 10.4, -1, 0),
];

List<Leg> legsOf(Species s, {bool rail = false}) => switch (s) {
      Species.silk => rail ? _silkRail : _silk,
      Species.pip => _pip,
      _ => const [],
    };

/// Everything needed to draw a buddy at one moment. Feet are measured from the
/// body, at text size 24.
class Pose {
  Pose(this.species, {this.travel = 0, this.time = 0, this.moving = 0, this.rail = false, List<Offset>? feet})
      : feet = feet ?? [for (final l in legsOf(species, rail: rail)) l.rest];
  final Species species;
  final bool rail;
  double travel, time, moving;
  List<Offset> feet;
}

Offset _knee(Offset hip, Offset foot, double a, double b, double bend) {
  final d = foot - hip;
  final len = d.distance.clamp(.01, a + b - .01);
  final along = (a * a - b * b + len * len) / (2 * len);
  final h = sqrt(max(0, a * a - along * along));
  final u = d / d.distance;
  return hip + u * along + Offset(-u.dy, u.dx) * -h * bend;
}

final _tail = parseSvgPath(pipTail);
final _arms = [for (final (_, path) in takoArms) parseSvgPath(path)];

/// Draws [p] around the origin, facing right. [ring] leaves a thin gap around
/// the body where it lies over something, as on the player's rail.
void paintBuddy(Canvas c, Pose p, A4Colors colors, {Color? ring}) {
  final body = Paint()..color = colors.listen;
  final dark = Paint()..color = Dye.amber700;
  final paper = Paint()..color = Dye.paper;
  final ink = Paint()..color = Dye.ink;
  void ball(double x, double y, double w, double h, Paint f) => c.drawOval(Rect.fromCenter(center: Offset(x, y), width: w, height: h), f);
  void eye(double x, double y, double d) {
    ball(x, y, d, d, paper);
    ball(x + d * .22, y - d * .02, d * .55, d * .55, ink);
  }

  void cut(double x, double y, double w, double h) {
    if (ring != null) ball(x, y, w + 4, h + 4, Paint()..color = ring);
  }

  void bone(Offset a, Offset b, double w, [Paint? f]) => c.drawLine(
      a,
      b,
      Paint()
        ..color = (f ?? body).color
        ..strokeWidth = w
        ..strokeCap = StrokeCap.round);

  final legs = legsOf(p.species, rail: p.rail);
  final sway = sin(p.travel * .22);
  switch (p.species) {
    case Species.silk:
      for (final (i, l) in legs.indexed) {
        final reach = l.upper + l.lower - .3, d = p.feet[i] - l.hip;
        final foot = d.distance > reach ? l.hip + d / d.distance * reach : p.feet[i], k = _knee(l.hip, foot, l.upper, l.lower, l.bend);
        bone(l.hip, k, 2.25);
        bone(k, foot, 1.8);
      }
      cut(-8, -.1, 22.5, 19.5);
      ball(-8, -.1, 22.5, 19.5, body);
      ball(-9.6, -.2, 7.8, 6.6, dark);
      cut(7, -.2, 15, 13.8);
      ball(7, -.2, 15, 13.8, body);
      eye(8.5, -2.9, 5.7);
      eye(11.8, 1.6, 4.8);
    case Species.pip:
      c
        ..save()
        ..translate(-23, 2)
        ..rotate(sway * .12 * p.moving)
        ..translate(-43.6, -8.8)
        ..scale(.677)
        ..drawPath(_tail, body)
        ..restore();
      for (final (i, l) in legs.indexed) {
        final reach = l.upper + l.lower - .3, d = p.feet[i] - l.hip;
        final foot = d.distance > reach ? l.hip + d / d.distance * reach : p.feet[i], k = _knee(l.hip, foot, l.upper, l.lower, l.bend);
        bone(l.hip, k, 3.9);
        bone(k, foot, 3.1);
        final d2 = foot - k, a = atan2(d2.dy, d2.dx);
        for (final fan in const [-.55, 0.0, .55]) {
          ball(foot.dx + cos(a + fan) * 4.8, foot.dy + sin(a + fan) * 4.8, 4.5, 4.5, body);
        }
      }
      cut(-4.6, -.1, 37.2, 16.4);
      ball(-4.6, -.1, 37.2, 16.4, body);
      for (final x in const [-13.5, -4.6, 4.4]) {
        ball(x, -.1, 4.2, 4.2, dark);
      }
      cut(19.2, -.1, 20.8, 15.5);
      ball(19.2, -.1, 20.8, 15.5, body);
      eye(22.2, -4.5, 6);
      eye(22.2, 4.4, 6);
    case Species.inko:
      // An inchworm: the back catches up as the arch rises, then the front reaches.
      final arch = (.55 + .45 * cos(p.travel * .3)) * 9;
      final half = 21.4 + (9 - arch) * .55;
      double top(double t) => -sin(t * pi) * arch;
      final head = Offset(half + 5, 1 + top(.96) * .3);
      for (var i = 0; i < 8; i++) {
        final t = i / 7;
        ball(-half + t * half * 2, 3.8 + top(t), 9.1, 9.1, body);
      }
      cut(head.dx, head.dy + 1, 11.4, 11.4);
      ball(head.dx, head.dy + 1, 11.4, 11.4, body);
      for (final x in const [.7, 3.3]) {
        ball(head.dx + x, head.dy + 1.2, 3.4, 3.4, paper);
        ball(head.dx + x + .5, head.dy + 1.5, 1.9, 1.9, ink);
        c.drawCircle(
            Offset(head.dx + x, head.dy + 1.2),
            2.15,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = .9
              ..color = Dye.ink);
      }
    case Species.tako:
      final bob = sin(p.time * 2.2) * .5;
      c
        ..save()
        ..translate(0, bob);
      for (var i = 0; i < 8; i++) {
        final ((x, y), _) = takoArms[i % 4];
        final turn = sin(p.time * 3 + i * 1.3) * (.05 + .1 * p.moving);
        c
          ..save()
          ..scale(i < 4 ? 1 : -1, 1)
          ..rotate(turn)
          ..translate(x, y - 2)
          ..drawPath(_arms[i % 4], body)
          ..restore();
      }
      cut(0, -2, 18.8, 15.2);
      ball(0, -2, 18.8, 15.2, body);
      ball(-2.6, -6.2, 4.5, 3, Paint()..color = Dye.amber500);
      ball(-3.2, -1.2, 4.1, 3.8, paper);
      ball(-2.8, -1.1, 2.2, 2.1, ink);
      ball(3.2, -1.2, 4.1, 3.8, paper);
      ball(3.6, -1.1, 2.2, 2.1, ink);
      c.restore();
    case Species.lumen:
      final beat = .62 + .38 * sin(p.time * (14 + 10 * p.moving)).abs();
      final glow = .28 + .14 * (sin(p.time * 2.4) * .5 + .5);
      c
        ..save()
        ..translate(0, sin(p.time * 2.8) * 1.1);
      ball(-12.5, 1, 16.2, 16.2, Paint()..color = colors.listen.withValues(alpha: glow));
      void wing(double x, double y, double turn) {
        c
          ..save()
          ..translate(x, y)
          ..rotate(turn)
          ..scale(1, beat);
        ball(6.5, -3.85, 13, 7.7, Paint()..color = Dye.paper.withValues(alpha: .85));
        c.restore();
      }

      wing(-9.6, 5.5 - 6.4 * .4, -32 * pi / 180 - .4);
      wing(2.6, -2.6, 32 * pi / 180 - .5);
      ball(-12.5, 1, 11.2, 11.2, Paint()..color = Dye.amber300);
      ball(0, 1.6, 14.4, 8.1, dark);
      ball(10, 1.2, 6.9, 6.9, dark);
      ball(11.2, .6, 3.2, 3.2, paper);
      ball(11.6, .7, 1.7, 1.7, ink);
      c.restore();
  }
}

class _Foot {
  Offset at = Offset.zero, from = Offset.zero, to = Offset.zero;
  double t = 1;
  bool get stepping => t < 1;
}

/// Moves a buddy after a target: the body eases along, planted feet step when
/// they fall behind, half of them at a time.
class Walker extends ChangeNotifier {
  Walker(this.species, {this.rail = false}) {
    _feet = [for (final _ in legsOf(species, rail: rail)) _Foot()];
    pose = Pose(species, rail: rail);
  }

  final Species species;
  final bool rail;
  late final List<_Foot> _feet;
  late final Pose pose;
  Offset at = Offset.zero;
  double scale = 1;
  bool shown = false;

  Offset _dropFrom = Offset.zero;
  double _drop = 1;

  /// The nearest ink above and below a point, or null where there is none.
  double? Function(double x, {required bool above})? ink;

  void place(Offset p) {
    at = p;
    _drop = 1;
    for (final (i, l) in legsOf(species, rail: rail).indexed) {
      _feet[i]
        ..at = _rest(l)
        ..t = 1;
    }
    _settle();
    shown = true;
    notifyListeners();
  }

  void hide() {
    if (!shown) return;
    shown = false;
    notifyListeners();
  }

  Offset _rest(Leg l, [double lead = 0]) {
    final x = at.dx + l.rest.dx * scale + lead;
    var y = at.dy + l.rest.dy * scale;
    final up = l.rest.dy < 0, stop = species == Species.silk ? 3.0 : 4.0;
    final edge = ink?.call(x, above: up);
    if (edge != null) y = up ? max(y, edge + stop * scale) : min(y, edge - stop * scale);
    return Offset(x, y);
  }

  void _settle() {
    pose.feet = [for (final f in _feet) (f.at - at) / scale];
  }

  /// [target] is where the body should be. [dt] is in seconds.
  void step(double dt, Offset target) {
    if (dt <= 0) return;
    if (!shown) return place(target);
    pose.time += dt;
    final before = at;
    if ((target.dy - at.dy).abs() > 6 && _drop >= 1) {
      _dropFrom = at;
      _drop = 0;
    }
    if (_drop < 1) {
      // Over to the start of the next line.
      _drop = min(1, _drop + dt / .3);
      at = Offset.lerp(_dropFrom, target, Curves.easeInOut.transform(_drop))!;
      for (final (i, l) in legsOf(species, rail: rail).indexed) {
        _feet[i]
          ..at = Offset.lerp(_feet[i].at, _rest(l), min(1, dt * 14 + (_drop >= 1 ? 1 : 0)))!
          ..t = 1;
      }
      pose.moving = 1;
    } else {
      at = Offset(at.dx + (target.dx - at.dx) * (1 - exp(-dt / .09)), at.dy + (target.dy - at.dy) * (1 - exp(-dt / .05)));
      final v = (at.dx - before.dx) / dt;
      pose
        ..travel += (at.dx - before.dx).abs() / scale
        ..moving = pose.moving + ((v.abs() > 4 * scale ? 1 : 0) - pose.moving) * min(1, dt * 8);
      final legs = legsOf(species, rail: rail);
      final idle = !_feet.any((f) => f.stepping);
      double behind(int i) {
        final hip = at + legs[i].hip * scale;
        final far = (_feet[i].at - hip).distance > (legs[i].upper + legs[i].lower) * scale * .99;
        return (_feet[i].at - _rest(legs[i])).distance / scale + (far ? 6 : 0);
      }

      if (idle && legs.isNotEmpty) {
        var worst = 0;
        for (var i = 1; i < legs.length; i++) {
          if (behind(i) > behind(worst)) worst = i;
        }
        if (behind(worst) > 7) {
          for (final (i, l) in legs.indexed) {
            if (l.group != legs[worst].group || behind(i) < 2.5) continue;
            _feet[i]
              ..from = _feet[i].at
              ..to = _rest(l, (v * .1).clamp(-9 * scale, 9 * scale))
              ..t = 0;
          }
        }
      }
      for (final (i, l) in legs.indexed) {
        final f = _feet[i];
        if (!f.stepping) continue;
        f.t = min(1, f.t + dt / .12);
        final lift = sin(f.t * pi) * 4 * scale * (l.rest.dy < 0 ? 1 : -1);
        f.at = Offset.lerp(f.from, f.to, Curves.easeOut.transform(f.t))!.translate(0, lift);
      }
    }
    _settle();
    notifyListeners();
  }

  Rect get bounds => Rect.fromCenter(center: at, width: 84 * scale, height: 30 * scale);
}

/// The buddy as the picker shows it, standing free of any text.
class BuddyPicture extends StatelessWidget {
  const BuddyPicture(this.species, {super.key, this.size = 68});
  final Species species;
  final double size;
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _Portrait(species, context.c));
}

class _Portrait extends CustomPainter {
  _Portrait(this.species, this.colors);
  final Species species;
  final A4Colors colors;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 68);
    final color = {
      'a': colors.listen, 'b': colors.dark ? Dye.amber500 : Dye.amber700, 'd': Dye.amber700, 'p': Dye.paper, 'i': Dye.ink, 't': Dye.amber300,
      'w': (colors.dark ? Dye.paper : Dye.amber300).withValues(alpha: .4), 'g': colors.listen.withValues(alpha: .35), //
    };
    if (species == Species.tako) {
      for (final (x, y, d) in takoPortraitArms) {
        final arm = parseSvgPath(d).shift(Offset(x, y));
        canvas
          ..drawPath(arm, Paint()..color = color['a']!)
          ..save()
          ..translate(68, 0)
          ..scale(-1, 1)
          ..drawPath(arm, Paint()..color = color['a']!)
          ..restore();
      }
    }
    if (species == Species.pip) {
      canvas
        ..save()
        ..translate(pipPortraitTail.$1, pipPortraitTail.$2)
        ..scale(.3377)
        ..drawPath(_tail, Paint()..color = color['a']!)
        ..restore();
    }
    for (final (kind, x, y, w, h, turn, c) in portraits[species.name]!) {
      canvas
        ..save()
        ..translate(x, y)
        ..rotate(turn * pi / 180);
      final box = Rect.fromLTWH(0, 0, w, h), paint = Paint()..color = color[c]!;
      switch (kind) {
        case 'R':
          canvas.drawRRect(RRect.fromRectAndRadius(box, Radius.circular(h / 2)), paint);
        case 'S':
          canvas.drawOval(box.deflate(.32), paint
            ..style = PaintingStyle.stroke
            ..strokeWidth = .64);
        default:
          canvas.drawOval(box, paint);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Portrait old) => old.species != species || old.colors != colors;
}

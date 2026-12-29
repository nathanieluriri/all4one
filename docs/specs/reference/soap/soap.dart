import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

/// Seconds. A ticker drives it in the app, pictures and tests step it by hand.
class SoapClock extends ChangeNotifier {
  double now = 0;

  void advance(double dt) {
    now += dt;
    notifyListeners();
  }
}

/// One circle or rounded rectangle of film. Up to six of them melt together.
@immutable
class SoapShape {
  const SoapShape(this.center, this.half, this.radius, {this.glow = .4, this.nm = 0, this.wobble = 0});
  SoapShape.circle(this.center, this.radius, {this.glow = .4, this.nm = 0, this.wobble = 0}) : half = Size(radius, radius);

  final Offset center;
  final Size half;
  final double radius;

  /// 0 is a pale resting bubble, 1 the chosen one.
  final double glow;

  /// Extra thickness in nanometres: shifts the colours, so that neighbours differ.
  final double nm;

  /// Pixels the shape is wider (and as much flatter) than round.
  final double wobble;

  Rect get rect => Rect.fromCenter(center: center, width: half.width * 2, height: half.height * 2);
}

/// Everything one draw of the shader needs.
@immutable
class SoapFilm {
  const SoapFilm(
    this.shapes, {
    required this.night,
    required this.tint,
    this.lean = .4,
    this.blend = 1,
    this.pull = Offset.zero,
    this.pullAt = Offset.zero,
    this.pullRadius = 40,
    this.pop = 0,
    this.popAt = Offset.zero,
    this.popReach = 0,
    this.quiet = Rect.zero,
    this.swirl = 0,
    this.swirlReach = 95,
    this.center = Offset.zero,
    this.grain = 44,
    this.shadow = 1,
  });

  static const most = 6;

  final List<SoapShape> shapes;
  final bool night;
  final Color tint;
  final double lean, blend;
  final Offset pull, pullAt;
  final double pullRadius;
  final double pop, popReach;
  final Offset popAt;

  /// Where a label sits: the film is calmer there.
  final Rect quiet;
  final double swirl, swirlReach;

  /// The pattern turns and grows about this point. [grain] is the size of its patches in pixels.
  final Offset center;
  final double grain, shadow;
}

abstract final class Soap {
  static ui.FragmentShader? _shader;

  static Future<void> load() async => _shader ??= (await ui.FragmentProgram.fromAsset('shaders/soap.frag')).fragmentShader();

  /// One shader object serves every film: its numbers are copied at each draw call.
  static void paint(Canvas canvas, SoapFilm f, double time, double pixelRatio) {
    final s = _shader;
    if (s == null || f.shapes.isEmpty) return;
    var i = 0;
    void put(double a, double b, double c, double d) {
      s
        ..setFloat(i++, a)
        ..setFloat(i++, b)
        ..setFloat(i++, c)
        ..setFloat(i++, d);
    }

    put(time, 1 / pixelRatio, f.night ? 1 : 0, max(f.blend, .01));
    put(f.tint.r, f.tint.g, f.tint.b, f.lean);
    put(f.center.dx, f.center.dy, f.swirl, f.grain);
    put(f.pullAt.dx, f.pullAt.dy, f.pull.dx, f.pull.dy);
    put(f.popAt.dx, f.popAt.dy, f.pop, f.popReach);
    put(f.quiet.center.dx, f.quiet.center.dy, f.quiet.width / 2, f.quiet.height / 2);
    put(f.pullRadius, f.swirlReach, f.shadow, 0);
    final n = f.shapes.length;
    for (var k = 0; k < SoapFilm.most; k++) {
      k < n ? put(f.shapes[k].center.dx, f.shapes[k].center.dy, f.shapes[k].half.width, f.shapes[k].half.height) : put(0, 0, 0, 0);
    }
    for (var k = 0; k < SoapFilm.most; k++) {
      k < n ? put(f.shapes[k].radius, f.shapes[k].glow, f.shapes[k].nm, f.shapes[k].wobble) : put(0, 0, 0, 0);
    }
    // The shader runs for every pixel of this rectangle, so it is kept as small as the film and its shadow.
    var area = f.shapes.first.rect;
    for (final b in f.shapes) {
      area = area.expandToInclude(b.rect);
    }
    // Not drawRect: on desktop Impeller turns that into two more textures and shifts the picture by part of a pixel.
    canvas
      ..save()
      ..clipRect(area.expandToInclude(area.shift(f.pull)).inflate(24), doAntiAlias: false)
      ..drawPaint(Paint()..shader = s)
      ..restore();
  }

  /// The colour function of the shader, for the droplets.
  static Color film(double nm) {
    const lengths = [645.0, 595.0, 545.0, 500.0, 465.0, 430.0];
    const rgb = [(.85, .06, .0), (.54, .37, .0), (.11, .58, .07), (.0, .46, .39), (.02, .15, .79), (.31, .02, .67)];
    var r = 0.0, g = 0.0, b = 0.0;
    for (var i = 0; i < 6; i++) {
      final s = pow(sin(8.3755 * nm / lengths[i]), 2);
      r += rgb[i].$1 * s;
      g += rgb[i].$2 * s;
      b += rgb[i].$3 * s;
    }
    final l = r * .299 + g * .587 + b * .114;
    double rich(double v) => (l + (v - l) * 1.58).clamp(0, 1);
    return Color.from(alpha: 1, red: rich(r), green: rich(g), blue: rich(b));
  }
}

class SoapPainter extends CustomPainter {
  SoapPainter(this.films, {required this.clock, this.pixelRatio = 1, this.sprays = const []}) : super(repaint: clock);

  final List<SoapFilm> films;
  final SoapClock clock;
  final double pixelRatio;
  final List<SoapSpray> sprays;

  @override
  void paint(Canvas canvas, Size size) {
    for (final f in films) {
      Soap.paint(canvas, f, clock.now, pixelRatio);
    }
    for (final s in sprays) {
      s.paint(canvas, clock.now, pixelRatio);
    }
  }

  @override
  bool shouldRepaint(SoapPainter old) => true;
}

/// What a pop throws: a mist of droplets, drawn plainly, and six small bubbles, drawn by the shader in one call.
/// Each is born where and when the tear passes. Every place is a formula of the age, so the clock may be stepped.
class SoapSpray {
  const SoapSpray(this.center, this.radius, this.from, this.age, {required this.night, required this.tint, this.lasts = .2, this.count = 130, this.seed = 1});

  final Offset center, from;

  /// Radius of the bubble, seconds since the pop, seconds the tear needs to cross it.
  final double radius, age, lasts;
  final bool night;
  final Color tint;
  final int count, seed;

  void paint(Canvas canvas, double time, double pixelRatio) {
    if (age <= 0 || age > 2) return;
    final random = Random(seed), scale = (radius / 70).clamp(.55, 1.2);
    double pick(double a, double b) => a + (b - a) * random.nextDouble();

    (Offset, double) fly(double angle, double depth, double speed, double fall) {
      final start = center + Offset(cos(angle), sin(angle)) * radius * depth, way = start - from, far = way.distance;
      final t = age - lasts * far / (radius * 1.7), run = speed * scale * (1 - exp(-3.4 * max(0, t))) / 3.4;
      return (start + way / max(far, 1) * run + Offset(sin(angle * 7) * 10 * t, fall * t * t), t);
    }

    for (var i = 0; i < count; i++) {
      final life = pick(.3, 1.2), r = .45 + 1.5 * pow(random.nextDouble(), 3) * scale, nm = pick(200, 640);
      final (at, t) = fly(pick(0, 2 * pi), sqrt(random.nextDouble()), pick(20, 230), 60);
      if (t <= 0 || t >= life) continue;
      final c = Color.lerp(Soap.film(nm), night ? const Color(0xFFFFFFFF) : const Color(0xFF5C63AD), night ? .5 : .6)!;
      final size = r * min(1, (life - t) * 5), p = Paint()..color = c.withValues(alpha: night ? .8 : .55);
      if (size > 1.1) {
        p
          ..style = PaintingStyle.stroke
          ..strokeWidth = .7;
      }
      canvas.drawCircle(at, size, p);
    }
    final bubbles = <SoapShape>[];
    for (var i = 0; i < SoapFilm.most; i++) {
      final life = pick(.7, 1.9), r = pick(2.5, 8) * scale, nm = pick(-160, 260);
      final (at, t) = fly(i * pi / 3 + pick(0, .9), pick(.55, 1), pick(40, 170), -12);
      final size = r * min(1, t * 14) * min(1, (life - t) * 5);
      if (t > 0 && size > .6) bubbles.add(SoapShape.circle(at, size, nm: nm, glow: .5, wobble: size * .2 * exp(-3 * t) * cos(24 * t + i)));
    }
    Soap.paint(canvas, SoapFilm(bubbles, night: night, tint: tint, shadow: .4), time, pixelRatio);
  }
}

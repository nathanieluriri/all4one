// What the controls of the soap family share: the film, bubbles that move like jelly, and what is left when one pops.
//
// After Soap Film UI, Copyright (c) 2026 Justin Finkelman, MIT licence.
import 'dart:math';
import 'dart:ui' as ui;

import '../kit.dart';

/// The colours of the film for one role on one page.
class SoapInk {
  SoapInk(A4Colors c, this.role)
      : dark = c.dark,
        tint = role.main(c.dark ? c : A4Colors.night),
        body = role.box(c),
        paper = c.dark ? c.surface3 : Color.lerp(c.surface, role.box(c), .3)!,
        line = role.colors(c).line,
        bare = role.colors(c).bare,
        off = false;

  /// For what can't be used now.
  SoapInk.off(A4Colors c, this.role)
      : dark = c.dark,
        tint = c.text3,
        body = c.surface3,
        paper = c.dark ? c.surface2 : c.surface,
        line = c.track,
        bare = c.track,
        off = true;
  final FxRole role;
  final bool dark, off;
  final Color tint, body, paper, line, bare;
}

/// One bubble, round or a rounded box. All that it does is done by springs, so it can be sent elsewhere at any time.
class Bub {
  Bub(Offset at, Size half, {double k = 230, double d = 17.5, double glow = 0, double fill = 0, this.nm = 0, this.reach = 0, this.calm = .9, this.corner})
      : x = Spring(at.dx, k, d),
        y = Spring(at.dy, k, d),
        w = Spring(half.width, k, d),
        h = Spring(half.height, k, d),
        glow = Spring(glow, 120, 22),
        fill = Spring(fill, 300, 34);

  final Spring x, y, w, h, glow, fill;

  /// How much longer it is along one way than across it, and which way that is.
  final _wx = Spring(0, 190, 8.4), _wy = Spring(0, 190, 8.4);

  /// [nm] shifts the colours, so that neighbours differ. [reach] is how far it stretches to its partner: they touch when
  /// the gap is less than half of it. [calm]: a label lies on it. At 1 even a
  /// weak one can be read, below .9 only a strong one.
  double nm, reach, calm;
  double? corner;

  Offset get at => Offset(x.x, y.x);
  Size get half => Size(max(0, w.x), max(0, h.x));
  double get r => min(half.width, half.height);
  Rect get rect => Rect.fromCenter(center: at, width: half.width * 2, height: half.height * 2);
  Offset get wobble {
    final o = Offset(_wx.x, _wy.x), most = min(corner ?? 999, r) * .34;
    return o.distance > most ? o / o.distance * most : o;
  }

  void to(Offset at, [Size? half]) {
    x.to = at.dx;
    y.to = at.dy;
    if (half == null) return;
    w.to = half.width;
    h.to = half.height;
  }

  /// There at once.
  void put(Offset at, [Size? half]) {
    x.x = x.to = at.dx;
    y.x = y.to = at.dy;
    if (half == null) return;
    w.x = w.to = half.width;
    h.x = h.to = half.height;
  }

  /// Sets it trembling, longest along [angle] at first.
  void hit(double pixels, [double angle = 0]) {
    _wx.v += pixels * 13.8 * cos(angle * 2);
    _wy.v += pixels * 13.8 * sin(angle * 2);
  }

  /// Blows it up for a moment.
  void puff(double speed) {
    w.v += speed;
    h.v += speed;
  }

  /// Answers whether it still moves.
  bool step(double dt) {
    var busy = false;
    for (final s in [x, y, w, h, glow, fill, _wx, _wy]) {
      s.step(dt);
      still(s);
      busy |= !s.rests;
    }
    return busy;
  }

  /// Nobody sees the last of it.
  static void still(Spring s) {
    if ((s.x - s.to).abs() > .03 || s.v.abs() > .4) return;
    s
      ..x = s.to
      ..v = 0;
  }
}

/// Up to eight bubbles that are drawn in one go.
class Foam {
  const Foam(this.bubs, {this.solid = .9, this.lean = .3, this.grain = 44, this.center, this.turn = 0, this.swirl = 0, this.swirlReach = 95, this.wave = 0, this.waveAt = 0, this.tear = 0, this.tearAt = Offset.zero, this.star = false, this.walls = false, this.shadow = 1});
  static const most = 8;
  final List<Bub> bubs;

  /// [solid]: how little of the page is seen through it. [lean]: how much the rainbow keeps to the colour of the role.
  /// [grain]: how large its patches are.
  final double solid, lean, grain, shadow;

  /// The pattern lies round [center], is turned by [turn], and wound up by [swirl] within [swirlReach].
  final Offset? center;
  final double turn, swirl, swirlReach;

  /// A ring that runs over it, how high and how wide.
  final double wave, waveAt;

  /// The hole that eats it, how large and where it began.
  final double tear;
  final Offset tearAt;

  /// [star]: all reach for the first bubble, otherwise each for the one before it. [walls]: they press on each other.
  final bool star, walls;
}

abstract final class Soap {
  static ui.FragmentShader? _shader;
  static Future<void>? _load;

  /// For tests: as if the device could not run it.
  static bool flat = false;
  static bool get ready => _shader != null;

  /// Where it can't be loaded, all is drawn flat.
  static Future<void> load() => _load ??= () async {
        try {
          _shader = (await ui.FragmentProgram.fromAsset('shaders/soap.frag')).fragmentShader();
        } catch (_) {}
      }();

  /// [moving]: nobody sees its finest lines now, so a slow device or a very fine screen gets half of the points.
  static void paint(Canvas c, Foam f, SoapInk ink, double t, {bool moving = false}) {
    final bubs = [for (final b in f.bubs) if (b.w.x > .5 && b.h.x > .5) b];
    if (bubs.isEmpty) return;
    assert(bubs.length <= Foam.most, 'one film holds ${Foam.most} bubbles');
    final s = _shader;
    if (s == null || flat) return _flat(c, f, bubs, ink);
    final coarse = moving && (stage.half ? stage.dpr > 1 : stage.dpr >= 3), dpr = coarse ? stage.dpr / 2 : stage.dpr;
    _give(s, f, bubs, ink, t, dpr);
    var area = bubs.first.rect;
    for (final b in bubs) {
      area = area.expandToInclude(b.rect.inflate(b.wobble.distance + b.reach * .2));
    }
    area = area.inflate(20 * f.shadow + 2);
    if (coarse) {
      final wide = (area.width * dpr).ceil(), high = (area.height * dpr).ceil(), record = ui.PictureRecorder();
      Canvas(record)
        ..scale(dpr)
        ..translate(-area.left, -area.top)
        ..drawPaint(Paint()..shader = s);
      final picture = record.endRecording(), image = picture.toImageSync(wide, high);
      c.drawImageRect(image, Offset.zero & Size(wide.toDouble(), high.toDouble()), area.topLeft & Size(wide / dpr, high / dpr), Paint()..filterQuality = FilterQuality.low);
      image.dispose();
      picture.dispose();
      return;
    }
    // Not drawRect: on desktop Impeller turns that into two more textures and shifts the picture by part of a pixel.
    c
      ..save()
      ..clipRect(area, doAntiAlias: false)
      ..drawPaint(Paint()..shader = s)
      ..restore();
  }

  static void _give(ui.FragmentShader s, Foam f, List<Bub> bubs, SoapInk ink, double t, double dpr) {
    var i = 0;
    void put(double a, double b, double c, double d) {
      s
        ..setFloat(i++, a)
        ..setFloat(i++, b)
        ..setFloat(i++, c)
        ..setFloat(i++, d);
    }

    void rgb(Color c, double d) => put(c.r, c.g, c.b, d);
    final mid = f.center ?? bubs.first.at, n = bubs.length;
    put(t, 1 / dpr, ink.dark ? 1 : 0, f.walls ? 1 : 0);
    rgb(ink.tint, ink.off ? .9 : f.lean);
    rgb(ink.body, f.solid);
    rgb(ink.paper, f.shadow);
    rgb(ink.line, f.star ? 1 : 0);
    put(mid.dx, mid.dy, f.grain, f.turn);
    put(f.waveAt, f.wave, f.swirl, max(1, f.swirlReach));
    put(f.tearAt.dx, f.tearAt.dy, f.tear, f.tearAt.dx * .37);
    for (var k = 0; k < Foam.most; k++) {
      k < n ? put(bubs[k].x.x, bubs[k].y.x, bubs[k].w.x, bubs[k].h.x) : put(0, 0, 0, 0);
    }
    for (var k = 0; k < Foam.most; k++) {
      k < n ? put(min(bubs[k].corner ?? 999, bubs[k].r), bubs[k].glow.x, bubs[k].nm, bubs[k].reach) : put(0, 0, 0, 0);
    }
    for (var k = 0; k < Foam.most; k++) {
      k < n ? put(bubs[k].wobble.dx, bubs[k].wobble.dy, bubs[k].calm, clamp01(bubs[k].fill.x)) : put(0, 0, 0, 0);
    }
  }

  /// Without the shader: flat bubbles with one highlight each. Those that touch are one shape, because all lines are drawn
  /// before all fills.
  static void _flat(Canvas c, Foam f, List<Bub> bubs, SoapInk ink) {
    if (f.tear > 0) {
      for (final b in bubs) {
        final k = f.tear / (b.half.longestSide * 2.4);
        if (k < 1) c.drawRRect(_box(b).inflate(k * 6), pen(ink.tint, 3 * (1 - k)));
      }
      return;
    }
    final necks = <Path>[];
    for (var i = 1; i < bubs.length; i++) {
      final a = f.star ? bubs[0] : bubs[i - 1], b = bubs[i];
      if (b.reach > 0) necks.addAll([?_neck(a, b)]);
    }
    if (!f.walls) {
      for (final b in bubs) {
        c.drawRRect(_box(b).inflate(.8), pen(ink.dark ? ink.tint : ink.line, 1.6));
      }
      for (final n in necks) {
        c.drawPath(n, pen(ink.dark ? ink.tint : ink.line, 3));
      }
    }
    Paint fill(Bub b) => Paint()..color = Color.lerp(ink.paper, ink.body, max(b.fill.x, b.glow.x * .4))!.withValues(alpha: f.solid > .5 ? 1 : .5);
    for (final n in necks) {
      c.drawPath(n, fill(bubs.last));
    }
    for (final b in bubs) {
      if (f.walls) c.drawRRect(_box(b), pen(ink.dark ? ink.tint : ink.line, 1.6));
      c.drawRRect(_box(b), fill(b));
    }
    for (final b in bubs) {
      if (b.r < 7) continue;
      final r = min(b.corner ?? 999, b.r) - max(4, b.r * .2), at = Offset(b.rect.left + (b.corner ?? b.r).clamp(0, b.r), b.rect.top + (b.corner ?? b.r).clamp(0, b.r));
      if (r > 2) c.drawArc(Rect.fromCircle(center: at, radius: r), -2.75, 1.0, false, pen(ink.dark ? ink.tint : const Color(0xFFFFFFFF), 2.2));
    }
  }

  static RRect _box(Bub b) {
    final o = b.wobble.dx;
    return RRect.fromRectAndRadius(Rect.fromCenter(center: b.at, width: (b.half.width + o) * 2, height: (b.half.height - o) * 2), Radius.circular(min(b.corner ?? 999, b.r)));
  }

  /// What joins two bubbles that are near enough, thinner in its middle.
  static Path? _neck(Bub a, Bub b) {
    Offset core(Bub b, Offset p) {
      final q = b.rect.deflate(min(b.corner ?? 999, b.r) * .999);
      return Offset(p.dx.clamp(q.left, q.right), p.dy.clamp(q.top, q.bottom));
    }

    final p = core(a, b.at), q = core(b, p), way = q - p, far = way.distance, ra = min(a.corner ?? 999, a.r), rb = min(b.corner ?? 999, b.r), gap = far - ra - rb;
    if (far < 1 || gap < -min(ra, rb) || gap > b.reach * .5) return null;
    final u = way / far, n = Offset(-u.dy, u.dx), thin = min(ra, rb) * .8 * (1 - max(0, gap) / (b.reach * .5)), mid = p + u * (ra + gap / 2);
    final i = p + u * ra * .62, wa = ra * .78, o = q - u * rb * .62, wb = rb * .78, x = mid + n * thin * .2, y = mid - n * thin * .2;
    final (i1, i2, o1, o2) = (i + n * wa, i - n * wa, o + n * wb, o - n * wb);
    return Path()
      ..moveTo(i1.dx, i1.dy)
      ..quadraticBezierTo(x.dx, x.dy, o1.dx, o1.dy)
      ..lineTo(o2.dx, o2.dy)
      ..quadraticBezierTo(y.dx, y.dy, i2.dx, i2.dy)
      ..close();
  }

  /// The colour that a film of this thickness has.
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

  /// A tiny bubble in the air, without the shader.
  static void bead(Canvas c, Offset at, double r, Color color, SoapInk ink, {double longer = 0}) {
    if (r < .4) return;
    if (!ink.dark) return _glass(c, at, r, color, longer);
    if (r < 1.7) return c.drawCircle(at, r, Paint()..color = Color.lerp(color, const Color(0xFFFFFFFF), .45)!);
    final box = Rect.fromCenter(center: at, width: (r + longer) * 2, height: (r - longer) * 2);
    c
      ..drawOval(box, Paint()..color = color.withValues(alpha: .14))
      ..drawOval(box, pen(Color.lerp(color, const Color(0xFFFFFFFF), .25)!, 1.1))
      ..drawArc(box, .1, 2.2, false, pen(HSLColor.fromColor(color).withHue((HSLColor.fromColor(color).hue + 70) % 360).withLightness(.7).toColor(), 1.1))
      ..drawArc(box.deflate(r * .32), -2.8, 1.1, false, pen(const Color(0xFFFFFFFF), max(.9, r * .17)));
  }

  /// On a light page nothing but a thin rim can be seen of it, pale and in all colours of the film.
  static void _glass(Canvas c, Offset at, double r, Color color, double longer) {
    if (r < 1.7) return c.drawCircle(at, r, Paint()..color = Color.lerp(color, const Color(0xFF9A94C4), .7)!.withValues(alpha: .5));
    final by = r + longer.abs();
    c
      ..save()
      ..translate(at.dx, at.dy)
      ..scale((r + longer) / by, (r - longer) / by)
      ..rotate(HSLColor.fromColor(color).hue / 360 * tau)
      ..scale(by)
      ..drawCircle(Offset.zero, 1, _inside)
      ..drawCircle(Offset.zero, 1, _rim..strokeWidth = min(.3, 1.05 / by))
      ..restore()
      ..drawArc(Rect.fromCircle(center: at, radius: r * .66), -2.8, 1.0, false, pen(const Color(0xFFFFFFFF), max(.8, r * .16)));
  }

  static final _inside = Paint()..shader = ui.Gradient.radial(Offset.zero, 1, const [Color(0x66FFFFFF), Color(0x40FFFFFF), Color(0x38B9A6F2)], const [0, .7, 1]);
  static final _rim = Paint()
    ..style = PaintingStyle.stroke
    ..shader = ui.Gradient.sweep(Offset.zero, const [Color(0xE0A99BEA), Color(0xD07CCFE4), Color(0xC0A7E3CF), Color(0xD09FB2F0), Color(0xE0D58FDD), Color(0xD0F0A9C4), Color(0xE0A99BEA)], const [0, .2, .34, .5, .7, .84, 1]);

  /// What a bubble leaves that tears from [from] on: mist and beads that fly off where the tear passes, and small
  /// bubbles that float up for a while. The tear crosses [box] in [lasts] seconds. Nothing is drawn on [clear].
  static void pop(Fx f, SoapInk ink, Rect box, {double corner = 999, Offset? from, int mist = 34, int beads = 7, double lasts = .14, double force = 1, Rect? clear}) {
    final at = from ?? box.center + Offset(rnd(-.2, .2) * box.width, rnd(-.2, .2) * box.height), long = max(1.0, box.longestSide), by = f.scale, r = min(corner, box.shortestSide / 2), size = (box.shortestSide / 60).clamp(.55, 1.15);
    Offset inside() {
      for (var i = 0; i < 6; i++) {
        final p = Offset(rnd(box.left, box.right), rnd(box.top, box.bottom)), q = Offset(max(0, (p.dx - box.center.dx).abs() - box.width / 2 + r), max(0, (p.dy - box.center.dy).abs() - box.height / 2 + r));
        if (q.distance <= r) return p;
      }
      return box.center;
    }

    ({Offset at, Offset v, double from, double life, double r, double drag, double fall, double turn, Color color, bool big}) one(bool big) {
      final p = inside(), way = p - at, far = max(.5, way.distance), dir = Offset.lerp(way / far, polar(rnd(tau), 1), .4)!, speed = (big ? rnd(30, 95) : rnd(40, 230)) * force * (.5 + by * .5);
      return (at: p, v: dir * speed, from: lasts * far / long, life: big ? rnd(.75, 1.55) : rnd(.28, .8), r: (big ? rnd(2.4, 6.8) : .5 + 1.3 * pow(rnd(1), 3)) * size * (.4 + by * .6), drag: big ? rnd(2.6, 3.8) : rnd(4.2, 7), fall: big ? -rnd(8, 22) : rnd(10, 90), turn: rnd(tau), color: film(rnd(190, 640)), big: big);
    }

    final all = [for (var i = f.some(mist); i > 0; i--) one(false), for (var i = stage.strength.loud ? f.some(beads) : 2; i > 0; i--) one(true)];
    f.add(1.7, (c, _, t) {
      for (final d in all) {
        final a = t - d.from;
        if (a <= 0 || a >= d.life) continue;
        final p = d.at + d.v * ((1 - exp(-d.drag * a)) / d.drag) + Offset(d.big ? sin(a * 2.6 + d.turn) * 3.5 : 0, d.fall * a * (d.big ? 1 : a));
        if (clear != null && clear.inflate(d.r).contains(p)) continue;
        bead(c, p, d.r * min(1, a * 16) * clamp01((d.life - a) * (d.big ? 14 : 6)), d.color, ink, longer: d.big ? d.r * .24 * exp(-3.6 * a) * cos(17 * a + d.turn) : 0);
      }
    });
  }

  /// Two tiny bubbles where a neck along [way] has just torn.
  static void pinch(Fx f, SoapInk ink, Offset at, Offset way) {
    final far = max(1.0, way.distance), across = Offset(-way.dy, way.dx) / far;
    for (final side in const [1.0, -1.0]) {
      final r = (side > 0 ? rnd(2.6, 3.8) : rnd(1.6, 2.4)) * (.4 + f.scale * .6), v = across * (side * rnd(14, 34)) + Offset(0, -rnd(12, 26)), color = film(rnd(220, 500)), turn = rnd(tau);
      f.add(rnd(.5, .85), (c, k, t) => bead(c, at + across * (side * 4) + v * ((1 - exp(-2.5 * t)) / 2.5), r * fall(k, .75), color, ink, longer: r * .22 * exp(-3 * t) * cos(19 * t + turn)));
    }
  }
}

/// The clock of a film. It flows for two seconds after the last [stir], slower and slower, and then keeps its picture.
mixin Soapy<W extends StatefulWidget> on FxControl<W> {
  static const _awake = 2.0;
  late double flow = rnd(60);
  double _left = 0;
  bool get flowing => _left > 0;
  SoapInk get ink => SoapInk(context.c, role);

  void stir([double seconds = _awake]) {
    _left = max(_left, seconds);
    wake();
  }

  /// For [move]: answers whether it still flows.
  bool flows(double dt) {
    if (!lively) _left = 0;
    if (_left <= 0) return false;
    _left = max(0, _left - dt);
    flow += dt * clamp01(_left / 1.3);
    return _left > 0;
  }

  /// A film of its own layer, so that nothing else is painted again with it.
  Widget filmed(void Function(Canvas c, Size size) draw, {Widget? child, Listenable? on}) => RepaintBoundary(child: CustomPaint(painter: FxPainter((c, s) => draw(c, s), on ?? frame), child: child));

  @override
  void initState() {
    super.initState();
    if (!Soap.ready) Soap.load().then((_) => mounted ? setState(() {}) : null);
  }
}

// What the cockpit controls are drawn with: painted parts on a page, screens, lamps, the impact and the cut-in.
//
// Ported from Cockpit UI, Copyright (c) 2026 Justin Finkelman, MIT licence. Its pages are 1000 wide; all numbers of its
// sources can be used as they are, in those units.
import 'dart:math';
import 'dart:ui' as ui;

import '../art.dart';
import '../kit.dart';
import '../signs.dart';

export '../art.dart';
export '../signs.dart';

/// The ink between the plates, and the paint of what is written on them.
const steelInk = Color(0xFF0B0A14), stencil = Color(0xFFF1E4D2);

/// Everything in the cockpit moves in twelve drawings a second.
const cockpitFps = 12;
int twelfth(double t) => (t * cockpitFps + 1e-6).floor();

/// The same number for the same [n].
double hash(double n) {
  final s = sin(n * 127.1 + 311.7) * 43758.5453;
  return s - s.floor();
}

/// The light of lamps and screens: the colour of the role, amber for a warning, red for danger, green when it is done.
extension CockpitLight on FxRole {
  Color get light => switch (this) { FxRole.read => const Color(0xFFB79CFF), FxRole.listen => const Color(0xFFFFC15C), FxRole.danger => const Color(0xFFFF6A66), FxRole.done => const Color(0xFF63E6A5) };

  /// The same behind the cream of a key, for [lit], which takes much of its colour away.
  Color get dye => switch (this) { FxRole.read => const Color(0xFF9A76FF), FxRole.listen => const Color(0xFFFFB138), FxRole.danger => const Color(0xFFFF5B56), FxRole.done => const Color(0xFF52DB96) };
}

/// One frame of a panel: the page of the original, [width] wide, with its parts where they were.
class Deck {
  Deck(this.c, this.art, this.control, double width)
      : page = art.book.page(control)!,
        u = width / art.book.page(control)!.size.width;
  final Canvas c;
  final Art art;
  final String control;
  final ArtPage page;

  /// Points for one unit of the page.
  final double u;
  Size get size => page.size * u;

  static double aspect(String control) => ArtBook.cockpit.page(control)?.size.aspectRatio ?? 1000 / 660;

  /// Where a part lies, in points.
  Rect at(String part) => page.parts[part]!.let((r) => Rect.fromLTWH(r.left * u, r.top * u, r.width * u, r.height * u));

  /// A rectangle in units of the page.
  Rect box(double x, double y, double w, double h) => Rect.fromLTWH(x * u, y * u, w * u, h * u);

  /// A named place in a part: `spot('loading-gauge', 'bar')`.
  Rect spot(String part, String name, {Rect? on, String? as}) => _in(on ?? at(part), art.drawing(as ?? part).spot(name));
  List<Rect> spots(String part, String name, {Rect? on}) => [for (final r in art.drawing(part).spots(name)) _in(on ?? at(part), r)];
  List<Offset> points(String part, String name, {Rect? on}) => [for (final p in art.drawing(part).points(name)) (on ?? at(part)).let((r) => Offset(r.left + p.dx * r.width, r.top + p.dy * r.height))];
  static Rect _in(Rect r, Rect p) => Rect.fromLTWH(r.left + p.left * r.width, r.top + p.top * r.height, p.width * r.width, p.height * r.height);

  static final shade = Paint()
    ..filterQuality = FilterQuality.low
    ..colorFilter = const ColorFilter.mode(Color(0x8C04060E), BlendMode.srcIn);

  /// Mounts a part, with the hard shadow it throws on what lies under it. [as] puts another picture in its place, [on]
  /// puts it somewhere else.
  void mount(String part, {Rect? on, String? as, bool shadow = true}) {
    final to = on ?? at(part), name = as ?? part;
    if (shadow) art.draw(c, name, to.translate(0, max(1, 5 * u * 1.6)), paint: shade);
    art.draw(c, name, to);
  }

  /// Draws only [from] of a part, a rectangle in parts of it, into [to]. Two that touch leave no gap.
  void slice(String part, Rect from, Rect to, {Paint? paint}) {
    final w = to.width / from.width, h = to.height / from.height;
    c
      ..save()
      ..clipRect(to, doAntiAlias: false);
    art.draw(c, part, Rect.fromLTWH(to.left - from.left * w, to.top - from.top * h, w, h), paint: paint);
    c.restore();
  }

  static final _dotted = RegExp('[ẹọṣịụẸỌṢỊỤ,]');
  static final sign = T.badge.copyWith(fontWeight: FontWeight.w800, letterSpacing: .5);

  /// Paints a word where the painting had one: `write('loading-sheet', 'loading', Signs.of('loading'))`. In the paint of
  /// the plate, unless [color] says otherwise. The line that was under it comes with it.
  void write(String part, String slot, String text, {Rect? on, Color? color, double least = 4, double? most}) {
    final to = on ?? at(part), s = art.slots(part)[slot]!, dye = color ?? (s.color ?? stencil);
    final wide = art.write(c, part, slot, text, to, color: dye, style: sign, upper: true, least: least, most: most);
    if (wide == null || s.line == null) return;
    // Dots under a letter need the room that the line had.
    final l = _in(to, s.line!).translate(0, text.contains(_dotted) ? to.height * s.line!.height * .8 : 0), w = min(l.width, max(wide, l.height * 5));
    c.drawRect(Rect.fromLTWH(switch (s.align) { TextAlign.right => l.right - w, TextAlign.center => l.center.dx - w / 2, _ => l.left }, l.top, w, l.height), flat(dye));
  }

  /// How high the capitals of a word become in its slot, for words that shall look alike.
  double tall(String part, String slot, String text, {Rect? on}) => art.tall(part, slot, text, on ?? at(part), style: sign, upper: true);

  /// All that is written on a sheet: its name, its number, and three slanted bars where the stamp was. Without [stamp]
  /// where a part lies on it.
  void signs(String sheet, {Rect? on, bool stamp = true}) {
    final slots = art.slots(sheet), to = on ?? at(sheet);
    for (final s in slots.values) {
      switch (s.key) {
        case 'number':
          write(sheet, 'number', (s.was ?? '').replaceAll(RegExp(r'\D'), ''), on: on);
        case 'stamp':
          if (stamp) bars(c, _in(to, s.box), s.color ?? stencil);
        default:
          write(sheet, s.key, Signs.of(s.key), on: on);
      }
    }
  }

  /// The caution plate with its two words in the colour of the role. Two that would be the same become one.
  void caution({String part = 'caution', Rect? on}) {
    final to = on ?? at(part), s = art.slots(part), dye = switch (art.role) { FxRole.listen => const Color(0xFF8A5A0B), FxRole.danger => const Color(0xFFB3202A), _ => const Color(0xFF4A2BA8) };
    write(part, 'caution', Signs.of('caution'), on: on, color: dye);
    c.drawRect(_in(to, s['divider']!.box), flat(dye));
    final d = s['danger']!.box;
    bars(c, _in(to, Rect.fromLTWH(d.left + d.width * .06, d.top, d.width * .88, d.height)), dye);
  }
}

extension<T> on T {
  R let<R>(R Function(T it) f) => f(this);
}

/// The three slanted bars that the robot wears. They stand where a stamp in letters was.
void bars(Canvas c, Rect r, Color color, {int n = 3}) {
  final w = r.width / (n + .55), lean = w * .75, path = Path();
  for (var i = 0; i < n; i++) {
    final x = r.left + i * w * 1.05;
    path.addPolygon([Offset(x + lean, r.top), Offset(x + lean + w * .66, r.top), Offset(x + w * .66, r.bottom), Offset(x, r.bottom)], true);
  }
  c.drawPath(path, flat(color));
}

/// The box of a whole panel: that of its sheet, [aspect] times as wide as high. It has a size before its pictures are there.
Size panelBox(double aspect, BoxConstraints room, {double most = 460}) {
  final w = min(min(room.maxWidth, most), room.maxHeight * aspect);
  return Size(w, w / aspect);
}

/// Keeps a control as large as its panel, wherever it is worn: what it throws is counted from its own corner.
Widget onlyPanel(Widget child) => Center(heightFactor: 1, child: child);

/// Draws the page of a control so that its sheet fills [size].
void onPanel(Canvas c, Art art, String control, Size size, void Function(Deck deck) draw) {
  final page = art.book.page(control)!, sheet = page.parts['$control-sheet']!, deck = Deck(c, art, control, size.width / sheet.width * page.size.width);
  c
    ..save()
    ..translate(-sheet.left * deck.u, -sheet.top * deck.u);
  draw(deck);
  c.restore();
}

/// The ring round a panel that has the keyboard.
class PanelRing extends CustomPainter {
  PanelRing(this.color);
  final Color color;
  @override
  void paint(Canvas c, Size size) => c.drawRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(20)).inflate(3), pen(color, 3));
  @override
  bool shouldRepaint(PanelRing old) => old.color != color;
}

// ---------------------------------------------------------------- light

/// A lamp that is on: round, or a cell when [cell] is given. The light round it is two flat discs, no blur.
void lamp(Canvas c, Offset at, double r, Color color, {Rect? cell}) {
  if (cell != null) {
    final box = RRect.fromRectAndRadius(cell, Radius.circular(cell.shortestSide * .18));
    c
      ..drawRRect(box.inflate(cell.shortestSide * .3), flat(color.withValues(alpha: .16)))
      ..drawRRect(box.inflate(cell.shortestSide * .14), flat(color.withValues(alpha: .28)))
      ..drawRRect(box, flat(color))
      ..drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(cell.left + cell.width * .14, cell.top + cell.height * .1, cell.width * .3, cell.height * .22), Radius.circular(cell.width * .1)), flat(const Color(0xE6FFFFFF)));
    return;
  }
  c
    ..drawCircle(at, r * 1.9, flat(color.withValues(alpha: .14)))
    ..drawCircle(at, r * 1.45, flat(color.withValues(alpha: .28)))
    ..drawCircle(at, r, flat(color))
    ..drawCircle(at, r, pen(steelInk, max(.5, r * .14)))
    ..save()
    ..translate(at.dx - r * .26, at.dy - r * .42)
    ..rotate(-.5)
    ..drawOval(Rect.fromCenter(center: Offset.zero, width: r * .68, height: r * .5), flat(const Color(0xE6FFFFFF)))
    ..restore();
}

/// Light that falls on a plate or a sign for a moment, in steps. It makes what it falls on brighter, and a wide plate is
/// lit in its own shape.
void glow(Canvas c, Rect r, Color color, {double strong = 1}) {
  final plate = r.width > r.height * 1.7, edge = r.shortestSide;
  for (final (grow, a) in const [(0.0, .16), (.09, .18), (.17, .2), (.25, .22)]) {
    final light = Paint()
      ..color = color.withValues(alpha: a * strong)
      ..blendMode = BlendMode.screen;
    plate ? c.drawRRect(RRect.fromRectAndRadius(r.deflate(edge * grow * .8), Radius.circular(edge * (.3 - grow * .5))), light) : c.drawOval(r.deflate(edge * grow), light);
  }
}

/// A key cap or a bar that is lit through its paint.
void lit(Canvas c, Rect r, Color color, {double round = .16}) {
  final box = RRect.fromRectAndRadius(r, Radius.circular(r.shortestSide * round));
  c
    ..drawRRect(box.inflate(r.shortestSide * .12), flat(color.withValues(alpha: .2)))
    ..drawRRect(box, Paint()
      ..color = color
      ..blendMode = BlendMode.multiply);
}

/// A dark well for what needs the dark, like the hologram, on a page of any theme.
void well(Canvas c, RRect r) => c
  ..drawRRect(r.inflate(3), flat(steelInk))
  ..drawRRect(r.inflate(1.2), flat(const Color(0xFF4B3B8C)))
  ..drawRRect(r, flat(const Color(0xFF120D26)));

// ---------------------------------------------------------------- screens

/// A screen that is painted live into the dark glass of a part. [draw] works in units of [wide], in light only.
class Screen {
  Screen._(this.c, this.size, this.color, this.flash);

  /// A part of a screen that is drawn on like a smaller one. Move the canvas there first.
  Screen.part(Screen of, this.size)
      : c = of.c,
        color = of.color,
        flash = of.flash;
  final Canvas c;
  final Size size;
  final Color color;

  /// The whole glass shines and what is on it is dark.
  final bool flash;

  /// What is drawn, and what is only hinted at.
  Color get ink => flash ? steelInk : color;
  Color get soft => (flash ? steelInk : color).withValues(alpha: flash ? .5 : .36);

  /// [t] in seconds, for the bar that rolls down; null for a still picture.
  static void draw(Canvas c, Rect glass, {required double wide, required Color color, bool flash = false, double round = .13, double? t, required void Function(Screen s) draw}) {
    final k = glass.width / wide, s = Screen._(c, Size(wide, glass.height / k), flash ? Color.lerp(color, const Color(0xFFFFFFFF), .15)! : color, flash);
    c
      ..save()
      ..clipRRect(RRect.fromRectAndRadius(glass, Radius.circular(glass.shortestSide * round)))
      ..drawRect(glass, flash ? flat(color) : flat(color.withValues(alpha: .09)))
      ..translate(glass.left, glass.top)
      ..scale(k);
    draw(s);
    // Lines thinner than a dot of the display would only make a grey veil.
    final step = max(3.0, 3 / (k * stage.dpr)), lines = Path();
    for (var y = 0.0; y < s.size.height; y += step) {
      lines.addRect(Rect.fromLTWH(0, y, wide, step / 3));
    }
    c.drawPath(lines, flat(const Color(0x4D000000)));
    if (t != null) c.drawRect(Rect.fromLTWH(0, twelfth(t) * 9 % (s.size.height + 40) - 40, wide, 26), flat(color.withValues(alpha: .09)));
    c.restore();
  }

  /// A bar or a block of light with its glow.
  void block(Rect r, {bool on = true, double lean = 0}) {
    Path shape(double by) => Path()..addPolygon([Offset(r.left + lean - by, r.top - by), Offset(r.right + lean + by, r.top - by), Offset(r.right + by, r.bottom + by), Offset(r.left - by, r.bottom + by)], true);
    if (on && !flash) c.drawPath(shape(1.8), flat(color.withValues(alpha: .22)));
    c.drawPath(shape(0), flat(on ? ink : color.withValues(alpha: flash ? .35 : .13)));
  }

  void line(Path path, {double w = 1.5, bool on = true}) {
    if (on && !flash) c.drawPath(path, pen(color.withValues(alpha: .22), w + 3));
    c.drawPath(path, pen(on ? ink : soft, w));
  }

  /// A triangle that says look here: an outline, or full with [on].
  void warn(Offset at, double r, {bool on = false}) {
    final path = poly([at + Offset(0, -r), at + Offset(r * .95, r * .7), at + Offset(-r * .95, r * .7)]);
    if (!on) return line(path, w: 1.2);
    c
      ..drawPath(path, flat(ink))
      ..drawRect(Rect.fromLTWH(at.dx - 1, at.dy - r * .45, 2, r * .6), flat(flash ? color : steelInk))
      ..drawRect(Rect.fromLTWH(at.dx - 1, at.dy + r * .3, 2, 2), flat(flash ? color : steelInk));
  }

  /// Letters in coarse dots, [size] is the height of a capital. They shrink to fit [room], which starts at [x] and lies
  /// round [y]. Any language: they are the app's own letters, put on a grid of dots, [dot] units each.
  void text(String s, double x, double y, {required double size, double? room, TextAlign align = TextAlign.left, bool faint = false, double? dot}) {
    final grid = dot ?? min(1.0, size / 11), wide = room ?? this.size.width - x, image = PixelText.of(s, size / grid, wide / grid);
    if (image == null) return;
    final w = image.width * grid, h = image.height * grid, left = switch (align) { TextAlign.right => x + wide - w, TextAlign.center => x + (wide - w) / 2, _ => x };
    final from = Offset.zero & Size(image.width.toDouble(), image.height.toDouble()), to = Rect.fromLTWH(left, y - h / 2, w, h);
    void stamp(Rect r, Color color) => c.drawImageRect(image, from, r, Paint()
      ..filterQuality = FilterQuality.none
      ..colorFilter = ColorFilter.mode(color, BlendMode.srcIn));
    if (!flash && !faint) {
      for (final o in const [Offset(-1.2, 0), Offset(1.2, 0), Offset(0, -1.2), Offset(0, 1.2)]) {
        stamp(to.shift(o), color.withValues(alpha: .16));
      }
    }
    stamp(to, faint ? soft : ink);
  }

  /// Two drawings of static between two pictures.
  void snow(double t) {
    final f = twelfth(t).toDouble();
    for (var i = 0.0; i < 180; i++) {
      c.drawRect(Rect.fromLTWH(hash(i * 1.7 + f) * size.width, hash(i * 2.9 + f * 5) * size.height, 3 + hash(i) * 14, 2), flat(hash(i * 7.1 + f * 3.3) > .5 ? ink : soft));
    }
  }
}

/// Text on a coarse grid, one dot for each point, with hard edges. The last ones are kept.
abstract final class PixelText {
  static final _kept = <(String, int, int), ui.Image>{};
  static const _hard = ColorFilter.matrix([0, 0, 0, 0, 255, 0, 0, 0, 0, 255, 0, 0, 0, 0, 255, 0, 0, 0, 14, -1500]);

  static ui.Image? of(String text, double size, double room) {
    if (text.trim().isEmpty || room < 3) return null;
    final key = (text, (size * 4).round(), room.floor()), had = _kept.remove(key);
    if (had != null) return _kept[key] = had;
    TextPainter at(double px) => TextPainter(textDirection: TextDirection.ltr, maxLines: 1, text: TextSpan(text: text, style: T.badge.copyWith(fontSize: px, fontWeight: FontWeight.w800, height: 1.05, letterSpacing: max(.4, px * .03), color: const Color(0xFFFFFFFF), fontFamilyFallback: const ['Reddit Sans', 'Literata', ...T.letters])))..layout();
    var p = at(size / .7);
    if (p.width > room) {
      final px = size / .7 * room / p.width * .99;
      p.dispose();
      p = at(px);
    }
    final record = ui.PictureRecorder(), canvas = Canvas(record), w = p.width.ceil() + 1, h = p.height.ceil();
    canvas.saveLayer(null, Paint()..colorFilter = _hard);
    p.paint(canvas, Offset.zero);
    canvas.restore();
    final picture = record.endRecording(), image = picture.toImageSync(max(1, w), max(1, h));
    picture.dispose();
    p.dispose();
    if (_kept.length > 47) _kept.remove(_kept.keys.first)!.dispose();
    return _kept[key] = image;
  }
}

// ---------------------------------------------------------------- reactions

/// The two impact drawings, 84 thousandths each (Calm has none): the whole panel in two flat tones, then the other way round. Give it the
/// seconds since the hit; it answers false when they are over and [draw] was run as usual.
bool impactFrames(Canvas c, Rect all, double since, FxColors p, void Function() draw) {
  if (since < 0 || since >= .168 || !stage.strength.loud) {
    draw();
    return false;
  }
  c.saveLayer(all, Paint()..imageFilter = _tones(since < .084 ? p.fill : p.ink, since < .084 ? p.ink : p.fill));
  draw();
  c.restore();
  return true;
}

/// Real text that lies over a panel: it turns light and dark round with it. [since] and [p] as for [impactFrames].
class Struck extends StatelessWidget {
  const Struck(this.since, this.moves, this.p, {super.key, required this.child});
  final double Function() since;
  final Listenable moves;
  final FxColors p;
  final Widget child;
  static final _none = _tones(const Color(0xFFFFFFFF), const Color(0xFF000000));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: moves,
        builder: (context, child) {
          final s = since(), on = s >= 0 && s < .168 && stage.strength.loud;
          return ImageFiltered(enabled: on, imageFilter: !on ? _none : (s < .084 ? _tones(p.fill, p.ink) : _tones(p.ink, p.fill)), child: child);
        },
        child: child,
      );
}

ui.ImageFilter _tones(Color light, Color dark) {
  const gain = 40.0, grey = [.2126 * gain, .7152 * gain, .0722 * gain, 0.0, -.26 * gain * 255];
  List<double> row(double light, double dark) => [light - dark, 0, 0, 0, dark * 255];
  return ui.ImageFilter.compose(
    outer: ColorFilter.matrix([...row(light.r, dark.r), ...row(light.g, dark.g), ...row(light.b, dark.b), 0, 0, 0, 1, 0]),
    inner: const ColorFilter.matrix([...grey, ...grey, ...grey, 0, 0, 0, 1, 0]),
  );
}

/// The slanted band across the panel with a picture in it: it wipes in from the right, stays, and leaves to the left,
/// while the picture drifts. [t] is the seconds since it began, [life] how long it takes.
void cutIn(Canvas c, Art art, String name, Rect band, double t, {double life = 1.5, required Color rail}) {
  if (t < 0 || t >= life || !stage.strength.loud) return;
  final p = (t / life * life * cockpitFps).floor() / (life * cockpitFps), inn = out(span(p, 0, .14)), gone = span(p, .8, 1) * span(p, .8, 1), w = band.width;
  // From the right edge to its place, then the right edge runs after it.
  final left = band.left + lerp(1, 0, inn) * w, right = band.left + lerp(.93, 0, gone) * w, lean = .07 * w;
  if (right - left < 1) return;
  Path slab(double top, double bottom) {
    double x(double from, double y) => from + lean * (1 - (y - band.top) / band.height);
    return poly([Offset(x(left, top), top), Offset(x(right, top), top), Offset(x(right, bottom), bottom), Offset(x(left, bottom), bottom)]);
  }

  final edge = max(2.0, w * .008), drift = lerp(.35, .65, span(p, 0, 1));
  c
    ..drawPath(slab(band.top - edge * 1.7, band.bottom + edge * 1.7), flat(steelInk))
    ..drawPath(slab(band.top - edge, band.bottom + edge), flat(rail))
    ..save()
    ..clipPath(slab(band.top, band.bottom));
  final image = art.drawing(name), wide = max(band.width * 1.14, band.height * image.aspect * 1.04), high = wide / image.aspect;
  art.draw(c, name, Rect.fromLTWH(band.left - (wide - w) * drift, band.top - (high - band.height) / 2, wide, high));
  c.restore();
}

/// A word that comes down on the panel as those of the original do: far too large, then a little too small, then right.
/// It leaves by shrinking. [big] is how large it begins.
void slam(Fx fx, String name, Offset at, {Offset? or, required double size, double rot = -.1, double life = 1.1, double big = 2.4}) {
  final word = Words.of(name), o = fx.layer.at;
  if (word == null || !stage.strength.loud || !fx.layer.open) return;
  final lean = rot + rnd(-.03, .03);
  var (width, mid) = word.fit(size * fx.scale, at + o, lean);
  if (or != null && (mid - at - o).dy.abs() > 14) {
    final (_, other) = word.fit(size * fx.scale, or + o, lean);
    if ((other - or - o).dy.abs() < (mid - at - o).dy.abs()) mid = other;
  }
  word.warm(width, fx.p);
  final from = mid - o;
  fx.add(life, loud: true, (c, k, t) {
    final f = twelfth(t) / cockpitFps, s = f < .16 ? lerp(big, .92, f / .16) : (f < .28 ? lerp(.92, 1, (f - .16) / .12) : fall(k, .84));
    if (s < .02) return;
    c
      ..translate(from.dx, from.dy)
      ..rotate(lean - (f < .16 ? .05 * (1 - f / .16) : 0));
    word.paint(c, width, s, fx.p);
  });
}

/// How far the whole panel is shaken at [t]; [much] in points.
Offset shake(double t, double much) {
  final f = twelfth(t).toDouble();
  return Offset(hash(f) - .5, (hash(f + 5) - .5) * .8) * much;
}

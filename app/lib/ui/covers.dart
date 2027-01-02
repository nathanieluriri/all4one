import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../data/fmt.dart';
import '../data/lang.dart';
import '../data/models.dart';
import '../theme/icon.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'flight.dart';

typedef _Art = void Function(Canvas c);

class _Poster {
  const _Poster(
    this.back,
    this.art,
    this.type,
    this.ink,
    this.size,
    this.line,
    this.by, {
    this.x = 10,
    this.top = 12,
    this.bottom = 64,
    this.byAt = 160,
    this.caps = true,
    this.w = 100,
  });
  final Color back, ink, by;
  final _Art art;
  final (String, FontWeight) type;
  final double size, line, x, top, bottom, byAt, w;
  final bool caps;
}

Paint _fill(Color c) => Paint()..color = c;
Paint _line(Color c, double w) => Paint()
  ..color = c
  ..style = PaintingStyle.stroke
  ..strokeWidth = w;
void _box(Canvas c, double x, double y, double w, double h, Color f, [double r = 0]) =>
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)), _fill(f));
void _dot(Canvas c, double x, double y, double w, double h, Color f) => c.drawOval(Rect.fromLTWH(x, y, w, h), _fill(f));

const _heavy = ('Reddit Sans Condensed', FontWeight.w800);
const _bold = ('Reddit Sans', FontWeight.w700);

/// The twelve posters from the design. Books without a cover get one of them,
/// picked by title, so each keeps the same one.
final _posters = <String, _Poster>{
  'waves': _Poster(
    Dye.navy,
    (c) {
      for (var i = 0; i < 5; i++) {
        c.drawOval(Rect.fromLTWH(-30 + i * 8, 70 + i * 16, 180, 120).deflate(1), _line(Dye.paper, 2));
      }
    },
    _heavy,
    Dye.paper,
    30,
    .88,
    Dye.mustard,
    bottom: 68,
  ),
  'peak': _Poster(
    Dye.ink,
    (c) {
      c
        ..save()
        ..translate(24, 40)
        ..rotate(12 * pi / 180)
        ..drawPath(
          Path()
            ..moveTo(35, 0)
            ..lineTo(65.3, 90)
            ..lineTo(4.7, 90)
            ..close(),
          _fill(Dye.mustard),
        )
        ..restore();
    },
    _heavy,
    Dye.paper,
    22,
    .9,
    Dye.mustard,
    bottom: 60,
  ),
  'pair': _Poster(
    Dye.paper,
    (c) {
      _dot(c, 14, 58, 58, 58, Dye.plum);
      _dot(c, 46, 58, 58, 58, Dye.vermilion);
    },
    _bold,
    Dye.plum,
    17,
    1,
    Dye.ink,
    caps: false,
    bottom: 56,
  ),
  'panels': _Poster(
    Dye.mustard,
    (c) {
      _box(c, 8, 46, 48, 52, Dye.navy, 2);
      _box(c, 62, 46, 48, 52, Dye.vermilion, 2);
      _box(c, 8, 104, 102, 48, Dye.teal, 2);
      _dot(c, 74, 58, 24, 24, Dye.paper);
    },
    _heavy,
    Dye.ink,
    17,
    .95,
    Dye.ink,
    x: 8,
    top: 10,
    bottom: 43,
    w: 104,
  ),
  'dial': _Poster(
    Dye.teal,
    (c) {
      for (var i = 0; i < 4; i++) {
        c.drawOval(Rect.fromLTWH(19 + i * 10, 52 + i * 10, 80 - i * 20, 80 - i * 20).deflate(.75), _line(Dye.paper, 1.5));
      }
      _box(c, 58, 62, 2, 30, Dye.mustard);
    },
    _heavy,
    Dye.paper,
    19,
    .92,
    Dye.mustard,
    bottom: 50,
  ),
  'moon': _Poster(
    Dye.ink,
    (c) {
      _dot(c, 30, 52, 74, 74, Dye.vermilion);
      _box(c, 0, 118, 118, 59, Dye.ink);
    },
    _heavy,
    Dye.paper,
    24,
    1,
    Dye.vermilion,
    top: 122,
    bottom: 156,
  ),
  'board': _Poster(
    Dye.forest,
    (c) {
      for (var y = 0; y < 3; y++) {
        for (var x = y.isEven ? 0 : 1; x < 6; x += 2) {
          _box(c, x * 20, 120 + y * 20, 20, 20, Dye.paper);
        }
      }
    },
    _bold,
    Dye.paper,
    15,
    1.05,
    Dye.mustard,
    caps: false,
    bottom: 92,
    byAt: 98,
  ),
  'lines': _Poster(
    Dye.vermilion,
    (c) {
      for (var i = 0; i < 4; i++) {
        _box(c, 0, 96 + i * 14, 118, 6, Dye.paper);
      }
    },
    _bold,
    Dye.paper,
    16,
    1,
    Dye.ink,
    caps: false,
    bottom: 90,
  ),
  'eyes': _Poster(
    Dye.plum,
    (c) {
      _dot(c, 36, 78, 14, 10, Dye.mustard);
      _dot(c, 66, 78, 14, 10, Dye.mustard);
    },
    _heavy,
    Dye.paper,
    15,
    .92,
    Dye.mustard,
    bottom: 72,
  ),
  'paper': _Poster(
    Dye.paper,
    (c) {
      for (var i = 0; i < 9; i++) {
        _box(c, 10, 70 + i * 9, i % 3 == 2 ? 60 : 98, 3, Dye.ink);
      }
    },
    _bold,
    Dye.ink,
    12,
    1.1,
    Dye.ink,
    caps: false,
    top: 14,
    bottom: 46,
    byAt: 48,
    w: 98,
  ),
  'strip': _Poster(
    Dye.vermilion,
    (c) {
      _box(c, 8, 40, 102, 64, Dye.paper, 2);
      _dot(c, 40, 52, 40, 40, Dye.mustard);
      _box(c, 8, 110, 48, 46, Dye.navy, 2);
      _box(c, 62, 110, 48, 46, Dye.mustard, 2);
    },
    _heavy,
    Dye.paper,
    12.5,
    1,
    Dye.paper,
    x: 8,
    top: 14,
    bottom: 38,
    byAt: 162,
    w: 104,
  ),
  'bear': _Poster(
    Dye.paper,
    (c) {
      _dot(c, 24, 70, 70, 70, Dye.mustard);
      _dot(c, 24, 64, 20, 20, Dye.mustard);
      _dot(c, 74, 64, 20, 20, Dye.mustard);
    },
    _bold,
    Dye.forest,
    19,
    .95,
    Dye.forest,
    caps: false,
    bottom: 62,
  ),
};

String posterFor(Item i) {
  final set = i.extra['art'] as String?;
  if (set != null) return set;
  final names = switch (i.kind) {
    Kind.comic => const ['panels', 'strip'],
    Kind.pdf => const ['paper', 'dial'],
    _ => const ['waves', 'peak', 'pair', 'dial', 'moon', 'board', 'lines', 'eyes', 'bear'],
  };
  final h = '${i.title}${i.author}'.codeUnits.fold(7, (a, b) => (a * 31 + b) & 0xffffff);
  return names[h % names.length];
}

class _PosterPainter extends CustomPainter {
  _PosterPainter(this.poster, this.title, this.author, {this.head = 0, this.side = 0});
  final _Poster poster;
  final String title, author;

  /// What lies over it at the top and in the lower right corner, in units of the poster.
  final double head, side;

  TextPainter _fit(String text, double top) {
    final room = poster.bottom - top;
    var size = poster.size;
    final longest = text.split(RegExp(r'\s+')).fold('', (a, b) => a.length > b.length ? a : b);
    while (true) {
      TextStyle style(double s) => TextStyle(
        fontFamily: poster.type.$1,
        fontFamilyFallback: T.letters,
        fontWeight: poster.type.$2,
        fontSize: s,
        height: poster.line,
        color: poster.ink,
        leadingDistribution: TextLeadingDistribution.even,
      );
      final tp = TextPainter(
        text: TextSpan(text: text, style: style(size)),
        textDirection: TextDirection.ltr,
        maxLines: 4,
        ellipsis: '…',
      )..layout(maxWidth: poster.w);
      final word = TextPainter(
        text: TextSpan(text: longest, style: style(size)),
        textDirection: TextDirection.ltr,
      )..layout();
      if ((tp.height <= room + .5 && word.width <= poster.w && !tp.didExceedMaxLines) || size <= 7) return tp;
      size -= size > 14 ? 1 : .5;
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / 118, size.height / 177)
      ..clipRect(const Rect.fromLTWH(0, 0, 118, 177))
      ..drawRect(const Rect.fromLTWH(0, 0, 118, 177), _fill(poster.back));
    poster.art(canvas);
    final top = max(head, poster.top);
    _fit(poster.caps ? title.toUpperCase() : title, top).paint(canvas, Offset(poster.x, top));
    if (author.isNotEmpty) {
      (TextPainter(
        text: TextSpan(
          text: author.toUpperCase(),
          style: TextStyle(fontFamily: 'Reddit Sans Condensed', fontFamilyFallback: T.letters, fontWeight: FontWeight.w500, fontSize: 8, height: 1, letterSpacing: .64, color: poster.by),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: min(86, 114 - poster.x - (poster.byAt > 140 ? side : 0)))).paint(canvas, Offset(poster.x, poster.byAt));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PosterPainter old) => old.poster != poster || old.title != title || old.author != author || old.head != head || old.side != side;
}

/// Subtitles would crowd a small poster.
String _short(String title) {
  final cut = title.split(RegExp(r'[;:]| \(')).first.trim();
  return cut.isEmpty ? title : cut;
}

class Cover extends StatelessWidget {
  const Cover(this.item, {super.key, required this.width, this.radius, this.head = 0, this.side = 0});
  final Item item;
  final double width;
  final double? radius;

  /// Points that a badge at the top and signs in the lower right corner take from a drawn cover.
  final double head, side;

  /// Told of a cover that isn't here but on another device.
  static void Function(Item item)? missing;

  @override
  Widget build(BuildContext context) {
    if (item.cover == null && item.extra['cover'] == true) missing?.call(item);
    final file = item.cover == null ? null : app.lib.coverPath(item);
    final poster = CustomPaint(
      size: Size(width, width * 1.5),
      painter: _PosterPainter(
        _posters[posterFor(item)]!,
        item.extra['short'] as String? ?? _short(item.title),
        item.extra['by'] as String? ?? item.author,
        head: head * 118 / width,
        side: side * 118 / width,
      ),
    );
    return Semantics(
      image: true,
      label: t('library.coverOf', {'title': item.title}),
      excludeSemantics: true,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius ?? max(1.8, width * .051)),
        child: SizedBox(
          width: width,
          height: width * 1.5,
          child: file == null
              ? poster
              : Image.file(
                  File(file),
                  fit: BoxFit.cover,
                  cacheWidth: (width * MediaQuery.devicePixelRatioOf(context)).round().clamp(40, 480),
                  gaplessPlayback: true,
                  frameBuilder: (context, child, frame, now) => now || frame != null ? child : CustomPaint(painter: _Blank(context.c.surface3, context.c.lineStrong)),
                  errorBuilder: (_, _, _) => poster,
                ),
        ),
      ),
    );
  }
}

/// The shape of a cover that is still being read.
class _Blank extends CustomPainter {
  const _Blank(this.back, this.line);
  final Color back, line;
  @override
  void paint(Canvas c, Size size) {
    final w = size.width;
    c.drawRect(Offset.zero & size, _fill(back));
    for (final (y, part) in const [(.14, .7), (.24, .5), (1.36, .4)]) {
      _box(c, w * .09, w * y, w * part, w * .055, line, w * .03);
    }
  }

  @override
  bool shouldRepaint(_Blank old) => old.back != back || old.line != line;
}

/// The cover as a picture of its own, for places outside the app's screens.
Future<ui.Image> coverImage(Item item, int w) async {
  final h = w * 3 ~/ 2, file = app.lib.coverPath(item), box = Offset.zero & Size(w.toDouble(), h.toDouble());
  final recorder = ui.PictureRecorder(), canvas = Canvas(recorder);
  try {
    if (file == null) throw const FileSystemException();
    final codec = await ui.instantiateImageCodec(await File(file).readAsBytes(), targetWidth: w);
    final cover = (await codec.getNextFrame()).image;
    paintImage(canvas: canvas, rect: box, image: cover, fit: BoxFit.cover);
    codec.dispose();
  } on Object {
    _PosterPainter(_posters[posterFor(item)]!, w < 80 ? '' : _short(item.title), w < 80 ? '' : item.author).paint(canvas, box.size);
  }
  return recorder.endRecording().toImage(w, h);
}

final _tints = <String, HSLColor>{};

/// The colour that stands out most on a cover.
Future<HSLColor> coverColor(Item item) async {
  final key = '${item.id}|${item.cover}|${item.title}';
  if (_tints[key] case final done?) return done;
  final image = await coverImage(item, 24);
  final data = (await image.toByteData())!;
  image.dispose();
  final hues = List.filled(24, 0.0), sat = List.filled(24, 0.0), turn = List.filled(24, 0.0);
  for (var i = 0; i < data.lengthInBytes; i += 4) {
    final c = HSLColor.fromColor(Color.fromARGB(255, data.getUint8(i), data.getUint8(i + 1), data.getUint8(i + 2)));
    final strong = c.saturation * (1 - (c.lightness * 2 - 1).abs()), weight = strong * strong, k = (c.hue / 15).floor() % 24;
    hues[k] += weight;
    sat[k] += c.saturation * weight;
    turn[k] += c.hue * weight;
  }
  var best = 0;
  for (var i = 1; i < 24; i++) {
    if (hues[i] > hues[best]) best = i;
  }
  final found = hues[best] > 2;
  return _tints[key] = found ? HSLColor.fromAHSL(1, (turn[best] / hues[best]) % 360, (sat[best] / hues[best]).clamp(0, 1), .5) : const HSLColor.fromAHSL(1, 262, .25, .5);
}

/// The colour behind the words while listening: from the cover, but always calm
/// enough to read on.
Color backTint(HSLColor? cover, A4Colors c) {
  if (cover == null) return c.canvas;
  if (!c.dark) return HSLColor.fromAHSL(1, cover.hue, (cover.saturation * .7).clamp(.12, .55), .90).toColor();
  return HSLColor.fromAHSL(1, cover.hue, (cover.saturation * .62).clamp(.14, .46), c.canvas == const Color(0xFF000000) ? .09 : .155).toColor();
}

/// The same as [backTint], lighter at the top of the screen, 0, than at its end, 1.
Color backAt(HSLColor? cover, A4Colors c, double at) {
  if (cover == null) return c.canvas;
  final mid = HSLColor.fromColor(backTint(cover, c)), by = c.dark ? 1.42 - .84 * at : 1.03 - .06 * at;
  return mid.withLightness((mid.lightness * by).clamp(0, 1)).toColor();
}

/// A blurred cover to put behind a page. It is blurred once, at the size of a
/// stamp, so scrolling over it costs nothing.
class SoftCover extends StatefulWidget {
  const SoftCover(this.item, {super.key});
  final Item item;

  @override
  State<SoftCover> createState() => _SoftCoverState();
}

class _SoftCoverState extends State<SoftCover> {
  ui.Image? _image;
  HSLColor? _tint;
  String? _of;

  @override
  void initState() {
    super.initState();
    _make();
  }

  @override
  void didUpdateWidget(SoftCover old) {
    super.didUpdateWidget(old);
    _make();
  }

  Future<void> _make() async {
    const w = 48, h = 72;
    final item = widget.item, file = app.lib.coverPath(item), of = '${item.id}|$file|${item.title}';
    if (_of == of) return;
    _of = of;
    final recorder = ui.PictureRecorder(), soft = Canvas(recorder);
    soft.saveLayer(null, Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: 2.4, sigmaY: 2.4, tileMode: TileMode.clamp));
    try {
      if (file == null) throw const FileSystemException();
      final codec = await ui.instantiateImageCodec(await File(file).readAsBytes(), targetWidth: w);
      final cover = (await codec.getNextFrame()).image;
      paintImage(canvas: soft, rect: const Rect.fromLTWH(0, 0, 48, 72), image: cover, fit: BoxFit.cover);
    } on Object {
      _PosterPainter(_posters[posterFor(item)]!, '', '').paint(soft, const Size(48, 72));
    }
    soft.restore();
    final image = await recorder.endRecording().toImage(w, h), tint = await coverColor(item);
    if (!mounted || _of != of) return image.dispose();
    setState(() {
      _tint = tint;
      _image?.dispose();
      _image = image;
    });
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _image == null
      ? const SizedBox.expand()
      // On a light page a dark cover would only be a grey cloud, so its colour stands for it.
      : !context.c.dark ? ColoredBox(color: _tint == null ? context.c.canvas : Color.lerp(context.c.canvas, backTint(_tint, context.c), .85)!, child: const SizedBox.expand()) : SizedBox.expand(
          child: RawImage(image: _image, fit: BoxFit.cover, alignment: const Alignment(0, .4), filterQuality: FilterQuality.medium, opacity: const AlwaysStoppedAnimation(.2)),
        );
}

class FormatBadge extends StatelessWidget {
  const FormatBadge(this.fmt, {super.key, this.audio = false, this.over = true});
  final String fmt;
  final bool audio;

  /// Whether it sits on a cover rather than on the page.
  final bool over;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final night = A4Colors.night;
    return DecoratedBox(
      decoration: BoxDecoration(color: over ? A4Colors.scrim : c.surface3, borderRadius: BorderRadius.circular(4)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Text(fmt.toUpperCase(), style: T.badge.copyWith(color: over ? (audio ? night.listenText : night.text) : (audio ? c.listenText : c.text))),
      ),
    );
  }
}

class CountBadge extends StatelessWidget {
  const CountBadge(this.item, {super.key});
  final Item item;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return DecoratedBox(
      decoration: BoxDecoration(color: item.isAudio ? c.listen : c.accent, borderRadius: BorderRadius.circular(4)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Text(item.count, style: T.labelS.copyWith(color: item.isAudio ? A4Colors.night.inverse : c.onAccent)),
      ),
    );
  }
}

class BookTile extends StatelessWidget {
  const BookTile(this.item, {super.key, required this.width, this.selected = false, this.selecting = false});
  final Item item;
  final double width;
  final bool selected, selecting;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final h = width * 1.5, started = item.progress > 0 && !item.finished, paired = !item.isAudio && item.pair != null;
    // On a small cover, or a picture of one, badges would lie on the title.
    final over = width >= (item.cover == null ? 104 : 140), signs = [if (item.finished) 0, if (paired) 1].length;
    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Standing(
            item.id,
            child: SizedBox(
              width: width,
              height: h,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Stack(
                  children: [
                    Cover(item, width: width, radius: 0, head: over ? 30 : 0, side: signs * 26),
                    if (selected) Positioned.fill(child: ColoredBox(color: c.accent.withValues(alpha: .2))),
                    if (over)
                      Positioned(
                        left: 6,
                        right: 6,
                        top: 6,
                        child: MediaQuery.withClampedTextScaling(
                          maxScaleFactor: 1.1,
                          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Expanded(child: Align(alignment: Alignment.topLeft, child: FittedBox(fit: BoxFit.scaleDown, child: CountBadge(item)))),
                            const SizedBox(width: 2),
                            FormatBadge(item.badge, audio: item.isAudio),
                          ]),
                        ),
                      ),
                    if (started) ...[
                      Positioned(left: 0, right: 0, bottom: 0, height: 4, child: ColoredBox(color: item.cover == null ? A4Colors.scrim : A4Colors.glass)),
                      Positioned(
                        left: 0,
                        bottom: 0,
                        height: 4,
                        width: max(3, width * item.progress),
                        child: ColoredBox(color: item.isAudio ? c.listen : c.accent),
                      ),
                    ],
                    if (!selecting)
                      Positioned(
                        right: 6,
                        bottom: started ? 10 : 6,
                        child: Row(children: [
                          if (item.finished) _Round(c.success, A4Icons.check, A4Colors.night.inverse, 22, t('common.finished')),
                          if (signs == 2) const SizedBox(width: 4),
                          if (paired) _Round(c.listen, A4Icons.headphones, A4Colors.night.inverse, 22, t('library.hasAudiobook')),
                        ]),
                      ),
                    if (selected) ...[
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            border: Border.all(color: c.accent, width: 3),
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                      Positioned(right: 6, bottom: 6, child: _Round(c.accent, A4Icons.check, c.onAccent, 28, t('library.picked'))),
                    ],
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            item.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: T.titleS.copyWith(color: c.text),
          ),
          if (item.author.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              item.author,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: T.bodyS.copyWith(color: c.text3),
            ),
          ],
          if (!over) ...[
            const SizedBox(height: 4),
            Text('${item.badge} · ${item.count}', maxLines: 1, overflow: TextOverflow.ellipsis, style: T.bodyS.copyWith(color: item.isAudio ? c.listenText : c.text3)),
          ],
        ],
      ),
    );
  }
}

class _Round extends StatelessWidget {
  const _Round(this.color, this.icon, this.ink, this.size, this.label);
  final Color color, ink;
  final IconPaths icon;
  final double size;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    child: A4Icon(icon, size: size * .64, color: ink, label: label),
  );
}

import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../formats/book.dart';
import '../formats/zip.dart' show resolvePath;
import '../theme/tokens.dart';

/// For systems that have no font called monospace.
const codeFonts = ['Consolas', 'Menlo', 'Courier New'];

/// How the text is set. Two looks that are equal give the same pages.
class PageLook {
  const PageLook({required this.family, required this.size, required this.line, required this.gap, required this.justify, required this.text, required this.link, required this.quiet, this.own = false});
  final String family;
  final double size, line, gap;
  final bool justify, own;
  final Color text, link, quiet;

  @override
  bool operator ==(Object o) =>
      o is PageLook && o.family == family && o.size == size && o.line == line && o.gap == gap && o.justify == justify && o.own == own && o.text == text && o.link == link;
  @override
  int get hashCode => Object.hash(family, size, line, gap, justify, own, text, link);
}

class Line {
  Line(this.start, this.end, this.top, this.height, this.baseline);

  /// Offsets inside the block's own text.
  final int start, end;
  final double top, height, baseline;
}

class Laid {
  Laid(this.block, this.x, this.gap);
  final Block block;
  final double x, gap;
  TextPainter? tp;

  /// 1 when a first-line indent sits in front of the text.
  int shift = 0;
  List<Line> lines = const [];
  double height = 0;
  ui.Image? picture;
  Size pictureSize = Size.zero;
  double pictureX = 0;
  TextPainter? marker;
  final raised = <(TextPainter, Offset)>[];

  int lineAt(int offset) {
    for (var i = lines.length - 1; i >= 0; i--) {
      if (offset >= lines[i].start) return i;
    }
    return 0;
  }

  List<Rect> boxes(int from, int to) => tp == null
      ? const []
      : [
          for (final b in tp!.getBoxesForSelection(TextSelection(baseOffset: from + shift, extentOffset: to + shift), boxHeightStyle: ui.BoxHeightStyle.strut)) b.toRect(),
        ];
}

/// Some lines of a block, put at [y].
class Slice {
  const Slice(this.index, this.from, this.to, this.y);
  final int index, from, to;
  final double y;
}

class PageSpec {
  PageSpec(this.slices, this.start, this.end);
  final List<Slice> slices;
  final int start, end;
}

class SectionLayout {
  SectionLayout(this.doc, this.laid, this.width);
  final SectionDoc doc;
  final List<Laid> laid;
  final double width;
  List<PageSpec> pages = const [];

  int pageOf(int offset) {
    for (var i = pages.length - 1; i > 0; i--) {
      if (pages[i].start <= offset) return i;
    }
    return 0;
  }

  double topOf(Slice s) => laid[s.index].lines.isEmpty ? 0 : laid[s.index].lines[s.from].top;
  double heightOf(Slice s) {
    final l = laid[s.index];
    if (l.lines.isEmpty) return l.height;
    return l.lines[s.to].top + l.lines[s.to].height - l.lines[s.from].top;
  }
}

const _headScale = [1.0, 1.44, 1.28, 1.14, 1.05, 1.0, 1.0];

TextStyle bodyStyle(PageLook k) => TextStyle(
      fontFamily: k.family,
      fontFamilyFallback: T.letters,
      fontSize: k.size,
      height: k.line,
      color: k.text,
      fontWeight: FontWeight.w400,
      leadingDistribution: TextLeadingDistribution.even,
    );

/// Sets a section in [width]. Long ones hand back control now and then so the
/// app keeps moving.
Future<SectionLayout> laySection(SectionDoc doc, PageLook k, double width, double maxImage, Map<String, ui.Image> pictures) async {
  final out = <Laid>[];
  final watch = Stopwatch()..start();
  for (final b in doc.blocks) {
    out.add(_lay(b, k, width, maxImage, pictures, out.isEmpty));
    if (watch.elapsedMilliseconds > 7) {
      await Future<void>.delayed(Duration.zero);
      watch.reset();
    }
  }
  return SectionLayout(doc, out, width);
}

Laid _lay(Block b, PageLook k, double width, double maxImage, Map<String, ui.Image> pictures, bool first) {
  final em = k.size;
  final plain = b.kind == BlockKind.text && b.indent <= 0 && b.marker == null;
  var before = b.before;
  if (plain && before < .5 && !first) before = max(before, .55);
  final gap = first ? 0.0 : before * em * (b.kind == BlockKind.heading ? 1 : k.gap);
  final left = min(b.left * em, width * .3), right = min(b.right * em, width * .2);
  final l = Laid(b, left, gap);
  final room = max(60.0, width - left - right);

  if (b.kind == BlockKind.rule) {
    l.height = em * 1.6;
    return l;
  }
  if (b.kind == BlockKind.image) {
    final img = pictures[b.image];
    l.picture = img;
    if (img == null) {
      l.height = 0;
      return l;
    }
    final scale = min(min(room / img.width, maxImage / img.height), img.width < 60 && img.height < 60 ? 1.0 : 2.0);
    l.pictureSize = Size(img.width * scale, img.height * scale);
    l.pictureX = (room - l.pictureSize.width) / 2;
    l.height = l.pictureSize.height;
    return l;
  }

  final head = b.kind == BlockKind.heading;
  final pre = b.kind == BlockKind.pre;
  var base = bodyStyle(k);
  if (head) {
    final size = k.size * _headScale[b.level.clamp(1, 6)];
    base = base.copyWith(fontSize: size, height: 1.24, fontWeight: FontWeight.w700, letterSpacing: b.level < 3 ? size * -.0115 : 0);
  }
  if (pre) base = base.copyWith(fontFamily: 'monospace', fontFamilyFallback: codeFonts, fontSize: k.size * .84, height: 1.4);

  final children = <InlineSpan>[];
  final raise = <Span>[];
  var uneven = false, at = 0;
  void push(int from, int to, Span? s) {
    if (to <= from) return;
    var t = b.text.substring(from, to), style = base;
    if (s != null) {
      final m = s.marks;
      var size = base.fontSize!;
      if (!head || k.own) size *= k.own ? s.scale : s.scale.clamp(.8, 1.35);
      if (m & Mark.smallCaps != 0 && t.toUpperCase().length == t.length) {
        t = t.toUpperCase();
        size *= .84;
      }
      final up = m & (Mark.sup | Mark.sub) != 0;
      if (up) size = base.fontSize! * .66;
      if (size > base.fontSize! * 1.01) uneven = true;
      style = base.copyWith(
        fontSize: size,
        height: up ? .5 : base.height,
        fontWeight: m & Mark.bold != 0 ? FontWeight.w700 : null,
        fontStyle: m & Mark.italic != 0 ? FontStyle.italic : null,
        fontFamily: m & Mark.mono != 0 ? 'monospace' : null,
        fontFamilyFallback: m & Mark.mono != 0 ? codeFonts : null,
        color: up ? const Color(0x00000000) : (s.href != null ? k.link : null),
        decoration: TextDecoration.combine([
          if (m & Mark.underline != 0) TextDecoration.underline,
          if (m & Mark.strike != 0) TextDecoration.lineThrough,
        ]),
        decorationColor: s.href != null ? k.link : k.text,
      );
      if (up) raise.add(Span(from, to, m, s.scale, s.href));
    }
    children.add(TextSpan(text: t, style: style));
  }

  for (final s in b.spans) {
    if (s.start < at) continue;
    push(at, s.start, null);
    push(s.start, s.end, s);
    at = s.end;
  }
  push(at, b.text.length, null);

  final center = b.align == 'center' || b.align == '-webkit-center';
  final align = center
      ? TextAlign.center
      : b.align == 'right' || b.align == 'end'
          ? TextAlign.right
          : k.justify && !head && !pre
              ? TextAlign.justify
              : TextAlign.left;
  final indent = center || head ? 0.0 : (b.indent * em).clamp(0.0, room * .3);
  if (indent > 0) l.shift = 1;
  final tp = l.tp = TextPainter(
    text: TextSpan(style: base, children: [
      if (indent > 0) const WidgetSpan(child: SizedBox()),
      ...children,
    ]),
    textDirection: _isRtl(b.text) ? TextDirection.rtl : TextDirection.ltr,
    textAlign: align,
    strutStyle: uneven ? null : StrutStyle(fontFamily: base.fontFamily, fontSize: base.fontSize, height: base.height, forceStrutHeight: true, leadingDistribution: TextLeadingDistribution.even),
  );
  if (indent > 0) tp.setPlaceholderDimensions([PlaceholderDimensions(size: Size(indent, 1), alignment: PlaceholderAlignment.top)]);
  tp.layout(minWidth: room, maxWidth: room);

  final metrics = tp.computeLineMetrics();
  final lines = <Line>[];
  var top = 0.0, from = 0;
  for (final (i, m) in metrics.indexed) {
    var stop = b.text.length;
    if (i < metrics.length - 1) {
      stop = max(from, tp.getLineBoundary(TextPosition(offset: from + l.shift)).end - l.shift);
      if (stop < b.text.length && b.text[stop] == '\n') {
        stop++;
      } else {
        while (stop < b.text.length && b.text[stop] == ' ') {
          stop++;
        }
      }
    }
    lines.add(Line(from, stop, top, m.height, m.baseline));
    from = stop;
    top += m.height;
  }
  // A paragraph without a letter has no line, but it has its room.
  if (lines.isEmpty) lines.add(Line(0, b.text.length, 0, tp.height, tp.height));
  l
    ..lines = lines
    ..height = tp.height;

  for (final s in raise) {
    final box = l.boxes(s.start, s.end).firstOrNull;
    if (box == null) continue;
    final line = l.lines[l.lineAt(s.start)];
    final small = TextPainter(
      text: TextSpan(text: b.text.substring(s.start, s.end), style: base.copyWith(fontSize: base.fontSize! * .66, height: 1, color: s.href != null ? k.link : k.text)),
      textDirection: TextDirection.ltr,
    )..layout();
    final up = s.marks & Mark.sup != 0 ? base.fontSize! * .95 : base.fontSize! * .45;
    l.raised.add((small, Offset(box.left, line.baseline - up)));
  }
  if (b.marker != null) {
    l.marker = TextPainter(text: TextSpan(text: b.marker, style: base), textDirection: TextDirection.ltr, strutStyle: tp.strutStyle)..layout();
  }
  return l;
}

bool _isRtl(String t) {
  final m = RegExp(r'[\p{L}]', unicode: true).firstMatch(t);
  if (m == null) return false;
  final c = m[0]!.runes.first;
  return c >= 0x590 && c < 0x8ff || c >= 0xfb1d && c < 0xfdff || c >= 0xfe70 && c < 0xfeff;
}

/// Cuts the section into pages of [height].
void paginate(SectionLayout s, double height) {
  final pages = <PageSpec>[];
  var slices = <Slice>[];
  var y = 0.0;
  void flush() {
    if (slices.isEmpty) return;
    final a = s.laid[slices.first.index], b = s.laid[slices.last.index];
    final start = a.block.start + (a.lines.isEmpty ? 0 : a.lines[slices.first.from].start);
    final end = b.block.start + (b.lines.isEmpty ? b.block.length : b.lines[slices.last.to].end);
    pages.add(PageSpec(slices, start, end));
    slices = [];
    y = 0;
  }

  for (var i = 0; i < s.laid.length; i++) {
    final l = s.laid[i];
    if (l.block.pageBreak) flush();
    var gap = y == 0 ? 0.0 : l.gap;
    if (l.lines.isEmpty) {
      if (l.height == 0) continue;
      if (y > 0 && y + gap + l.height > height) {
        flush();
        gap = 0;
      }
      slices.add(Slice(i, 0, 0, y + gap));
      y += gap + l.height;
      continue;
    }
    if (l.block.kind == BlockKind.heading && y > 0) {
      var need = gap + l.height;
      final next = i + 1 < s.laid.length ? s.laid[i + 1] : null;
      if (next != null) need += next.gap + (next.lines.isEmpty ? min(next.height, height * .4) : next.lines.first.height * min(2, next.lines.length));
      if (y + need > height) {
        flush();
        gap = 0;
      }
    }
    var from = 0;
    while (from < l.lines.length) {
      y += gap;
      final top = l.lines[from].top;
      var to = from;
      while (to < l.lines.length && y + l.lines[to].top + l.lines[to].height - top <= height + .5) {
        to++;
      }
      final left = l.lines.length - to;
      if (to > from && left > 0) {
        if (to - from == 1 && y > 0 && l.lines.length > 2) {
          to = from;
        } else if (left == 1 && to - from > 2) {
          to--;
        }
      }
      if (to == from) {
        if (slices.isEmpty) {
          to = from + 1;
        } else {
          flush();
          gap = 0;
          continue;
        }
      }
      slices.add(Slice(i, from, to - 1, y));
      y += l.lines[to - 1].top + l.lines[to - 1].height - top;
      from = to;
      gap = 0;
      if (from < l.lines.length) flush();
    }
  }
  flush();
  if (pages.isEmpty) pages.add(PageSpec(const [], 0, s.doc.length));
  s.pages = pages;
}

/// Loads every picture a section shows.
Future<Map<String, ui.Image>> loadPictures(RawBook book, int section, SectionDoc doc) async {
  final out = <String, ui.Image>{};
  for (final b in doc.blocks) {
    final src = b.image;
    if (src == null || out.containsKey(src)) continue;
    final bytes = await pictureBytes(book, section, src);
    if (bytes == null) continue;
    try {
      final codec = await ui.instantiateImageCodecWithSize(await ui.ImmutableBuffer.fromUint8List(bytes), getTargetSize: (w, h) {
        const most = 1600;
        return w > most || h > most ? ui.TargetImageSize(width: w >= h ? most : null, height: h > w ? most : null) : const ui.TargetImageSize();
      });
      out[src] = (await codec.getNextFrame()).image;
    } on Object {
      continue;
    }
  }
  return out;
}

Future<Uint8List?> pictureBytes(RawBook book, int section, String src) async {
  if (src.startsWith('data:')) {
    try {
      return Uri.parse(src).data?.contentAsBytes();
    } on FormatException {
      return null;
    }
  }
  try {
    return await book.resource(resolvePath(book.sections[section].id, src)) ?? await book.resource(src);
  } on Object {
    return null;
  }
}

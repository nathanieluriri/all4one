import 'dart:async';
import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart';

import '../data/lang.dart';
import '../data/models.dart';
import '../motion/haptics.dart';
import '../reader/layout.dart' show codeFonts;
import '../reader/pdf_script.dart';
import '../reader/piece.dart' show paintNoteSign;
import '../reader/reflow.dart';
import '../theme/icon.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'marks_sheet.dart';
import 'pdf_voice.dart';
import 'reader_look.dart';
import 'soon.dart';
import 'widgets.dart';

/// The words of the file set again at the reader's own size.
class Reflow extends StatefulWidget {
  const Reflow({super.key, required this.file, required this.start, required this.onReady, required this.onPage, required this.onTap, this.onDrag, this.voice, this.low = 0, this.below = 0, this.onPick, this.marks = const [], this.ribbons = const {}, this.found = const []});
  final PdfDocumentRef file;
  final int start;
  final ValueChanged<int> onReady, onPage;

  /// Tells which letter of which page was tapped, if any.
  final void Function(int? page, int? letter) onTap;
  final VoidCallback? onDrag;

  /// Tells which words were picked, and where they are on the printed page.
  final ValueChanged<PickedWords>? onPick;

  /// Highlights, and the pages with a bookmark.
  final List<Saved> marks;
  final Set<int> ribbons;

  /// Words that were found: page, first letter, the one after the last, and
  /// whether it is the one to look at.
  final List<(int, int, int, bool)> found;

  /// Set while the file is read out.
  final PageVoice? voice;

  /// Room to keep free at the bottom.
  final double low;

  /// How much of the top is covered at the start.
  final double below;
  @override
  State<Reflow> createState() => ReflowState();
}

class PickedWords {
  const PickedWords(this.page, this.from, this.to, this.text, this.boxes);

  /// The first letter in the text of the page, and the one after the last.
  final int page, from, to;
  final String text;
  final List<Rect> boxes;
}

class ReflowState extends State<Reflow> {
  final _center = GlobalKey();
  final _keys = <int, GlobalKey>{};
  final _sheets = <int, Future<PdfSheet>>{};
  final _texts = <int, Future<List<ReflowBlock>>>{};
  final _paras = <_ParaState>{};
  late int _from = widget.start;
  int _epoch = 0;
  late ScrollController scroll = _from == 0 ? ScrollController() : ScrollController(initialScrollOffset: -widget.below);
  Timer? _settle;
  Offset _down = Offset.zero;
  DateTime _downAt = DateTime(0);
  bool _skip = false;
  (int page, int from, int to)? _anchor;
  final _picked = ValueNotifier<(int page, int from, int to)?>(null);
  final _read = <int, PdfSheet>{};
  final _spans = <String, (int, int)?>{};

  void _pick(Offset at, {bool start = false}) {
    (int, int, int)? hit;
    for (final p in _paras) {
      final w = p.wordAt(at, near: !start);
      if (w != null) hit = (p.widget.page, w.$1, w.$2);
    }
    if (start) _anchor = hit;
    final a = _anchor;
    if (hit == null || a == null || hit.$1 != a.$1) return;
    final now = (a.$1, min(a.$2, hit.$2), max(a.$3, hit.$3));
    if (now == _picked.value) return;
    _picked.value = now;
    final sheet = _read[now.$1];
    if (sheet == null) return;
    final boxes = <Rect>[];
    for (var i = now.$2; i < now.$3; i++) {
      final b = sheet.box(i);
      if (b == null) continue;
      if (boxes.isNotEmpty && (boxes.last.center.dy - b.center.dy).abs() < max(b.height, boxes.last.height) * .6) {
        boxes.last = boxes.last.expandToInclude(b);
      } else {
        boxes.add(b);
      }
    }
    widget.onPick?.call(PickedWords(now.$1, now.$2, now.$3, sheet.text.fullText.substring(now.$2, now.$3).replaceAll('\u0002', '').replaceAll(RegExp(r'\s+'), ' ').trim(), boxes));
  }

  void unpick() => _picked.value = null;

  /// Which letters of its page a highlight covers.
  (int, int)? _span(Saved s) => _spans.putIfAbsent(s.id, () {
        final sheet = _read[s.place['page']], boxes = [for (final b in markBoxes(s)) b.inflate(.002)];
        if (sheet == null) return null;
        var a = -1, z = -1;
        for (var i = 0; i < sheet.text.charRects.length; i++) {
          final c = sheet.box(i)?.center;
          if (c == null || !boxes.any((b) => b.contains(c))) continue;
          if (a < 0) a = i;
          z = i + 1;
        }
        return a < 0 ? null : (a, z);
      });

  Saved? markAt(int page, int letter) => widget.marks.where((s) => s.place['page'] == page && _read[page] != null && switch (_span(s)) { (final a, final z) => letter >= a && letter < z, null => false }).firstOrNull;

  /// Where some letters are on the screen now.
  List<Rect> boxesOf(int page, int from, int to) => [for (final p in _paras) if (p.widget.page == page) ...p.boxesOf(from, to)];
  List<Rect> boxesOfMark(Saved s) => _read[s.place['page']] == null ? const [] : switch (_span(s)) { (final a, final z) => boxesOf(s.place['page'] as int, a, z), null => const [] };

  @override
  void dispose() {
    _settle?.cancel();
    scroll.dispose();
    _picked.dispose();
    super.dispose();
  }

  /// Puts page [p] right [below] the bar at the top.
  void jump(int p, {double below = 0}) {
    final old = scroll;
    setState(() {
      _from = p;
      _epoch++;
      scroll = ScrollController(initialScrollOffset: p == 0 ? 0 : -below);
      _keys.clear();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  /// Brings some letters into view, a third of the way down.
  Future<void> reveal(int p, int from, int to, {double below = 0, double low = 0}) async {
    for (var i = 0; i < 40; i++) {
      if (!mounted) return;
      final b = boxesOf(p, from, to).firstOrNull;
      if (b != null && scroll.hasClients) {
        final at = scroll.position, room = at.viewportDimension;
        if (b.top > below + 12 && b.bottom < room - low) return;
        final y = (at.pixels + b.center.dy - below - (room - below - low) * .33).clamp(at.minScrollExtent, at.maxScrollExtent);
        return at.animateTo(y, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic);
      }
      if (i == 0) jump(p, below: below);
      await Future<void>.delayed(const Duration(milliseconds: 40));
    }
  }

  void page(int dir) {
    final s = scroll.position;
    s.animateTo((s.pixels + dir * s.viewportDimension * .86).clamp(s.minScrollExtent, s.maxScrollExtent), duration: const Duration(milliseconds: 220), curve: Curves.easeOutCubic);
  }

  /// The box of the word being said, counted from the start of the scrolled
  /// text, or null while it isn't laid out.
  Rect? get spoken {
    if (!scroll.hasClients) return null;
    final here = context.findRenderObject() as RenderBox?;
    for (final p in _paras) {
      final r = p.wordBox(here);
      if (r != null) return r.translate(0, scroll.position.pixels);
    }
    return null;
  }

  Offset get origin => Offset(0, scroll.hasClients ? -scroll.position.pixels : 0);

  final _narrow = <ReflowBlock, (int, ReflowBlock)>{};
  ReflowBlock _wrapped(ReflowBlock b, int columns) {
    final old = _narrow[b];
    if (old != null && old.$1 == columns) return old.$2;
    final now = wrapCode(b, columns);
    _narrow[b] = (columns, now);
    return now;
  }

  Future<List<ReflowBlock>> _text(PdfDocument doc, int i) =>
      _texts[i] ??= blocksOf(i, doc.pages.length, (p) => _sheets[p] ??= doc.pages[p].ensureLoaded().then(PdfSheet.read).then((s) => _read[p] = s));

  /// The first letter that can be read below [top], and its page.
  (int, int)? firstBelow(double top) {
    (double, int, int)? best;
    for (final p in _paras) {
      final (y, letter) = p.letterBelow(top) ?? (double.infinity, -1);
      if (letter >= 0 && y < (best?.$1 ?? double.infinity)) best = (y, p.widget.page, letter);
    }
    return best == null ? null : (best.$2, best.$3);
  }

  /// Tells again which page is in view.
  void tell() => _look();

  bool _moved(ScrollNotification n) {
    if (n is UserScrollNotification && n.direction != ScrollDirection.idle) widget.onDrag?.call();
    _settle ??= Timer(const Duration(milliseconds: 160), () {
      _settle = null;
      if (mounted) _look();
    });
    return false;
  }

  void _look() {
      for (final e in _keys.entries.toList()..sort((a, b) => a.key - b.key)) {
        final box = e.value.currentContext?.findRenderObject() as RenderBox?;
        if (box == null || !box.attached) continue;
        if (box.localToGlobal(Offset(0, box.size.height)).dy > 120) return widget.onPage(e.key);
      }
  }

  void _tap() {
    if (_skip) {
      _skip = false;
      return;
    }
    for (final p in _paras) {
      final k = p.letterAt(_down);
      if (k != null) return widget.onTap(p.widget.page, k);
    }
    widget.onTap(null, null);
  }

  @override
  Widget build(BuildContext context) {
    final s = app.settings, ink = PageInk.of(context, s.readerTheme);
    final size = MediaQuery.sizeOf(context), pad = MediaQuery.paddingOf(context);
    final style = TextStyle(fontFamily: s.readerFont == 'book' ? 'Literata' : s.readerFont, fontFamilyFallback: T.letters, fontSize: MediaQuery.textScalerOf(context).scale(s.readerSize), height: s.readerLine, color: ink.text, decoration: TextDecoration.none, fontWeight: FontWeight.w400, leadingDistribution: TextLeadingDistribution.even);
    return PdfDocumentViewBuilder(
      documentRef: widget.file,
      builder: (context, doc) {
        if (doc == null) return LinesSoon(ink: PageInk.of(context, app.settings.readerTheme).text, label: t('pdf.opening'), size: app.settings.readerSize, margin: app.settings.readerMargin, top: widget.below + 24);
        widget.onReady(doc.pages.length);
        final code = style.copyWith(fontFamily: 'monospace', fontFamilyFallback: codeFonts, fontSize: style.fontSize! * .80, height: 1.45), wide = min(720.0, size.width - max(s.readerMargin, 20) * 2);
        final letter = (TextPainter(text: TextSpan(text: 'mmmmmmmmmm', style: code), textDirection: TextDirection.ltr)..layout()).width / 10, columns = max(12, ((wide - 25) / letter).floor());
        Widget page(int i) => Center(
              child: SizedBox(
                key: _keys[i] ??= GlobalKey(),
                width: wide,
                child: FutureBuilder(
                  future: _text(doc, i),
                  builder: (context, read) => Padding(
                    padding: const EdgeInsets.only(bottom: 28),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Row(children: [
                          Text(t('common.page', {'n': i + 1}), style: T.labelM.copyWith(color: ink.quiet)),
                          if (widget.ribbons.contains(i)) Padding(padding: const EdgeInsets.only(left: 6), child: A4Icon(A4Icons.bookmark, size: 16, filled: true, color: ink.link)),
                          const SizedBox(width: 12),
                          Expanded(child: Container(height: 1, color: ink.quiet.withValues(alpha: .25))),
                        ]),
                      ),
                      if (!read.hasData)
                        const SizedBox(height: 400)
                      else if (read.data!.isEmpty)
                        AspectRatio(aspectRatio: doc.pages[i].width / doc.pages[i].height, child: PdfPageView(document: doc, pageNumber: i + 1, decoration: const BoxDecoration()))
                      else
                        for (final b in read.data!.map((b) => b.looks == Looks.code ? _wrapped(b, columns) : b))
                          Padding(
                            padding: EdgeInsets.only(bottom: style.fontSize! * (b.looks == Looks.row ? .1 : .55 * s.readerGap), top: b.heading ? style.fontSize! * .5 : 0),
                            child: _Para(
                              this,
                              b,
                              i,
                              align: s.readerJustify && b.looks == Looks.text ? TextAlign.justify : TextAlign.start,
                              style: switch (b.looks) {
                                Looks.heading => style.copyWith(fontSize: style.fontSize! * min(1.6, b.size), fontWeight: FontWeight.w700, height: 1.3),
                                Looks.code => code,
                                _ => style,
                              },
                              dark: ink.dark,
                              voice: widget.voice,
                              found: [for (final (p, a, z, here) in widget.found) if (p == i) (a, z, here)],
                              marks: [
                                for (final s in widget.marks)
                                  if (s.place['page'] == i && _read[i] != null)
                                    if (_span(s) case (final a, final z)) (a, z, markColors[s.color % 4], s.note.isNotEmpty),
                              ],
                            ),
                          ),
                    ]),
                  ),
                ),
              ),
            );
        return Listener(
            onPointerDown: (e) {
              final now = DateTime.now(), twice = now.difference(_downAt).inMilliseconds < 380 && (e.position - _down).distance < 8;
              _down = e.position;
              _downAt = now;
              _anchor = null;
              if (e.kind != PointerDeviceKind.mouse || !twice) return;
              _pick(e.position, start: true);
              _skip = _anchor != null;
            },
            onPointerMove: (e) {
              if (e.kind != PointerDeviceKind.mouse || e.buttons != kPrimaryButton || (e.position - _down).distance < 8) return;
              if (_anchor == null) _pick(_down, start: true);
              _pick(e.position);
            },
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _tap,
              onLongPressStart: (d) {
                Haptic.tick();
                _pick(d.globalPosition, start: true);
              },
              onLongPressMoveUpdate: (d) => _pick(d.globalPosition),
              child: NotificationListener<ScrollNotification>(
                onNotification: _moved,
                child: CustomScrollView(
                  key: ValueKey((_from, _epoch)),
                  controller: scroll,
                  center: _center,
                  slivers: [
                    SliverList.builder(itemCount: _from, itemBuilder: (context, i) => page(_from - 1 - i)),
                    SliverPadding(
                      key: _center,
                      padding: EdgeInsets.only(top: _from == 0 ? pad.top + 40 : 12, bottom: pad.bottom + 60 + widget.low),
                      sliver: SliverList.builder(itemCount: doc.pages.length - _from, itemBuilder: (context, i) => page(_from + i)),
                    ),
                  ],
                ),
              ),
            ),
          );
      },
    );
  }
}

/// A paragraph that lights up the words the voice says.
class _Para extends StatefulWidget {
  const _Para(this.of, this.block, this.page, {required this.align, required this.style, required this.dark, required this.marks, required this.found, this.voice});
  final ReflowState of;
  final ReflowBlock block;
  final int page;
  final TextAlign align;
  final TextStyle style;
  final bool dark;
  final PageVoice? voice;

  /// The first letter, the one after the last, the colour, and whether it has a note.
  final List<(int, int, Color, bool)> marks;
  final List<(int, int, bool)> found;
  @override
  State<_Para> createState() => _ParaState();
}

class _ParaState extends State<_Para> {
  (int, int)? _sentence, _word, _own;

  @override
  void initState() {
    super.initState();
    widget.of._paras.add(this);
    widget.voice?.lit.addListener(_look);
    widget.of._picked.addListener(_look);
    _look();
  }

  @override
  void didUpdateWidget(_Para old) {
    super.didUpdateWidget(old);
    if (old.voice != widget.voice) {
      old.voice?.lit.removeListener(_look);
      widget.voice?.lit.addListener(_look);
      _look();
    }
  }

  @override
  void dispose() {
    widget.of._paras.remove(this);
    widget.voice?.lit.removeListener(_look);
    widget.of._picked.removeListener(_look);
    super.dispose();
  }

  void _look() {
    final v = widget.voice, s = v == null ? null : PageVoice.within(v.sentenceLetters, widget.page, widget.block), w = v == null || s == null ? null : PageVoice.within(v.wordLetters, widget.page, widget.block);
    final k = widget.of._picked.value, own = k == null ? null : PageVoice.within([k], widget.page, widget.block);
    if (s == _sentence && w == _word && own == _own) return;
    _own = own;
    _sentence = s;
    _word = w;
    if (mounted) setState(() {});
  }

  RenderParagraph? get _text {
    RenderParagraph? hit;
    void find(RenderObject o) {
      if (o is RenderParagraph) hit = o;
      if (hit == null) o.visitChildren(find);
    }

    if (mounted) find(context.findRenderObject()!);
    return hit;
  }

  static final _letter = RegExp(r"[\p{L}\p{N}\p{M}'’-]", unicode: true);

  /// The letters of the word at a point, or with [near] of the closest one.
  (int, int)? wordAt(Offset global, {bool near = false}) {
    final t = _text;
    if (t == null || !t.attached || !t.hasSize) return null;
    final p = t.globalToLocal(global), all = Offset.zero & t.size;
    if (near ? p.dy < 0 || p.dy > all.bottom : !all.inflate(6).contains(p)) return null;
    final text = widget.block.text, at = widget.block.at;
    if (text.isEmpty) return null;
    var a = t.getPositionForOffset(p).offset.clamp(0, text.length - 1);
    bool on(int i) => i >= 0 && i < text.length && _letter.hasMatch(text[i]);
    if (!on(a)) a = [for (var d = 1; d < 40; d++) ...[a - d, a + d]].where(on).firstOrNull ?? a;
    var z = a;
    while (on(a - 1)) {
      a--;
    }
    while (on(z + 1)) {
      z++;
    }
    final letters = [for (var i = a; i <= z; i++) if (at[i] >= 0) at[i]];
    return letters.isEmpty ? null : (letters.reduce(min), letters.reduce(max) + 1);
  }

  List<Rect> boxesOf(int from, int to) {
    final s = PageVoice.within([(widget.page, from, to)], widget.page, widget.block), t = _text;
    if (s == null || t == null || !t.attached || !t.hasSize) return const [];
    return [for (final b in t.getBoxesForSelection(TextSelection(baseOffset: s.$1, extentOffset: s.$2))) b.toRect().shift(t.localToGlobal(Offset.zero))];
  }

  Rect? wordBox(RenderBox? view) {
    final at = _word ?? (_sentence == null ? null : (_sentence!.$1, _sentence!.$1 + 1));
    if (at == null || view == null) return null;
    final t = _text;
    if (t == null || !t.attached || !t.hasSize) return null;
    final b = t.getBoxesForSelection(TextSelection(baseOffset: at.$1, extentOffset: at.$2)).firstOrNull?.toRect();
    if (b == null) return null;
    final em = widget.style.fontSize!, mid = b.center.dy;
    return Rect.fromLTRB(b.left, mid - em * .52, b.right, mid + em * .52).shift(t.localToGlobal(Offset.zero, ancestor: view));
  }

  /// The first letter of the first line that starts below [top] on the screen.
  (double, int)? letterBelow(double top) {
    final t = _text;
    if (t == null || !t.attached || !t.hasSize) return null;
    final y = t.localToGlobal(Offset.zero).dy;
    if (y + t.size.height < top) return null;
    final o = y >= top ? 0 : t.getPositionForOffset(Offset(0, top - y + widget.style.fontSize! * .9)).offset;
    for (var i = o; i < widget.block.at.length; i++) {
      if (widget.block.at[i] >= 0) return (max(y, top), widget.block.at[i]);
    }
    return null;
  }

  int? letterAt(Offset global) {
    final t = _text;
    if (t == null || !t.attached || !t.hasSize) return null;
    final p = t.globalToLocal(global);
    if (!(Offset.zero & t.size).contains(p)) return null;
    final o = t.getPositionForOffset(p).offset.clamp(0, widget.block.at.length - 1);
    for (var i = o; i < widget.block.at.length; i++) {
      if (widget.block.at[i] >= 0) return widget.block.at[i];
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final words = _words();
    if (widget.block.looks != Looks.code) return words;
    return DecoratedBox(
      decoration: BoxDecoration(color: widget.style.color!.withValues(alpha: .06), borderRadius: BorderRadius.circular(8)),
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10), child: words),
    );
  }

  Widget _words() {
    final t = widget.block.text, s = _sentence, looks = <(int, int, TextStyle)>[], signs = <int>[];
    final (band, box, ink) = voiceInk(widget.dark);
    if (s != null) looks.add((s.$1, s.$2, TextStyle(backgroundColor: band)));
    for (final (from, to, color, note) in widget.marks) {
      final m = PageVoice.within([(widget.page, from, to)], widget.page, widget.block);
      if (m == null) continue;
      looks.add((m.$1, m.$2, TextStyle(backgroundColor: color.withValues(alpha: widget.dark ? .40 : .55))));
      if (note) signs.add(m.$2);
    }
    for (final (from, to, here) in widget.found) {
      final m = PageVoice.within([(widget.page, from, to)], widget.page, widget.block);
      if (m != null) looks.add((m.$1, m.$2, here ? const TextStyle(backgroundColor: Color(0xFFFFA726), color: Color(0xFF2A1700)) : const TextStyle(decoration: TextDecoration.underline, decorationColor: Color(0xFFFFA726), decorationThickness: 2)));
    }
    if (s != null) {
      if (_word case final w?) looks.add((w.$1, w.$2, TextStyle(backgroundColor: box, color: ink)));
    }
    if (_own case final w?) looks.add((w.$1, w.$2, TextStyle(backgroundColor: context.c.accent.withValues(alpha: .34))));
    if (looks.isEmpty) return Text(t, textAlign: widget.align, style: widget.style);
    final cuts = {0, t.length, for (final (a, z, _) in looks) ...[a, z]}.toList()..sort();
    final text = Text.rich(
      TextSpan(children: [
        for (var i = 0; i + 1 < cuts.length; i++)
          TextSpan(text: t.substring(cuts[i], cuts[i + 1]), style: looks.where((l) => l.$1 <= cuts[i] && l.$2 >= cuts[i + 1]).fold<TextStyle?>(null, (a, l) => a?.merge(l.$3) ?? l.$3)),
      ]),
      textAlign: widget.align,
      style: widget.style,
    );
    return signs.isEmpty ? text : CustomPaint(foregroundPainter: _Signs(this, signs), child: text);
  }
}

class _Signs extends CustomPainter {
  _Signs(this.s, this.at);
  final _ParaState s;
  final List<int> at;
  @override
  void paint(Canvas canvas, Size size) {
    for (final i in at) {
      final b = s._text?.getBoxesForSelection(TextSelection(baseOffset: max(0, i - 1), extentOffset: i)).lastOrNull?.toRect();
      if (b != null) paintNoteSign(canvas, b.topRight, 12);
    }
  }

  @override
  bool shouldRepaint(_Signs old) => true;
}

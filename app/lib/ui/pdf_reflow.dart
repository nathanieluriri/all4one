import 'dart:async';
import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:pdfrx/pdfrx.dart';

import '../reader/layout.dart' show codeFonts;
import '../reader/pdf_script.dart';
import '../reader/reflow.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'pdf_voice.dart';
import 'reader_look.dart';
import 'widgets.dart';

/// The words of the file set again at the reader's own size.
class Reflow extends StatefulWidget {
  const Reflow({super.key, required this.file, required this.start, required this.onReady, required this.onPage, required this.onTap, this.onDrag, this.voice, this.low = 0, this.below = 0});
  final PdfDocumentRef file;
  final int start;
  final ValueChanged<int> onReady, onPage;

  /// Tells which letter of which page was tapped, if any.
  final void Function(int? page, int? letter) onTap;
  final VoidCallback? onDrag;

  /// Set while the file is read out.
  final PageVoice? voice;

  /// Room to keep free at the bottom.
  final double low;

  /// How much of the top is covered at the start.
  final double below;
  @override
  State<Reflow> createState() => ReflowState();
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

  @override
  void dispose() {
    _settle?.cancel();
    scroll.dispose();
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
      _texts[i] ??= blocksOf(i, doc.pages.length, (p) => _sheets[p] ??= doc.pages[p].ensureLoaded().then(PdfSheet.read));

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
    final style = TextStyle(fontFamily: s.readerFont == 'book' ? 'Literata' : s.readerFont, fontSize: MediaQuery.textScalerOf(context).scale(s.readerSize), height: s.readerLine, color: ink.text, decoration: TextDecoration.none, fontWeight: FontWeight.w400, leadingDistribution: TextLeadingDistribution.even);
    return PdfDocumentViewBuilder(
      documentRef: widget.file,
      builder: (context, doc) {
        if (doc == null) return const SizedBox();
        widget.onReady(doc.pages.length);
        final code = style.copyWith(fontFamily: 'monospace', fontFamilyFallback: codeFonts, fontSize: style.fontSize! * .80, height: 1.45), wide = min(720.0, size.width - max(s.readerMargin, 20) * 2);
        final letter = (TextPainter(text: TextSpan(text: 'mmmmmmmmmm', style: code), textDirection: TextDirection.ltr)..layout()).width / 10, columns = max(12, ((wide - 25) / letter).floor());
        Widget page(int i) => Center(
              child: SizedBox(
                key: _keys[i] ??= GlobalKey(),
                width: wide,
                child: FutureBuilder(
                  future: _text(doc, i),
                  builder: (context, t) => Padding(
                    padding: const EdgeInsets.only(bottom: 28),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Row(children: [
                          Text('Page ${i + 1}', style: T.labelM.copyWith(color: ink.quiet)),
                          const SizedBox(width: 12),
                          Expanded(child: Container(height: 1, color: ink.quiet.withValues(alpha: .25))),
                        ]),
                      ),
                      if (!t.hasData)
                        const SizedBox(height: 400)
                      else if (t.data!.isEmpty)
                        AspectRatio(aspectRatio: doc.pages[i].width / doc.pages[i].height, child: PdfPageView(document: doc, pageNumber: i + 1, decoration: const BoxDecoration()))
                      else
                        for (final b in t.data!.map((b) => b.looks == Looks.code ? _wrapped(b, columns) : b))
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
                            ),
                          ),
                    ]),
                  ),
                ),
              ),
            );
        return SelectionArea(
          child: Listener(
            onPointerDown: (e) => _down = e.position,
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _tap,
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
          ),
        );
      },
    );
  }
}

/// A paragraph that lights up the words the voice says.
class _Para extends StatefulWidget {
  const _Para(this.of, this.block, this.page, {required this.align, required this.style, required this.dark, this.voice});
  final ReflowState of;
  final ReflowBlock block;
  final int page;
  final TextAlign align;
  final TextStyle style;
  final bool dark;
  final PageVoice? voice;
  @override
  State<_Para> createState() => _ParaState();
}

class _ParaState extends State<_Para> {
  (int, int)? _sentence, _word;

  @override
  void initState() {
    super.initState();
    widget.of._paras.add(this);
    widget.voice?.lit.addListener(_look);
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
    super.dispose();
  }

  void _look() {
    final v = widget.voice, s = v == null ? null : PageVoice.within(v.sentenceLetters, widget.page, widget.block), w = v == null || s == null ? null : PageVoice.within(v.wordLetters, widget.page, widget.block);
    if (s == _sentence && w == _word) return;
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
    final t = widget.block.text, s = _sentence;
    if (s == null) return Text(t, textAlign: widget.align, style: widget.style);
    final (band, box, ink) = voiceInk(widget.dark);
    final w = _word ?? (s.$1, s.$1);
    final a = min(s.$1, w.$1), z = max(s.$2, w.$2);
    return Text.rich(
      TextSpan(children: [
        TextSpan(text: t.substring(0, a)),
        TextSpan(text: t.substring(a, w.$1), style: TextStyle(backgroundColor: band)),
        TextSpan(text: t.substring(w.$1, w.$2), style: TextStyle(backgroundColor: box, color: ink)),
        TextSpan(text: t.substring(w.$2, z), style: TextStyle(backgroundColor: band)),
        TextSpan(text: t.substring(z)),
      ]),
      textAlign: widget.align,
      style: widget.style,
    );
  }
}

import 'dart:async';
import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:pdfrx/pdfrx.dart';

import '../reader/pdf_script.dart';
import '../reader/reflow.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'pdf_voice.dart';
import 'reader_look.dart';
import 'widgets.dart';

/// The words of the file set again at the reader's own size.
class Reflow extends StatefulWidget {
  const Reflow({super.key, required this.file, required this.start, required this.onReady, required this.onPage, required this.onTap, this.onDrag, this.voice, this.low = 0});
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
  @override
  State<Reflow> createState() => ReflowState();
}

class ReflowState extends State<Reflow> {
  final _center = GlobalKey();
  final _keys = <int, GlobalKey>{};
  final _texts = <int, Future<List<ReflowBlock>>>{};
  final _paras = <_ParaState>{};
  late int _from = widget.start;
  ScrollController scroll = ScrollController();
  Timer? _settle;
  Offset _down = Offset.zero;

  @override
  void dispose() {
    _settle?.cancel();
    scroll.dispose();
    super.dispose();
  }

  void jump(int p) {
    final old = scroll;
    setState(() {
      _from = p;
      scroll = ScrollController();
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

  Future<List<ReflowBlock>> _text(PdfPage page) => _texts[page.pageNumber] ??= PdfSheet.read(page).then((s) => reflow(s.lines, s.height));

  bool _moved(ScrollNotification n) {
    if (n is UserScrollNotification && n.direction != ScrollDirection.idle) widget.onDrag?.call();
    _settle ??= Timer(const Duration(milliseconds: 160), () {
      _settle = null;
      if (!mounted) return;
      for (final e in _keys.entries.toList()..sort((a, b) => a.key - b.key)) {
        final box = e.value.currentContext?.findRenderObject() as RenderBox?;
        if (box == null || !box.attached) continue;
        if (box.localToGlobal(Offset(0, box.size.height)).dy > 120) return widget.onPage(e.key);
      }
    });
    return false;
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
        Widget page(int i) => Center(
              child: SizedBox(
                key: _keys[i] ??= GlobalKey(),
                width: min(720, size.width - max(s.readerMargin, 20) * 2),
                child: FutureBuilder(
                  future: _text(doc.pages[i]),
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
                        for (final b in t.data!)
                          Padding(
                            padding: EdgeInsets.only(bottom: style.fontSize! * .55 * s.readerGap, top: b.size > 1.18 ? style.fontSize! * .5 : 0),
                            child: _Para(
                              this,
                              b,
                              i,
                              align: s.readerJustify && b.size < 1.18 ? TextAlign.justify : TextAlign.start,
                              style: b.size > 1.18 ? style.copyWith(fontSize: style.fontSize! * min(1.6, b.size), fontWeight: FontWeight.w700, height: 1.3) : style,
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
                  key: ValueKey(_from),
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

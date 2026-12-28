import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:url_launcher/url_launcher.dart';

import '../audio/sound.dart';
import '../data/fmt.dart';
import '../data/library.dart';
import '../data/models.dart';
import '../platform/awake.dart';
import '../platform/window.dart';
import '../reader/document.dart' show chapterName;
import '../reader/reflow.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'marks_sheet.dart';
import 'reader_chrome.dart';
import 'reader_look.dart';
import 'reader_menu.dart';
import 'widgets.dart';

const pdfLayouts = {'scroll': 'One long page', 'pages': 'Page by page', 'double': 'Two pages'};
const pdfPapers = {'original': 'Original', 'sepia': 'Sepia', 'dark': 'Dark'};

class PdfReader extends StatefulWidget {
  const PdfReader({super.key, required this.item, this.place});
  final Item item;
  final Map<String, dynamic>? place;
  @override
  State<PdfReader> createState() => _PdfReaderState();
}

class _PdfReaderState extends State<PdfReader> with WidgetsBindingObserver {
  Item get item => widget.item;
  Library get lib => app.lib;
  final _c = PdfViewerController();
  late final PdfDocumentRef _file = PdfDocumentRefFile(lib.path(item));
  late final _find = PdfTextSearcher(_c)..addListener(_changed);
  late final List<Chapter> _parts = lib.store.chapters(item.id);
  late final _sitting = Sitting(lib, item, Act.read, () => item.progress);
  Timer? _beat, _idle;

  int _p = 0, _pages = 1;
  bool _chrome = false, _ready = false, _reflow = false;
  String? _problem;
  int? _slide;
  PdfTextSelection? _sel;
  List<PdfPageTextRange> _ranges = const [];
  Saved? _open;
  (int, Rect)? _flash;
  final _reflowed = GlobalKey<_ReflowState>();

  @override
  void initState() {
    super.initState();
    _p = widget.place?['page'] as int? ?? item.place?['page'] as int? ?? 0;
    _pages = max(1, item.units);
    _reflow = item.extra['reflow'] == true;
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_key);
    lib.addListener(_marked);
    app.settings.addListener(_changed);
    _beat = Timer.periodic(const Duration(seconds: 10), (_) => _sitting.tick());
    _touch();
    if (app.settings.readerAwake) stayAwake(true);
    if (!File(lib.path(item)).existsSync()) _problem = 'The file is missing.';
    immerse(true);
  }

  @override
  void dispose() {
    _beat?.cancel();
    _idle?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    HardwareKeyboard.instance.removeHandler(_key);
    lib.removeListener(_marked);
    app.settings.removeListener(_changed);
    _find
      ..removeListener(_changed)
      ..dispose();
    lib.whileClosing(() {
      _sitting.rest();
      _save();
    });
    stayAwake(false);
    immerse(false);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _touch();
    } else if (state != AppLifecycleState.inactive) {
      _sitting.rest();
      _save();
    }
  }

  void _touch() {
    _sitting.go();
    _idle?.cancel();
    _idle = Timer(const Duration(minutes: 5), _sitting.rest);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _marked() {
    _changed();
    if (_ready && !_reflow) _c.invalidate();
  }

  void _save({bool quiet = false}) =>
      lib.moveTo(item, place: {'page': _p}, progress: _p >= _pages - 1 ? 1 : _p / max(1, _pages - 1), unit: _p, quiet: quiet);

  void _moved(int? page) {
    if (page == null || page - 1 == _p) return;
    setState(() => _p = page - 1);
    _touch();
    _save(quiet: true);
  }

  void _go(int p, {Rect? show}) {
    p = p.clamp(0, _pages - 1);
    if (_reflow) {
      _reflowed.currentState?.jump(p);
      setState(() => _p = p);
      _save(quiet: true);
      return;
    }
    if (!_ready) return;
    if (show != null) {
      final page = _c.pages[p];
      _c.goToRectInsidePage(pageNumber: p + 1, rect: _onPage(show, page), anchor: PdfPageAnchor.center);
      setState(() => _flash = (p, show));
      Timer(const Duration(milliseconds: 1600), () {
        if (mounted) setState(() => _flash = null);
        if (mounted && _ready && !_reflow) _c.invalidate();
      });
    } else {
      _c.goToPage(pageNumber: p + 1, anchor: PdfPageAnchor.top);
    }
  }

  // Boxes are kept as parts of the page, counted from its top left corner.
  Rect _part(PdfRect r, PdfPage page) {
    final b = r.toRect(page: page);
    return Rect.fromLTRB(b.left / page.width, b.top / page.height, b.right / page.width, b.bottom / page.height);
  }

  PdfRect _onPage(Rect r, PdfPage page) => Rect.fromLTRB(r.left * page.width, r.top * page.height, r.right * page.width, r.bottom * page.height).toPdfRect(page: page);

  static List<Rect> _boxes(Saved s) => [
        for (final b in (s.place['boxes'] as List? ?? const []).cast<List<dynamic>>())
          Rect.fromLTRB((b[0] as num).toDouble(), (b[1] as num).toDouble(), (b[2] as num).toDouble(), (b[3] as num).toDouble()),
      ];

  void _paintMarks(Canvas canvas, Rect at, PdfPage page) {
    final n = page.pageNumber - 1, dark = app.settings.pdfPaper == 'dark';
    Rect on(Rect r) => Rect.fromLTRB(at.left + r.left * at.width, at.top + r.top * at.height, at.left + r.right * at.width, at.top + r.bottom * at.height);
    for (final s in lib.savedIn(item)) {
      if (s.kind == MarkKind.bookmark || s.place['page'] != n) continue;
      final paint = Paint()
        ..color = markColors[s.color % 4].withValues(alpha: dark ? .42 : .55)
        ..blendMode = dark ? BlendMode.srcOver : BlendMode.multiply;
      for (final b in _boxes(s)) {
        canvas.drawRRect(RRect.fromRectAndRadius(on(b).inflate(at.width * .001), Radius.circular(at.width * .003)), paint);
      }
    }
    if (_flash case (final p, final r)? when p == n) {
      canvas.drawRRect(RRect.fromRectAndRadius(on(r).inflate(at.width * .004), Radius.circular(at.width * .005)), Paint()..color = const Color(0x66E8C547));
    }
  }

  // Marks

  Saved? get _bookmark => lib.savedIn(item).where((s) => s.kind == MarkKind.bookmark && s.place['page'] == _p).firstOrNull;
  void _toggleBookmark() {
    if (_bookmark case final old?) return lib.dropSaved(old);
    lib.putSaved(Saved(id: newId(), item: item.id, kind: MarkKind.bookmark, place: {'page': _p}, at: _p / max(1, _pages - 1), text: 'Page ${_p + 1}', createdAt: clock()));
  }

  Future<void> _selected(PdfTextSelection s) async {
    final ranges = s.hasSelectedText ? await s.getSelectedTextRanges() : const <PdfPageTextRange>[];
    if (!mounted) return;
    setState(() {
      _sel = ranges.isEmpty ? null : s;
      _ranges = ranges;
      _open = null;
      if (_sel != null) _chrome = false;
    });
  }

  void _unselect() {
    if (_ready && !_reflow) unawaited(_c.textSelectionDelegate.clearTextSelection());
    setState(() {
      _sel = null;
      _ranges = const [];
      _open = null;
    });
  }

  String get _words => _open?.text ?? _ranges.map((r) => r.text).join(' ').replaceAll(RegExp(r'\s+'), ' ').trim();

  /// One box for every line of the selection.
  List<(int, Rect)> _lines() => [
        for (final r in _ranges)
          for (final b in r.enumerateFragmentBoundingRects())
            if (b.bounds.right > b.bounds.left) (r.pageNumber - 1, _part(b.bounds, _c.pages[r.pageNumber - 1])),
      ];

  void _keep(int color, {String note = ''}) {
    final all = _lines();
    for (final page in {for (final (p, _) in all) p}) {
      final here = _ranges.where((r) => r.pageNumber - 1 == page).map((r) => r.text).join(' ').replaceAll(RegExp(r'\s+'), ' ').trim();
      double cut(double v) => double.parse(v.toStringAsFixed(4));
      lib.putSaved(Saved(
        id: newId(),
        item: item.id,
        kind: MarkKind.highlight,
        place: {
          'page': page,
          'boxes': [
            for (final (p, r) in all)
              if (p == page) [cut(r.left), cut(r.top), cut(r.right), cut(r.bottom)],
          ],
        },
        at: page / max(1, _pages - 1),
        text: here,
        note: note,
        color: color,
        createdAt: clock(),
      ));
    }
  }

  bool _tapped(PdfViewerGeneralTapHandlerDetails d) {
    if (d.type != PdfViewerGeneralTapType.tap) return false;
    if (_sel != null || _open != null) {
      _unselect();
      return true;
    }
    final hit = _c.getPdfPageHitTestResult(d.documentPosition, useDocumentLayoutCoordinates: true);
    if (hit != null) {
      final spot = Offset(hit.offset.x / hit.page.width, 1 - hit.offset.y / hit.page.height), n = hit.page.pageNumber - 1;
      final mark = lib.savedIn(item).where((s) => s.kind != MarkKind.bookmark && s.place['page'] == n && _boxes(s).any((b) => b.inflate(.006).contains(spot))).firstOrNull;
      if (mark != null) {
        setState(() {
          _open = mark;
          _chrome = false;
        });
        return true;
      }
    }
    if (app.settings.pdfLayout != 'scroll' && !_chrome && app.settings.tapZones != 'off') {
      final x = d.localPosition.dx / _c.viewSize.width;
      if (x < .2 || x > .8) {
        _turn(x > .5 ? 1 : -1);
        return true;
      }
    }
    setState(() => _chrome = !_chrome);
    return true;
  }

  void _turn(int dir) => _go(_p + dir * (app.settings.pdfLayout == 'double' && !_reflow ? 2 : 1));

  bool _key(KeyEvent e) {
    if (e is KeyUpEvent || !mounted || !(ModalRoute.of(context)?.isCurrent ?? false)) return false;
    final k = e.logicalKey, ctrl = HardwareKeyboard.instance.isControlPressed;
    if (ctrl && k == LogicalKeyboardKey.keyF) {
      _contents(search: true);
    } else if (ctrl && k == LogicalKeyboardKey.keyC && _words.isNotEmpty) {
      Clipboard.setData(ClipboardData(text: _words));
      showNote('Copied');
    } else if (!_reflow && _ready && (k == LogicalKeyboardKey.equal || k == LogicalKeyboardKey.numpadAdd)) {
      _c.zoomUp();
    } else if (!_reflow && _ready && (k == LogicalKeyboardKey.minus || k == LogicalKeyboardKey.numpadSubtract)) {
      _c.zoomDown();
    } else if (ctrl) {
      return false;
    } else if (k == LogicalKeyboardKey.arrowRight || k == LogicalKeyboardKey.pageDown || k == LogicalKeyboardKey.space && !HardwareKeyboard.instance.isShiftPressed) {
      _step(1);
    } else if (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.pageUp || k == LogicalKeyboardKey.space) {
      _step(-1);
    } else if (k == LogicalKeyboardKey.home) {
      _go(0);
    } else if (k == LogicalKeyboardKey.end) {
      _go(_pages - 1);
    } else if (k == LogicalKeyboardKey.keyB) {
      _toggleBookmark();
    } else if (k == LogicalKeyboardKey.keyT) {
      _contents();
    } else if (k == LogicalKeyboardKey.f11) {
      toggleFullScreen();
    } else if (k == LogicalKeyboardKey.escape) {
      if (_sel != null || _open != null) {
        _unselect();
      } else if (_chrome) {
        setState(() => _chrome = false);
      } else {
        Navigator.maybePop(context);
      }
    } else {
      return false;
    }
    return true;
  }

  /// A screen further in the long page, a page further otherwise.
  void _step(int dir) {
    if (_reflow) {
      _reflowed.currentState?.page(dir);
    } else if (app.settings.pdfLayout == 'scroll' && _ready) {
      final seen = _c.visibleRect;
      _c.goToArea(rect: seen.translate(0, dir * seen.height * .86), anchor: PdfPageAnchor.top);
    } else {
      _turn(dir);
    }
  }

  // Panels

  Future<void> _contents({bool search = false}) async {
    final go = await openSheet<(int, Rect?)>(context, (_) => _PdfContents(this, search), tall: true);
    if (go != null) _go(go.$1, show: go.$2);
  }

  int get _chapter {
    var n = 0;
    for (final (i, c) in _parts.indexed) {
      if (c.a <= _p) n = i;
    }
    return n;
  }

  void _setReflow(bool on) {
    final at = _p;
    setState(() {
      _reflow = on;
      _sel = null;
      _open = null;
      _ready = false;
    });
    item.extra['reflow'] = on;
    lib.store.putItem(item);
    _p = at;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, set = app.settings;
    if (_problem != null) {
      return A4Page(bar: TopBar(item.title), children: [const SizedBox(height: 120), Empty(A4Icons.fileText, 'Couldn\'t open this file', _problem!)]);
    }
    final paper = set.pdfPaper, layout = set.pdfLayout;
    final many = _parts.length > 1;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: ColoredBox(
        color: _reflow ? PageInk.of(context, set.readerTheme).paper : (c.dark ? const Color(0xFF121118) : c.surface3),
        child: Stack(children: [
          Positioned.fill(
            child: _reflow
                ? _Reflow(
                    key: _reflowed,
                    file: _file,
                    start: _p,
                    onReady: (n) => _pages = n,
                    onPage: (p) {
                      if (p == _p) return;
                      setState(() => _p = p);
                      _touch();
                      _save(quiet: true);
                    },
                    onTap: () => setState(() => _chrome = !_chrome),
                  )
                : PdfViewer(
                    _file,
                    key: ValueKey((layout, paper)),
                    controller: _c,
                    initialPageNumber: _p + 1,
                    params: PdfViewerParams(
                      backgroundColor: const Color(0x00000000),
                      layoutStrategy: switch (layout) {
                        'double' => const FacingPagesLayout(margin: 4, fitMode: PdfFitMode.fit),
                        'pages' => const SequentialPagesLayout(scrollDirection: Axis.horizontal, spacing: 24, margin: 0, fitMode: PdfFitMode.fit),
                        _ => const SequentialPagesLayout(spacing: 10, margin: 0),
                      },
                      paging: layout == 'pages' ? const PdfPaging() : null,
                      darkMode: paper == 'dark' ? const PdfDarkModeSettings() : null,
                      pageImageColorFilter: paper == 'sepia' ? const ColorFilter.mode(Color(0xFFF4E8D3), BlendMode.multiply) : null,
                      pageDropShadow: null,
                      enableKeyboardNavigation: false,
                      loadingBannerBuilder: (context, done, total) => Center(child: Text('Opening', style: T.bodyM.copyWith(color: c.text2))),
                      errorBannerBuilder: (context, error, stack, ref) => Empty(A4Icons.fileText, 'Couldn\'t open this file', 'It may be damaged.'),
                      pagePaintCallbacks: [_paintMarks, _find.pageTextMatchPaintCallback],
                      matchTextColor: const Color(0x55E8C547),
                      activeMatchTextColor: const Color(0x88FFA726),
                      onViewerReady: (doc, controller) => setState(() {
                        _pages = doc.pages.length;
                        _ready = true;
                      }),
                      onPageChanged: _moved,
                      onGeneralTap: (context, controller, d) => _tapped(d),
                      onInteractionUpdate: (_) {
                        if (_sel != null || _open != null) setState(() {});
                      },
                      textSelectionParams: PdfTextSelectionParams(onTextSelectionChange: _selected, showContextMenuAutomatically: false),
                      buildContextMenu: (context, p) => null,
                      linkHandlerParams: PdfLinkHandlerParams(
                        linkColor: const Color(0x00000000),
                        onLinkTap: (link) async {
                          if (link.dest case final d?) {
                            _c.goToDest(d);
                          } else if (link.url case final u? when await confirm(context, title: 'Open this link?', body: '$u', yes: 'Open')) {
                            await launchUrl(u, mode: LaunchMode.externalApplication);
                          }
                        },
                      ),
                    ),
                  ),
          ),
          if (_bookmark != null && !_chrome)
            Positioned(right: 12, top: MediaQuery.paddingOf(context).top, child: IgnorePointer(child: IconBtn(A4Icons.bookmark, '', null, filled: true, color: c.accent))),
          if (!_chrome && _pages > 1)
            Positioned(
              bottom: MediaQuery.paddingOf(context).bottom + 12,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: c.surface2.withValues(alpha: .9), borderRadius: BorderRadius.circular(12)),
                    child: Text('${_p + 1} of $_pages', style: T.labelM.copyWith(color: c.text2)),
                  ),
                ),
              ),
            ),
          ReaderChrome(
            show: _chrome,
            title: item.title,
            sub: 'Page ${_p + 1} of $_pages${many ? ' · ${chapterName(_parts[_chapter].title, _chapter)}' : ''}',
            marked: _bookmark != null,
            onMark: _toggleBookmark,
            value: _slide ?? _p,
            count: _pages,
            onSlide: (v) => setState(() => _slide = v),
            onSlideEnd: (v) {
              _slide = null;
              _go(v);
            },
            onPrevious: many ? () => _go(_parts[_parts[_chapter].a == _p ? max(0, _chapter - 1) : _chapter].a) : () => _go(0),
            onNext: many ? (_chapter + 1 < _parts.length ? () => _go(_parts[_chapter + 1].a) : null) : () => _go(_pages - 1),
            tools: [
              Tool(A4Icons.list, 'Contents and search', _contents),
              Tool(A4Icons.type, 'Page and text', () => openSheet<void>(context, (_) => _PdfLook(this), tall: true)),
              Tool(A4Icons.wrapText, _reflow ? 'Show the pages as printed' : 'Fit the text to the screen', () => _setReflow(!_reflow), color: _reflow ? c.accent : null),
              Tool(A4Icons.highlighter, 'Highlights and bookmarks', () => openSheet<void>(context, (_) => MarksSheet(item, onGo: _toMark), tall: true)),
              if (canFullScreen) const Tool(A4Icons.maximize, 'Full screen', toggleFullScreen),
            ],
          ),
          if ((_sel != null || _open != null) && _ready && !_reflow)
            AnimatedBuilder(
              animation: _Moving(_c),
              builder: (context, _) => SelectionBar(
                handles: false,
                open: _open,
                boxes: () {
                  final all = _open != null ? [for (final b in _boxes(_open!)) (_open!.place['page'] as int, b)] : _lines();
                  return [
                    for (final (p, b) in all)
                      if (_c.documentToGlobal(_c.calcRectForRectInsidePage(pageNumber: p + 1, rect: _onPage(b, _c.pages[p])).topLeft) case final a?)
                        if (_c.documentToGlobal(_c.calcRectForRectInsidePage(pageNumber: p + 1, rect: _onPage(b, _c.pages[p])).bottomRight) case final z?) Rect.fromPoints(a, z),
                  ];
                },
                onHandle: (_) {},
                onColor: (color) {
                  if (_open case final o?) {
                    lib.putSaved(o
                      ..color = color
                      ..updatedAt = clock());
                  } else {
                    _keep(color);
                  }
                  _unselect();
                },
                onNote: () async {
                  final o = _open, t = await askText(context, 'Note', text: o?.note ?? '', lines: 6);
                  if (t == null) return;
                  o == null
                      ? _keep(0, note: t)
                      : lib.putSaved(o
                        ..note = t
                        ..updatedAt = clock());
                  _unselect();
                },
                onCopy: () {
                  Clipboard.setData(ClipboardData(text: _words));
                  showNote('Copied');
                  _unselect();
                },
                onLook: () => lookUpWord(context, _words, item.language),
                onTranslate: () => translate(_words),
                onDelete: _open == null
                    ? null
                    : () {
                        lib.dropSaved(_open!);
                        _unselect();
                      },
              ),
            ),
        ]),
      ),
    );
  }

  void _toMark(Saved s) => _go(s.place['page'] as int, show: _boxes(s).firstOrNull);
}

class _Moving extends ChangeNotifier {
  _Moving(this.c);
  final PdfViewerController c;
  @override
  void addListener(VoidCallback listener) => c.addListener(listener);
  @override
  void removeListener(VoidCallback listener) => c.removeListener(listener);
}

class _PdfLook extends StatelessWidget {
  const _PdfLook(this.reader);
  final _PdfReaderState reader;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app.settings,
        builder: (context, _) {
          final c = context.c, s = app.settings;
          if (reader._reflow) return ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: const [SheetTitle('Text and page'), LookControls()]);
          Widget label(String t) => Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 10), child: Text(t, style: T.titleS.copyWith(color: c.text)));
          return ListView(shrinkWrap: true, padding: const EdgeInsets.only(bottom: 12), children: [
            const SheetTitle('Page view'),
            label('Pages'),
            Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 16), child: Seg(pdfLayouts, s.pdfLayout, (v) => s.set('pdfLayout', v))),
            label('Paper'),
            Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 8), child: Seg(pdfPapers, s.pdfPaper, (v) => s.set('pdfPaper', v))),
            A4Row('Fit the text to the screen', icon: A4Icons.wrapText, sub: 'Sets the words again at a size you can read. Tables and pictures stay on the printed page', onTap: () {
              Navigator.pop(context);
              reader._setReflow(true);
            }),
            A4Row('Keep the screen on', icon: A4Icons.sun, on: s.readerAwake, onTap: () {
              s.set('readerAwake', !s.readerAwake);
              stayAwake(s.readerAwake);
            }),
          ]);
        },
      );
}

class _PdfContents extends StatefulWidget {
  const _PdfContents(this.reader, this.search);
  final _PdfReaderState reader;
  final bool search;
  @override
  State<_PdfContents> createState() => _PdfContentsState();
}

class _PdfContentsState extends State<_PdfContents> {
  final _query = TextEditingController();
  String _tab = 'contents';
  int _job = 0;
  bool _busy = false;
  final _hits = <(int, Rect?, String, String, String)>[];
  Timer? _wait;
  _PdfReaderState get r => widget.reader;

  @override
  void dispose() {
    _job++;
    _wait?.cancel();
    _query.dispose();
    super.dispose();
  }

  Future<void> _search(String q) async {
    final job = ++_job;
    setState(() {
      _hits.clear();
      _busy = q.length > 1;
    });
    if (q.length < 2) return;
    final want = RegExp(RegExp.escape(q).replaceAll(RegExp(r'\s+'), r'\s+'), caseSensitive: false, unicode: true);
    final doc = await PdfDocument.openFile(r.lib.path(r.item));
    try {
      for (final page in doc.pages) {
        if (_hits.length >= 300) break;
        final text = await page.loadStructuredText();
        if (job != _job || !mounted) return;
        for (final m in want.allMatches(text.fullText)) {
          String clean(String s) => s.replaceAll(RegExp(r'\s+'), ' ');
          final box = r._part(text.getRangeFromAB(m.start, m.end - 1).bounds, page);
          _hits.add((page.pageNumber - 1, box, clean(text.fullText.substring(max(0, m.start - 40), m.start)), clean(m[0]!), clean(text.fullText.substring(m.end, min(text.fullText.length, m.end + 70)))));
        }
        if (page.pageNumber % 5 == 0) setState(() {});
      }
    } finally {
      await doc.dispose();
    }
    if (job == _job && mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, q = _query.text.trim();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        margin: const EdgeInsets.fromLTRB(20, 0, 20, 8),
        padding: const EdgeInsets.only(left: 14, right: 4),
        height: 48,
        decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(24)),
        child: Row(children: [
          A4Icon2(A4Icons.search, c.text2, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: _query,
              autofocus: widget.search,
              cursorColor: c.accent,
              style: T.bodyL.copyWith(color: c.text),
              onChanged: (v) {
                _wait?.cancel();
                _wait = Timer(const Duration(milliseconds: 300), () => _search(v.trim()));
                setState(() {});
              },
              decoration: InputDecoration.collapsed(hintText: 'Search in this file', hintStyle: T.bodyL.copyWith(color: c.text3)),
            ),
          ),
          if (q.isNotEmpty)
            IconBtn(A4Icons.x, 'Clear', () {
              _query.clear();
              _search('');
            }, size: 18, box: 40),
        ]),
      ),
      if (q.length > 1)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
          child: Text(_busy ? 'Searching. ${_hits.length} so far' : _hits.isEmpty ? 'Nothing found for “$q”. Scanned pages hold no text' : (_hits.length >= 300 ? 'First 300 places' : many(_hits.length, 'place')), style: T.labelM.copyWith(color: c.text3)),
        )
      else
        Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 8), child: Seg(const {'contents': 'Contents', 'pages': 'Pages', 'marks': 'Saved'}, _tab, (v) => setState(() => _tab = v))),
      Expanded(
        child: q.length > 1
            ? ListView.builder(
                padding: EdgeInsets.zero,
                itemCount: _hits.length,
                itemBuilder: (context, i) {
                  final (p, box, before, match, after) = _hits[i];
                  return Tap(
                    onTap: () => Navigator.pop(context, (p, box)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text.rich(
                            TextSpan(style: T.bodyM.copyWith(color: c.text2), children: [
                              TextSpan(text: before),
                              TextSpan(text: match, style: TextStyle(color: c.accent, fontWeight: FontWeight.w700)),
                              TextSpan(text: after),
                            ]),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis),
                        const SizedBox(height: 2),
                        Text('Page ${p + 1}', style: T.bodyS.copyWith(color: c.text3)),
                      ]),
                    ),
                  );
                },
              )
            : switch (_tab) {
                'marks' => MarksSheet(r.item, bare: true, onGo: (s) => Navigator.pop(context, (s.place['page'] as int, _PdfReaderState._boxes(s).firstOrNull))),
                'pages' => _PdfPages(r),
                _ => r._parts.isEmpty
                    ? const Empty(A4Icons.list, 'No contents', 'This file doesn\'t list its chapters. The Pages tab shows every page.')
                    : ListView.builder(
                        padding: const EdgeInsets.only(bottom: 16),
                        itemCount: r._parts.length,
                        itemBuilder: (context, i) {
                          final ch = r._parts[i], on = i == r._chapter;
                          return Tap(
                            selected: on,
                            onTap: () => Navigator.pop(context, (ch.a, null)),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 48),
                              child: Padding(
                                padding: EdgeInsets.fromLTRB(20.0 + ch.depth.abs() * 16, 8, 20, 8),
                                child: Row(children: [
                                  Expanded(child: Text(chapterName(ch.title, i), style: T.bodyL.copyWith(color: on ? c.accent : c.text))),
                                  const SizedBox(width: 12),
                                  Text('${ch.a + 1}', style: T.bodyS.copyWith(color: c.text3)),
                                ]),
                              ),
                            ),
                          );
                        },
                      ),
              },
      ),
    ]);
  }
}

class _PdfPages extends StatelessWidget {
  const _PdfPages(this.r);
  final _PdfReaderState r;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return PdfDocumentViewBuilder(
      documentRef: r._file,
      builder: (context, doc) => doc == null
          ? const SizedBox()
          : LayoutBuilder(builder: (context, box) {
              final n = max(3, box.maxWidth ~/ 116), w = (box.maxWidth - 40 - (n - 1) * 10) / n, h = w * 1.42 + 22;
              return GridView.builder(
                controller: ScrollController(initialScrollOffset: max(0, (r._p ~/ n) * (h + 10) - box.maxHeight * .3)),
                padding: const EdgeInsets.symmetric(horizontal: 20),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: n, mainAxisSpacing: 10, crossAxisSpacing: 10, mainAxisExtent: h),
                itemCount: doc.pages.length,
                itemBuilder: (context, i) => Tap(
                  radius: 8,
                  label: 'Page ${i + 1}',
                  onTap: () => Navigator.pop(context, (i, null)),
                  child: Column(children: [
                    Expanded(
                      child: DecoratedBox(
                        position: DecorationPosition.foreground,
                        decoration: BoxDecoration(border: i == r._p ? Border.all(color: c.accent, width: 2) : null),
                        child: PdfPageView(document: doc, pageNumber: i + 1, decoration: const BoxDecoration()),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text('${i + 1}', style: T.labelM.copyWith(color: i == r._p ? c.accent : c.text2)),
                  ]),
                ),
              );
            }),
    );
  }
}

/// The words of the file set again at the reader's own size.
class _Reflow extends StatefulWidget {
  const _Reflow({super.key, required this.file, required this.start, required this.onReady, required this.onPage, required this.onTap});
  final PdfDocumentRef file;
  final int start;
  final ValueChanged<int> onReady, onPage;
  final VoidCallback onTap;
  @override
  State<_Reflow> createState() => _ReflowState();
}

class _ReflowState extends State<_Reflow> {
  final _center = GlobalKey();
  final _keys = <int, GlobalKey>{};
  final _texts = <int, Future<List<ReflowBlock>>>{};
  late int _from = widget.start;
  ScrollController _scroll = ScrollController();
  Timer? _settle;

  @override
  void dispose() {
    _settle?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  void jump(int p) {
    final old = _scroll;
    setState(() {
      _from = p;
      _scroll = ScrollController();
      _keys.clear();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  void page(int dir) {
    final s = _scroll.position;
    s.animateTo((s.pixels + dir * s.viewportDimension * .86).clamp(s.minScrollExtent, s.maxScrollExtent), duration: const Duration(milliseconds: 220), curve: Curves.easeOutCubic);
  }

  Future<List<ReflowBlock>> _text(PdfPage page) => _texts[page.pageNumber] ??= () async {
        final t = await page.loadStructuredText();
        final lines = <ReflowLine>[];
        var at = 0;
        for (final raw in t.fullText.split('\n')) {
          final from = at, to = at + raw.length;
          at = to + 1;
          if (raw.trim().isEmpty) continue;
          double l = double.infinity, r = 0, top = double.infinity, b = 0;
          for (var i = from; i < min(to, t.charRects.length); i++) {
            if (t.fullText[i].trim().isEmpty) continue;
            final x = t.charRects[i];
            if (x.right <= x.left) continue;
            l = min(l, x.left);
            r = max(r, x.right);
            top = min(top, page.height - x.top);
            b = max(b, page.height - x.bottom);
          }
          if (r > 0) lines.add(ReflowLine(raw, l, top, r, b));
        }
        return reflow(lines, page.height);
      }();

  bool _moved(ScrollNotification n) {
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
                            child: Text(b.text,
                                textAlign: s.readerJustify && b.size < 1.18 ? TextAlign.justify : TextAlign.start,
                                style: b.size > 1.18 ? style.copyWith(fontSize: style.fontSize! * min(1.6, b.size), fontWeight: FontWeight.w700, height: 1.3) : style),
                          ),
                    ]),
                  ),
                ),
              ),
            );
        return SelectionArea(
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: widget.onTap,
            child: NotificationListener<ScrollNotification>(
              onNotification: _moved,
              child: CustomScrollView(
                key: ValueKey(_from),
                controller: _scroll,
                center: _center,
                slivers: [
                  SliverList.builder(itemCount: _from, itemBuilder: (context, i) => page(_from - 1 - i)),
                  SliverPadding(
                    key: _center,
                    padding: EdgeInsets.only(top: _from == 0 ? pad.top + 40 : 12, bottom: pad.bottom + 60),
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

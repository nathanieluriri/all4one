import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/gestures.dart' show PointerDeviceKind, PointerScrollEvent;
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:url_launcher/url_launcher.dart';

import '../audio/sentences.dart';
import '../audio/sound.dart';
import '../buddy/buddy.dart' show Beat;
import '../data/fmt.dart';
import '../data/library.dart';
import '../data/models.dart';
import '../platform/awake.dart';
import '../platform/window.dart';
import '../reader/document.dart' show chapterName;
import '../reader/pdf_script.dart';
import '../reader/piece.dart' show paintNoteSign;
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'marks_sheet.dart';
import 'narration_bar.dart';
import 'pdf_reflow.dart';
import 'pdf_voice.dart';
import 'open.dart' show openPlayer;
import 'reader_chrome.dart';
import 'reader_look.dart';
import 'reader_menu.dart';
import 'voice_sheet.dart';
import 'widgets.dart';

const pdfLayouts = {'scroll': 'One long page', 'pages': 'Page by page', 'double': 'Two pages'};
const pdfPapers = {'original': 'Original', 'sepia': 'Sepia', 'dark': 'Dark'};

class PdfReader extends StatefulWidget {
  const PdfReader({super.key, required this.item, this.place, this.narrate = false});
  final Item item;
  final Map<String, dynamic>? place;
  final bool narrate;
  @override
  State<PdfReader> createState() => _PdfReaderState();
}

class _PdfReaderState extends State<PdfReader> with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  Item get item => widget.item;
  Library get lib => app.lib;
  final _c = PdfViewerController();
  late final PdfDocumentRef _file = PdfDocumentRefFile(lib.path(item));
  late final _find = PdfTextSearcher(_c)..addListener(_changed);
  late final List<Chapter> _parts = lib.store.chapters(item.id);
  late final _sitting = Sitting(lib, item, Act.read, () => item.progress);
  Timer? _beat, _idle;

  int _p = 0, _pages = 1;
  bool _chrome = true, _ready = false, _reflow = false;
  String? _problem;
  int? _slide;
  PdfTextSelection? _sel;
  List<PdfPageTextRange> _ranges = const [];
  Saved? _open;
  (int, Rect)? _flash;
  final _reflowed = GlobalKey<ReflowState>();

  // Reading out loud
  late final _legs = Beat(this, (dt) {
    _walk(dt);
    final n = app.narrator;
    return !n.playing && n.sentence == _spoken && (_voice.walker?.resting ?? true);
  });
  late final _voice = PageVoice(app.narrator);
  bool _mouse = false;
  bool _aloud = false, _away = false, _starting = false, _opening = false, _smallTold = false;
  Sentence? _spoken;
  String? _told;
  double _zoom = 0;
  int _following = 0;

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
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (widget.place?['here'] == true && app.narrator.item?.id == item.id) {
        _setAloud(true);
      } else if (widget.narrate) {
        _narrate();
      }
    });
  }

  @override
  void dispose() {
    _legs.dispose();
    app.narrator.removeListener(_heard);
    _voice.dispose();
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

  late String _view = '${app.settings.pdfLayout}|${app.settings.pdfPaper}';
  void _changed() {
    if (!mounted) return;
    // Another layout or paper starts the viewer again.
    final view = '${app.settings.pdfLayout}|${app.settings.pdfPaper}';
    if (view != _view) {
      _ready = false;
      _sel = null;
      _open = null;
      _ranges = const [];
    }
    _view = view;
    setState(() {});
  }

  void _marked() {
    _changed();
    if (_ready && !_reflow) _c.invalidate();
  }

  void _save({bool quiet = false}) {
    // The voice keeps its own place.
    if (_aloud) return;
    lib.moveTo(item, place: {'page': _p}, progress: _p >= _pages - 1 ? 1 : _p / max(1, _pages - 1), unit: _p, quiet: quiet);
  }

  void _moved(int? page) {
    if (page == null || page - 1 == _p) return;
    setState(() => _p = page - 1);
    _touch();
    _save(quiet: true);
  }

  /// How much of the screen the bar at the top covers.
  double get _covered => MediaQuery.paddingOf(context).top + (_chrome || _aloud ? 64 : 0);

  /// Places where some words were found, and which of them is on the screen.
  _Found? _found;

  void _toFound(int i) {
    final f = _found!;
    f.at = i % f.places.length;
    final (p, box, from, to) = f.places[f.at];
    setState(() => _chrome = false);
    if (_reflow) {
      if (_aloud) _away = true;
      _p = p;
      unawaited(_reflowed.currentState?.reveal(p, from, to, below: _covered, low: _aloud ? NarrationBar.height(context) + 70 : 90));
    } else {
      _go(p, show: box);
    }
    if (_ready && !_reflow) _c.invalidate();
  }

  void _lose() {
    setState(() => _found = null);
    if (_ready && !_reflow) _c.invalidate();
  }

  void _go(int p, {Rect? show}) {
    p = p.clamp(0, _pages - 1);
    if (_aloud) setState(() => _away = true);
    if (_reflow) {
      _reflowed.currentState?.jump(p, below: _covered);
      setState(() => _p = p);
      _save(quiet: true);
      return;
    }
    if (!_ready) return;
    if (show != null) {
      if (app.settings.pdfLayout == 'scroll') {
        // As close as it was, a little above the middle. The voice sets how close
        // the page is by itself, so there it starts from the whole width.
        final view = _c.viewSize, z = _aloud ? view.width / _c.layout.pageLayouts[p].width : _c.currentZoom, at = _c.calcRectForRectInsidePage(pageNumber: p + 1, rect: _onPage(show, _c.pages[p])), page = _c.layout.pageLayouts[p];
        final half = view.width / 2 / z, seen = _c.visibleRect;
        final kept = at.left > seen.left + 6 / z && at.right < seen.right - 6 / z;
        final x = page.width <= half * 2.02 ? page.center.dx : kept ? seen.center.dx : at.center.dx.clamp(page.left + half, page.right - half).toDouble();
        unawaited(_c.goTo(_c.calcMatrixFor(Offset(x, at.center.dy + view.height * .16 / z), zoom: z)));
      } else {
        unawaited(_c.goToPage(pageNumber: p + 1, anchor: PdfPageAnchor.top));
      }
      if (_found == null) {
        setState(() => _flash = (p, show));
        Timer(const Duration(milliseconds: 1600), () {
          if (mounted) setState(() => _flash = null);
          if (mounted && _ready && !_reflow) _c.invalidate();
        });
      }
    } else if (app.settings.pdfLayout == 'scroll') {
      // The page starts right below the bar.
      final seen = _c.visibleRect, bar = _covered / _c.currentZoom;
      _c.goToArea(rect: Rect.fromLTWH(seen.left, _c.layout.pageLayouts[p].top - bar, seen.width, seen.height), anchor: PdfPageAnchor.top);
    } else {
      _c.goToPage(pageNumber: p + 1, anchor: PdfPageAnchor.top);
    }
  }

  // Reading aloud

  Future<void> _listen() async {
    final audio = lib.audioOf(item);
    if (audio != null) {
      _save();
      Navigator.pop(context);
      return openPlayer(app.rootContext, audio);
    }
    return _narrate();
  }

  Future<void> _narrate() async {
    if (_aloud) return _hush();
    if (_opening) return;
    _opening = true;
    try {
      await _start();
    } on Object catch (e) {
      debugPrint('narrate pdf: $e');
      if (mounted) showNote('The words of this file couldn\'t be read');
    } finally {
      _opening = _starting = false;
    }
    _heard();
  }

  /// The first words that can be read on the screen.
  Future<(int, int)?> _topOf(PdfScript script) async {
    if (_reflow) {
      final first = _reflowed.currentState?.firstBelow(_covered + 8);
      final box = first == null ? null : (await script.sheet(first.$1)).box(first.$2);
      return box == null ? null : script.spotAt(first!.$1, box.center);
    }
    if (!_ready) return null;
    final top = _c.localToDocument(Offset(_c.viewSize.width / 2, MediaQuery.paddingOf(context).top + (_aloud ? 64 : 4)));
    final hit = _c.getPdfPageHitTestResult(top, useDocumentLayoutCoordinates: true), n = _c.pageNumber ?? _p + 1;
    return hit != null && hit.page.pageNumber == n ? script.spotAt(n - 1, Offset(0, 1 - hit.offset.y / hit.page.height), below: true) : (n - 1, 0);
  }

  /// Goes on reading with what is on the screen.
  Future<void> _fromHere() async {
    final d = app.narrator.doc;
    if (d is! PdfScript) return;
    final at = await _topOf(d);
    if (at == null || !mounted) return;
    setState(() => _away = false);
    await app.narrator.jump(at.$1, at.$2);
  }

  Future<void> _start() async {
    final script = await PdfScript.open(lib, item);
    var at = (_p, 0);
    try {
      if (!await script.speaks(_p)) {
        if (mounted) showNote('These pages are pictures of text, so there are no words to read out');
        return;
      }
      at = await _topOf(script) ?? at;
    } finally {
      unawaited(script.close());
    }
    if (!mounted || !await readyVoice(context) || !mounted) return;
    app.use(app.narrator);
    _save();
    _starting = true;
    _setAloud(true);
    await app.narrator.start(item, s: at.$1, o: at.$2);
  }

  Future<void> _hush() async {
    _setAloud(false);
    await app.narrator.close();
  }

  void _setAloud(bool on) {
    if (_aloud == on || !mounted) return;
    final n = app.narrator;
    if (on) {
      _sitting.rest();
      n.addListener(_heard);
      _zoom = 0;
      _following = 0;
      _legs.start();
    } else {
      n.removeListener(_heard);
      _legs.stop();
      _voice.clear();
      _spoken = null;
    }
    _unselect();
    setState(() {
      _aloud = on;
      _away = false;
      _chrome = false;
    });
    if (on) return;
    _touch();
    // The page on the screen counts again, not the one that was being read.
    if (_reflow) {
      _reflowed.currentState?.tell();
    } else if (_ready && _c.isReady) {
      _moved(_c.pageNumber);
    }
    _save();
  }

  void _heard() {
    final n = app.narrator;
    if (_starting || !mounted || !_aloud) return;
    if (n.item?.id != item.id) return _setAloud(false);
    if (n.problem ?? n.notice case final said? when said != _told) {
      _told = said;
      n.notice = null;
      showNote(said);
    }
  }

  /// A box on a page as it is on the screen now.
  Rect? _onScreen(int page, Rect box) {
    if (!_ready || !_c.isReady || page >= _c.pages.length) return null;
    final r = _c.calcRectForRectInsidePage(pageNumber: page + 1, rect: _onPage(box, _c.pages[page]));
    return Rect.fromPoints(_c.documentToLocal(r.topLeft), _c.documentToLocal(r.bottomRight));
  }

  void _walk(double dt) {
    final n = app.narrator, x = n.sentence;
    if (n.item?.id != item.id || x == null) return;
    final next = x != _spoken;
    _spoken = x;
    _voice.look();
    final word = _voice.word;
    if (word == null) return;
    if (word.$1 != _p && !_away) setState(() => _p = word.$1);
    final still = app.settings.buddyReduceMotion && MediaQuery.disableAnimationsOf(context);
    if (_reflow) {
      final r = _reflowed.currentState, box = r?.spoken;
      if (box == null) {
        if (r != null && !_away && _following++ > 40) {
          _following = 0;
          r.jump(word.$1, below: _covered);
        }
        return;
      }
      _following = 0;
      _voice.walk(dt, box, still: still, fresh: false, left: 0, right: MediaQuery.sizeOf(context).width);
      final at = r!.scroll.position, y = box.center.dy - at.pixels, room = at.viewportDimension;
      if (_away && next && y > room * .1 && y < room * .62) setState(() => _away = false);
      if (!_away && !at.isScrollingNotifier.value && (y < room * .16 || y > room * .60)) {
        unawaited(at.animateTo((box.center.dy - room * .30).clamp(at.minScrollExtent, at.maxScrollExtent), duration: Duration(milliseconds: still ? 1 : 520), curve: Curves.easeInOutCubic));
      }
      return;
    }
    if (!_ready || !_c.isReady) return;
    final zoom = _c.currentZoom, start = _c.documentToLocal(Offset.zero);
    final here = _onScreen(word.$1, word.$2);
    if (here == null) return;
    _voice.walk(dt, here.shift(-start), still: still, fresh: (zoom - _zoom).abs() > .0001, left: -start.dx, right: _c.viewSize.width - start.dx);
    _zoom = zoom;
    if (_away && next && (Offset.zero & _c.viewSize).deflate(90).contains(here.center)) setState(() => _away = false);
    if (!_away) _follow(here, zoom, still);
  }

  /// Keeps the words in view. Small print on a narrow screen is brought closer,
  /// so that its column fills the width.
  void _follow(Rect word, double zoom, bool still) {
    if (_following > 0) {
      _following--;
      return;
    }
    final view = _c.viewSize, pad = MediaQuery.paddingOf(context);
    final top = pad.top + 72, low = view.height - NarrationBar.height(context) - pad.bottom - 24;
    void tooSmall(double height) {
      if (_smallTold || height >= 8.5) return;
      _smallTold = true;
      showNote('The print is small on this screen', action: 'Text only', onAction: () => mounted && !_reflow ? _setReflow(true) : null);
    }

    if (app.settings.pdfLayout != 'scroll') {
      tooSmall(word.height);
      if (_c.pageNumber != null && (_c.pageNumber! - 1 - _p).abs() > (app.settings.pdfLayout == 'double' ? 1 : 0)) {
        _following = 40;
        unawaited(_c.goToPage(pageNumber: _p + 1));
      }
      return;
    }
    final column = _onScreen(_p, Rect.fromLTRB(_voice.column.$1, 0, _voice.column.$2, .01)) ?? word;
    // Never closer than a whole line.
    final fits = view.width * .94 / column.width;
    final closer = column.width > view.width * 1.02 ? fits : word.height < 15 ? min(fits, 17 / word.height).clamp(1.0, 4.0) : 1.0;
    tooSmall(word.height * closer);
    final off = closer > 1.06 || closer < .97 || word.top < top || word.bottom > low - (low - top) * .28 || word.left < 0 || word.right > view.width;
    if (!off) return;
    _following = 40;
    final to = zoom * closer, wide = column.width * closer < view.width * .98;
    final x = wide ? column.center.dx : word.center.dx;
    final middle = _c.localToDocument(Offset(x, word.center.dy)).translate(0, (view.height / 2 - (top + (low - top) * .26)) / to);
    unawaited(_c.goTo(_c.calcMatrixFor(middle, zoom: to), duration: Duration(milliseconds: still ? 1 : 520)));
  }

  /// A tap on a word goes on reading from there.
  Future<void> _readFrom(int page, Offset at) async {
    final d = app.narrator.doc;
    if (d is! PdfScript) return;
    final spot = await d.spotAt(page, at);
    if (spot == null || !mounted) return;
    setState(() => _away = false);
    await app.narrator.jump(spot.$1, spot.$2);
  }

  // Boxes are kept as parts of the page, counted from its top left corner.
  Rect _part(PdfRect r, PdfPage page) {
    final b = r.toRect(page: page);
    return Rect.fromLTRB(b.left / page.width, b.top / page.height, b.right / page.width, b.bottom / page.height);
  }

  PdfRect _onPage(Rect r, PdfPage page) => Rect.fromLTRB(r.left * page.width, r.top * page.height, r.right * page.width, r.bottom * page.height).toPdfRect(page: page);

  void _paintMarks(Canvas canvas, Rect at, PdfPage page) {
    final n = page.pageNumber - 1, dark = app.settings.pdfPaper == 'dark';
    Rect on(Rect r) => Rect.fromLTRB(at.left + r.left * at.width, at.top + r.top * at.height, at.left + r.right * at.width, at.top + r.bottom * at.height);
    for (final s in lib.savedIn(item)) {
      if (s.place['page'] != n) continue;
      if (s.kind == MarkKind.bookmark) {
        final w = at.width * .045, x = at.right - w * 2;
        canvas.drawPath(
            Path()
              ..moveTo(x, at.top)
              ..lineTo(x + w, at.top)
              ..lineTo(x + w, at.top + w * 1.6)
              ..lineTo(x + w / 2, at.top + w * 1.15)
              ..lineTo(x, at.top + w * 1.6)
              ..close(),
            Paint()..color = const Color(0xFF7C5CFC));
        continue;
      }
      final paint = Paint()
        ..color = markColors[s.color % 4].withValues(alpha: dark ? .42 : .55)
        ..blendMode = dark ? BlendMode.srcOver : BlendMode.multiply;
      for (final b in markBoxes(s)) {
        canvas.drawRRect(RRect.fromRectAndRadius(on(b).inflate(at.width * .001), Radius.circular(at.width * .003)), paint);
      }
      if (s.note.isNotEmpty && markBoxes(s).isNotEmpty) paintNoteSign(canvas, on(markBoxes(s).last).topRight, at.width * .026);
    }
    if (_found case final f?) {
      for (final (i, (p, r, _, _)) in f.places.indexed) {
        if (p != n || r == null) continue;
        // The others get a frame, so they don't look like the reader's own marks.
        final here = i == f.at, paint = Paint()..color = const Color(0xFFFFA726).withValues(alpha: here ? .8 : .9);
        if (here) {
          paint.blendMode = dark ? BlendMode.srcOver : BlendMode.multiply;
        } else {
          paint
            ..style = PaintingStyle.stroke
            ..strokeWidth = at.width * .002;
        }
        canvas.drawRRect(RRect.fromRectAndRadius(on(r).inflate(at.width * .002), Radius.circular(at.width * .004)), paint);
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
    _reflowed.currentState?.unpick();
    setState(() {
      _sel = null;
      _pick = null;
      _ranges = const [];
      _open = null;
    });
  }

  /// Words picked in the text-only view.
  PickedWords? _pick;

  String get _words => _open?.text ?? _pick?.text ?? _ranges.map((r) => r.text).join(' ').replaceAll('\u0002', '').replaceAll(RegExp(r'\s+'), ' ').trim();

  /// One box for every line of the selection.
  List<(int, Rect)> _lines() => [
        for (final b in _pick?.boxes ?? const <Rect>[]) (_pick!.page, b),
        for (final r in _ranges)
          for (final b in r.enumerateFragmentBoundingRects())
            if (b.bounds.right > b.bounds.left) (r.pageNumber - 1, _part(b.bounds, _c.pages[r.pageNumber - 1])),
      ];

  void _keep(int color, {String note = ''}) {
    final all = _lines();
    for (final page in {for (final (p, _) in all) p}) {
      final here = _pick?.text ?? _ranges.where((r) => r.pageNumber - 1 == page).map((r) => r.text).join(' ').replaceAll('\u0002', '').replaceAll(RegExp(r'\s+'), ' ').trim();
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
    if (d.type == PdfViewerGeneralTapType.doubleTap && _mouse) {
      unawaited(_c.textSelectionDelegate.selectWord(d.documentPosition));
      return true;
    }
    if (d.type != PdfViewerGeneralTapType.tap) return false;
    if (_sel != null || _open != null) {
      _unselect();
      return true;
    }
    final hit = _c.getPdfPageHitTestResult(d.documentPosition, useDocumentLayoutCoordinates: true);
    if (hit != null) {
      final spot = Offset(hit.offset.x / hit.page.width, 1 - hit.offset.y / hit.page.height), n = hit.page.pageNumber - 1;
      if (_aloud) {
        unawaited(_readFrom(n, spot));
        return true;
      }
      final mark = lib.savedIn(item).where((s) => s.kind != MarkKind.bookmark && s.place['page'] == n && markBoxes(s).any((b) => b.inflate(.006).contains(spot))).firstOrNull;
      if (mark != null) {
        setState(() {
          _open = mark;
          _chrome = false;
        });
        return true;
      }
    }
    if (_aloud) return true;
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
      unawaited(_c.setZoom(_c.centerPosition, _c.currentZoom * 1.25));
    } else if (!_reflow && _ready && (k == LogicalKeyboardKey.minus || k == LogicalKeyboardKey.numpadSubtract)) {
      unawaited(_c.setZoom(_c.centerPosition, _c.currentZoom / 1.25));
    } else if (ctrl) {
      return false;
    } else if (_found != null && (k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.f3)) {
      _toFound(_found!.at + (HardwareKeyboard.instance.isShiftPressed ? -1 : 1));
    } else if (_aloud && k == LogicalKeyboardKey.space) {
      app.narrator.toggle();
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
    } else if (k == LogicalKeyboardKey.keyL) {
      _listen();
    } else if (k == LogicalKeyboardKey.keyT) {
      _contents();
    } else if (k == LogicalKeyboardKey.f11) {
      toggleFullScreen();
    } else if (k == LogicalKeyboardKey.escape) {
      if (_sel != null || _open != null || _pick != null) {
        _unselect();
      } else if (_found != null) {
        _lose();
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
    if (_aloud) setState(() => _away = true);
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
    final go = await openSheet<Object>(context, (_) => _PdfContents(this, search), tall: true);
    if (!mounted) return;
    if (go is _Found) {
      _unselect();
      _found = go;
      _toFound(go.at);
    } else if (go case (final int p, final Rect? box)) {
      _found = null;
      _go(p, show: box);
    }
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
      _pick = null;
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
                ? Reflow(
                    key: _reflowed,
                    file: _file,
                    start: _p,
                    below: _covered,
                    onReady: (n) => _pages = n,
                    onPage: (p) {
                      if (p == _p) return;
                      setState(() => _p = p);
                      _touch();
                      _save(quiet: true);
                    },
                    voice: _aloud ? _voice : null,
                    low: _aloud ? NarrationBar.height(context) : 0,
                    onDrag: _dragged,
                    marks: [for (final s in lib.savedIn(item)) if (s.kind != MarkKind.bookmark) s],
                    found: [
                      if (_found case final f?)
                        for (final (i, (p, _, a, z)) in f.places.indexed) (p, a, z, i == f.at),
                    ],
                    ribbons: {for (final s in lib.savedIn(item)) if (s.kind == MarkKind.bookmark) s.place['page'] as int},
                    onPick: (p) => setState(() {
                      _pick = p;
                      _open = null;
                      _chrome = false;
                    }),
                    onTap: (page, letter) async {
                      if (_pick != null || _open != null) return _unselect();
                      final mark = _aloud || page == null || letter == null ? null : _reflowed.currentState?.markAt(page, letter);
                      if (mark != null) {
                        return setState(() {
                          _open = mark;
                          _chrome = false;
                        });
                      }
                      if (!_aloud) return setState(() => _chrome = !_chrome);
                      final d = app.narrator.doc;
                      if (letter == null || page == null || d is! PdfScript) return;
                      final at = (await d.sheet(page)).box(letter);
                      if (at != null) await _readFrom(page, at.center);
                    },
                  )
                : Listener(
                    onPointerDown: (e) => _mouse = e.kind == PointerDeviceKind.mouse,
                    onPointerSignal: (e) => e is PointerScrollEvent ? _dragged() : null,
                    child: PdfViewer(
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
                      // The first and the last page can be pulled out from under the bars.
                      boundaryMargin: layout == 'scroll' ? (MediaQuery.sizeOf(context).width >= Gap.wide ? const EdgeInsets.only(top: 40, bottom: 90) : const EdgeInsets.only(top: 150, bottom: 190)) : null,
                      scrollByMouseWheel: .9,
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
                      onViewerReady: (doc, controller) {
                        setState(() {
                          _pages = doc.pages.length;
                          _ready = true;
                        });
                        if (_p == 0 && _chrome && layout == 'scroll') _c.goTo(_c.value.clone()..translateByDouble(0, (MediaQuery.paddingOf(context).top + 64) / _c.currentZoom, 0, 1), duration: Duration.zero);
                      },
                      onPageChanged: _moved,
                      onGeneralTap: (context, controller, d) => _tapped(d),
                      onInteractionStart: (_) => _dragged(),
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
                  )),
          ),
          if (_aloud) const Positioned(left: 0, top: 0, child: NoteLift(148)),
          if (_aloud) ...[
            if (!_reflow && _ready) Positioned.fill(child: IgnorePointer(child: RepaintBoundary(child: CustomPaint(painter: VoiceMarks(_voice, _onScreen, dark: paper == 'dark', moves: _Moving(_c)))))),
            Positioned.fill(
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: VoiceBuddy(
                      _voice,
                      () => _reflow ? _reflowed.currentState?.origin ?? Offset.zero : _ready && _c.isReady ? _c.documentToLocal(Offset.zero) : Offset.zero,
                      day: _reflow ? !PageInk.of(context, set.readerTheme).dark : paper != 'dark',
                      moves: _reflow ? _voice.lit : _Moving(_c),
                    ),
                  ),
                ),
              ),
            ),
            ..._aloudBars(context, many ? chapterName(_parts[_chapter].title, _chapter) : ''),
          ],
          if (!_chrome && !_aloud)
            Positioned(
              bottom: MediaQuery.paddingOf(context).bottom + 12,
              left: 0,
              right: 0,
              child: Center(child: _found != null ? FoundBar(_found!.words, _found!.at, _found!.places.length, onStep: (by) => _toFound(_found!.at + by), onDone: _lose) : _Pill(page: _p, pages: _pages, onOpen: () => setState(() => _chrome = true), onListen: _listen)),
            ),
          if (!_aloud) ReaderChrome(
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
            actions: [IconBtn(A4Icons.search, 'Find words', () => _contents(search: true))],
            onPrevious: _p > 0 ? () => _turn(-1) : null,
            step: 'page',
            onNext: _p + 1 < _pages ? () => _turn(1) : null,
            tools: [
              Tool(A4Icons.list, 'Contents', _contents),
              Tool(A4Icons.type, 'View', () => openSheet<void>(context, (_) => _PdfLook(this), tall: true)),
              Tool(A4Icons.headphones, 'Listen', _listen, color: c.listenText),
              Tool(_reflow ? A4Icons.fileText : A4Icons.wrapText, _reflow ? 'Pages' : 'Text only', () => _setReflow(!_reflow), color: _reflow ? c.accent : null),
              Tool(A4Icons.highlighter, 'Saved', () => openSheet<void>(context, (_) => MarksSheet(item, onGo: _toMark), tall: true)),
              if (canFullScreen)
                Tool(A4Icons.maximize, 'Full screen', () {
                  toggleFullScreen();
                  setState(() => _chrome = false);
                }),
            ],
          ),
          if ((_sel != null || _open != null) && _ready && !_reflow || (_pick != null || _open != null) && _reflow && _reflowed.currentState != null)
            _Placed(
              moves: _reflow ? _reflowed.currentState!.scroll : _Moving(_c),

                boxes: () {
                  if (_reflow) return _open != null ? _reflowed.currentState!.boxesOfMark(_open!) : _reflowed.currentState!.boxesOf(_pick!.page, _pick!.from, _pick!.to);
                  final all = _open != null ? [for (final b in markBoxes(_open!)) (_open!.place['page'] as int, b)] : _lines();
                  return [
                    for (final (p, b) in all)
                      if (_c.documentToGlobal(_c.calcRectForRectInsidePage(pageNumber: p + 1, rect: _onPage(b, _c.pages[p])).topLeft) case final a?)
                        if (_c.documentToGlobal(_c.calcRectForRectInsidePage(pageNumber: p + 1, rect: _onPage(b, _c.pages[p])).bottomRight) case final z?) Rect.fromPoints(a, z),
                  ];
                },
              builder: (boxes) => SelectionBar(
                handles: false,
                floor: _aloud ? NarrationBar.height(context) + MediaQuery.paddingOf(context).bottom : 0,
                open: _open,
                boxes: () => boxes,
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

  /// Moving the page by hand puts the bars away, and lets go of the voice.
  void _dragged() {
    if (_aloud ? !_away : _chrome) {
      setState(() {
        _away = _aloud;
        _chrome = false;
      });
    }
  }

  List<Widget> _aloudBars(BuildContext context, String name) {
    final c = context.c, pad = MediaQuery.paddingOf(context);
    return [
      Positioned(
        left: 0,
        right: 0,
        top: 0,
        child: Container(
          color: c.surface2,
          padding: EdgeInsets.only(top: pad.top),
          child: TopBar(item.title, sub: ['Page ${_p + 1} of $_pages', if (name.isNotEmpty) name].join(' · '), actions: [
            Builder(
              builder: (context) => IconBtn(
                A4Icons.ellipsisVertical,
                'More options',
                () => openMenu(context, [
                  MenuItem('Contents', A4Icons.list, _contents),
                  MenuItem('Find words', A4Icons.search, () => _contents(search: true)),
                  MenuItem(_reflow ? 'Text and page' : 'Page view', A4Icons.type, () => openSheet<void>(this.context, (_) => _PdfLook(this), tall: true)),
                  MenuItem(_reflow ? 'Show the pages as printed' : 'Fit the text to the screen', A4Icons.wrapText, () => _setReflow(!_reflow)),
                  MenuItem('Stop reading aloud', A4Icons.x, _hush),
                ]),
                color: c.text2,
              ),
            ),
          ]),
        ),
      ),
      if (_away || _found != null)
        Positioned(
          left: 0,
          right: 0,
          bottom: pad.bottom + NarrationBar.height(context) + 12,
          child: Column(mainAxisSize: MainAxisSize.min, spacing: 8, children: [
            if (_away) VoiceAway(onBack: () => setState(() => _away = false), onHere: _fromHere),
            if (_found case final f?) FoundBar(f.words, f.at, f.places.length, onStep: (by) => _toFound(f.at + by), onDone: _lose),
          ]),
        ),
      Positioned(left: 0, right: 0, bottom: 0, child: NarrationBar(marked: _bookmark != null, onMark: _toggleBookmark, onStop: _hush)),
    ];
  }

  void _toMark(Saved s) => _go(s.place['page'] as int, show: markBoxes(s).firstOrNull);
}

class _Found {
  _Found(this.words, this.places, this.at);
  final String words;

  /// The page, the box, and the first and last letter in the text of the page.
  final List<(int, Rect?, int, int)> places;
  int at;
}

/// What stays on the page while the bars are away: a way to listen, and the page
/// number, which brings the bars back.
class _Pill extends StatelessWidget {
  const _Pill({required this.page, required this.pages, required this.onOpen, required this.onListen});
  final int page, pages;
  final VoidCallback onOpen, onListen;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.surface2.withValues(alpha: .96),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: c.lineStrong.withValues(alpha: .6)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Tap(
          radius: 22,
          tip: 'Listen',
          onTap: onListen,
          child: Padding(padding: const EdgeInsets.fromLTRB(14, 10, 10, 10), child: A4Icon2(A4Icons.headphones, c.listenText, size: 20)),
        ),
        Container(width: 1, height: 20, color: c.lineStrong.withValues(alpha: .6)),
        Tap(
          radius: 22,
          label: 'Page ${page + 1} of $pages. Show the controls',
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text('${page + 1} of $pages', style: T.labelL.copyWith(color: c.text)),
              const SizedBox(width: 6),
              RotatedBox(quarterTurns: 2, child: A4Icon2(A4Icons.chevronDown, c.text2, size: 16)),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// Looks where something is after each frame that may have moved it.
class _Placed extends StatefulWidget {
  const _Placed({required this.moves, required this.boxes, required this.builder});
  final Listenable moves;
  final List<Rect> Function() boxes;
  final Widget Function(List<Rect>) builder;
  @override
  State<_Placed> createState() => _PlacedState();
}

class _PlacedState extends State<_Placed> {
  List<Rect> _at = const [];
  bool _due = false;

  @override
  void initState() {
    super.initState();
    widget.moves.addListener(_look);
    _look();
  }

  @override
  void didUpdateWidget(_Placed old) {
    super.didUpdateWidget(old);
    old.moves.removeListener(_look);
    widget.moves.addListener(_look);
    _look();
  }

  @override
  void dispose() {
    widget.moves.removeListener(_look);
    super.dispose();
  }

  void _look() {
    if (_due) return;
    _due = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _due = false;
      if (!mounted) return;
      final now = widget.boxes();
      if (!listEquals(now, _at)) setState(() => _at = now);
    });
  }

  @override
  Widget build(BuildContext context) => widget.builder(_at);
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
  final _hits = <(int, Rect?, String, String, String, int, int)>[];
  Timer? _wait;
  _PdfReaderState get r => widget.reader;

  @override
  void dispose() {
    _job++;
    _wait?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _open(int i) => Navigator.pop(context, _Found(_query.text.trim(), [for (final (p, box, _, _, _, a, z) in _hits) (p, box, a, z)], i));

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
          final (before, after) = around(text.fullText, m.start, m.end);
          _hits.add((page.pageNumber - 1, box, clean(before), clean(m[0]!), clean(after), m.start, m.end));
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
              textInputAction: TextInputAction.search,
              onSubmitted: (_) {
                if (_hits.isNotEmpty) _open(max(0, _hits.indexWhere((h) => h.$1 >= r._p)));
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
                  final (p, _, before, match, after, _, _) = _hits[i];
                  return Tap(
                    onTap: () => _open(i),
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
                'marks' => MarksSheet(r.item, bare: true, onGo: (s) => Navigator.pop(context, (s.place['page'] as int, markBoxes(s).firstOrNull))),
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

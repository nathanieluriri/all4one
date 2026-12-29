import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../audio/sentences.dart';
import '../audio/sound.dart';
import '../audio/speech.dart' show Script;
import '../buddy/buddy.dart' show Beat, buddyOnReel, speciesOf;
import '../data/fmt.dart';
import '../data/lang.dart';
import '../data/library.dart';
import '../data/models.dart';
import '../data/pairing.dart';
import '../data/settings.dart';
import '../formats/book.dart';
import '../motion/haptics.dart';
import '../platform/awake.dart';
import '../platform/window.dart';
import '../reader/document.dart';
import '../reader/layout.dart';
import '../reader/pager.dart';
import '../reader/piece.dart';
import '../theme/icon.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'buddies.dart';
import 'contents_panel.dart';
import 'found.dart';
import 'dusk.dart';
import 'guide.dart';
import 'keys_card.dart';
import 'listening_settings.dart' show openBuddies;
import 'marks_sheet.dart';
import 'narration_bar.dart';
import 'open.dart';
import 'reader_chrome.dart';
import 'reader_look.dart';
import 'reader_menu.dart';
import 'say_sheet.dart';
import 'soon.dart';
import 'voice_sheet.dart';
import 'widgets.dart';

class EbookReader extends StatefulWidget {
  const EbookReader({super.key, required this.item, this.place, this.narrate = false});
  final Item item;
  final Map<String, dynamic>? place;
  final bool narrate;
  @override
  State<EbookReader> createState() => _EbookReaderState();
}

class _EbookReaderState extends State<EbookReader> with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  Item get item => widget.item;
  Library get lib => app.lib;
  Document? _doc;
  Object? _problem;

  /// The first word on the page: section and offset.
  int _s = 0, _o = 0;
  final _layouts = <int, SectionLayout>{};
  final _coming = <int, Future<SectionLayout>>{};
  final _pager = PagerController();
  final _marks = PageMarks();
  final _pieces = Pieces();
  final _scroll = GlobalKey<_ScrollPagesState>();
  PageLook? _look;
  Size _page = Size.zero;
  int _spread = 1, _round = 0;
  bool _chrome = false, _paged = true;
  Run? _sel;
  Saved? _open;
  int? _slide;
  final _back = <(int, int)>[];
  late final _sitting = Sitting(lib, item, Act.read, () => item.progress);
  Timer? _beat, _idle;

  // Reading aloud
  late final _legs = Beat(this, (dt) {
    _walk(dt);
    final n = app.narrator;
    return (!n.playing || n.waiting) && n.sentence == _spoken && _guide.resting && !_pager.moving;
  });
  final _guide = Guide();
  bool _aloud = false, _away = false, _auto = false, _starting = false;

  /// Something about the picked words is open, in place of their bar.
  bool _asking = false;

  /// It is some days since somebody read here.
  late bool _long = widget.place == null && !widget.narrate && WhereWereWe.after(item.movedAt, clock());
  Sentence? _spoken;
  String? _told;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    lib.addListener(_marked);
    app.settings.addListener(_restyle);
    HardwareKeyboard.instance.addHandler(_key);
    _start();
    _beat = Timer.periodic(const Duration(seconds: 10), (_) => _sitting.tick());
    _touch();
    immerse(true);
  }

  Future<void> _start() async {
    try {
      final d = await Document.open(lib, item);
      final want = widget.place ?? item.place;
      final live = widget.place?['here'] == true ? item.place : want;
      if (live?['s'] != null) {
        _s = (live!['s'] as int).clamp(0, d.sections - 1);
        _o = live['o'] as int;
      }
      if (!mounted) {
        await d.close();
        return;
      }
      setState(() => _doc = d);
      if (app.settings.readerAwake) stayAwake(true);
    } on LockedFile catch (e) {
      setState(() => _problem = e);
    } on Object catch (e) {
      debugPrint('open ${item.id}: $e');
      setState(() => _problem = e);
    }
    _marked();
    if (_doc == null || !mounted) return;
    if (widget.place?['here'] == true && app.narrator.item?.id == item.id) {
      _setAloud(true);
    } else if (widget.narrate) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _narrate());
    } else {
      unawaited(app.narrator.headStart(item));
    }
  }

  @override
  void dispose() {
    _legs.dispose();
    _found?.dispose();
    app.narrator
      ..removeListener(_heard)
      ..leave(item);
    _beat?.cancel();
    _idle?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    HardwareKeyboard.instance.removeHandler(_key);
    lib.removeListener(_marked);
    app.settings.removeListener(_restyle);
    lib.whileClosing(() {
      _sitting.rest();
      _save();
    });
    unawaited(_doc?.close());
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

  /// Time only counts while somebody turns pages: it stops after 5 minutes.
  void _touch() {
    if (_aloud) return;
    _sitting.go();
    _idle?.cancel();
    _idle = Timer(const Duration(minutes: 5), _sitting.rest);
  }

  void _restyle() {
    if (mounted) setState(() {});
  }

  void _marked() {
    if (!mounted) return;
    final dark = PageInk.of(context, app.settings.readerTheme).dark;
    _marks.highlights = [
      for (final s in lib.savedIn(item))
        if (s.kind != MarkKind.bookmark && s.place['s'] != null && s.place['e'] != null)
          (Run(s.place['s'] as int, s.place['o'] as int, s.place['e'] as int), markColors[s.color % 4].withValues(alpha: dark ? .34 : .42)),
    ];
    _marks.notes = [
      for (final s in lib.savedIn(item))
        if (s.note.isNotEmpty && s.place['s'] != null && s.place['e'] != null) Run(s.place['s'] as int, s.place['o'] as int, s.place['e'] as int),
    ];
    _marks.changed();
  }

  void _save({bool quiet = false}) {
    final d = _doc;
    if (d == null || _aloud) return;
    final done = _atEnd(d);
    lib.moveTo(item, place: {'s': _s, 'o': _o}, progress: done ? 1 : min(.99, d.progress(_s, _o)), unit: d.chapterAt(_s, _o), quiet: quiet);
    final audio = lib[item.pair];
    if (audio != null && app.player.item?.id != audio.id && !done) {
      final p = Pairing(lib, item, audio), ms = p.msAt(_s, _o);
      lib.moveTo(audio, place: {'ms': ms}, progress: ms / max(1, audio.durationMs), unit: p.audioChapterAt(ms), quiet: true);
    }
  }

  bool _atEnd(Document d) {
    if (_s < d.sections - 1 && d.lens.skip(_s + 1).any((l) => l > 40)) return false;
    final l = _layouts[_s];
    if (l == null || l.pages.isEmpty) return false;
    return _paged ? l.pageOf(_o) + _spread >= l.pages.length : _scroll.currentState?.atEnd ?? false;
  }

  // Layout

  Future<SectionLayout> _lay(int s) {
    final ready = _layouts[s];
    if (ready != null) return SynchronousFuture(ready);
    final round = _round;
    return _coming[s] ??= () async {
      final d = _doc!;
      final doc = await d.doc(s);
      final l = await laySection(doc, _look!, _page.width, _page.height, await d.pictures(s));
      paginate(l, _page.height);
      if (round != _round) return l;
      _layouts[s] = l;
      _layouts.removeWhere((k, _) => (k - _s).abs() > 3 && (k - s).abs() > 3);
      unawaited(_coming.remove(s));
      if (mounted) setState(() {});
      return l;
    }();
  }

  void _measure(PageLook look, Size page, int spread, bool paged) {
    if (look == _look && page == _page && spread == _spread && paged == _paged) return;
    _look = look;
    _page = page;
    _spread = spread;
    _paged = paged;
    _round++;
    _layouts.clear();
    _coming.clear();
    _sel = null;
    _marks.selection = null;
  }

  void _warm() {
    final d = _doc;
    if (d == null || _look == null) return;
    _lay(_s).then((_) async {
      if (!mounted) return;
      if (_s + 1 < d.sections) await _lay(_s + 1);
      if (_s > 0 && mounted) await _lay(_s - 1);
    });
  }

  /// The spread [distance] turns away. Null when there is none, and a page of
  /// -1 when it is still being set.
  (int, int)? _spot(int distance) {
    final d = _doc!;
    var s = _s;
    final here = _layouts[s];
    if (here == null) return distance == 0 ? (s, -1) : null;
    var p = here.pageOf(_o) ~/ _spread + distance;
    int spreads(SectionLayout l) => (l.pages.length / _spread).ceil();
    while (true) {
      final l = _layouts[s];
      if (l == null) return (s, -1);
      if (p < 0) {
        if (s == 0) return null;
        s--;
        if (_layouts[s] == null) return (s, -2);
        p += spreads(_layouts[s]!);
      } else if (p >= spreads(l)) {
        p -= spreads(l);
        s++;
        if (s >= d.sections) return null;
      } else {
        return (s, p * _spread);
      }
    }
  }

  Future<void> _turned(int dir) async {
    _long = false;
    final spot = _spot(dir);
    if (spot == null) return;
    final (s, p) = spot;
    if (p < 0) {
      final l = await _lay(s);
      if (!mounted) return;
      _goTo(s, p == -2 ? l.pages[(l.pages.length - 1) ~/ _spread * _spread].start : 0, remember: false);
    } else {
      _goTo(s, _layouts[s]!.pages[p].start, remember: false);
    }
    _auto = false;
  }

  void _goTo(int s, int o, {bool remember = true}) {
    _long = false;
    if (!_auto) _away = _aloud;
    if (remember && (s, o) != (_s, _o)) {
      _back.add((_s, _o));
      if (_back.length > 20) _back.removeAt(0);
    }
    setState(() {
      _s = s;
      _o = o;
      _unselect();
    });
    if (!_paged) _scroll.currentState?.jump(s, o);
    _touch();
    _save(quiet: true);
  }

  // Reading aloud

  void _setAloud(bool on) {
    if (_aloud == on) return;
    final n = app.narrator;
    if (on) {
      _save();
      _sitting.rest();
      n.addListener(_heard);
      _legs.start();
    } else {
      n.removeListener(_heard);
      _legs.stop();
      _guide.hide();
      _marks
        ..sentence = null
        ..word = null
        ..changed();
    }
    setState(() {
      _aloud = on;
      _away = _long = false;
      _chrome = false;
      _unselect();
    });
    if (!on) {
      _touch();
      _save();
    }
  }

  Future<void> _narrate() async {
    if (_aloud) return _hush();
    final d = _doc;
    if (d == null) return;
    // Without a word in the book no voice helps, and the narrator says so.
    final speaks = await Script(item, d).speaks(_s);
    if (!mounted || speaks && !await readyVoice(context, item, d) || !mounted) return;
    app.use(app.narrator);
    _starting = true;
    _setAloud(true);
    try {
      await app.narrator.start(item, s: _s, o: _o);
    } finally {
      _starting = false;
    }
    if (mounted) _heard();
  }

  Future<void> _hush() async {
    _setAloud(false);
    await app.narrator.close();
  }

  void _heard() {
    final n = app.narrator;
    if (_starting && n.item?.id != item.id) return;
    if (n.item?.id != item.id) return _setAloud(false);
    // The bar tells what went wrong with the voice.
    if (n.notice case final said? when said != _told) {
      _told = said;
      n.notice = null;
      showNote(said);
    }
  }

  void _walk(double dt) {
    final n = app.narrator, x = n.sentence;
    if (n.item?.id != item.id || x == null || _layouts[n.section] == null && n.section == _s) return;
    final line = n.sentenceRun!, w = n.word;
    final word = w == null ? null : Run(n.section, x.from + w.from, x.from + w.to);
    if (_marks.sentence != line || _marks.word != word) {
      _marks
        ..sentence = line
        ..word = word
        ..changed();
    }
    final spot = word?.from ?? x.from;
    final piece = _pieces.of(n.section).where((p) => p.baselineAt(spot) != null).firstOrNull;
    final shown = piece != null && _onPage(n.section, spot);
    if (_away) {
      if (shown && x != _spoken) setState(() => _away = false);
    } else if (!shown && !_pager.moving) {
      _show(n.section, spot);
    }
    _spoken = x;
    final set = app.settings;
    if (!shown || !set.buddyOn || !buddyOpen(set.buddy) || buddyOnReel) return _guide.hide();
    // It needs a moment to get to the next word, so it leaves early.
    const early = 170;
    final to = n.wordIn(early), at = to == null ? Run(n.section, x.from, x.from + 1) : Run(n.section, x.from + to.from, x.from + to.to);
    final done = to == null ? 0.0 : ((n.sentenceMs + early - to.start) / max(1, to.end - to.start)).clamp(0.0, 1.0);
    _guide.follow(dt, piece, at, done, species: speciesOf(set.buddy), scale: Guide.sizeOf(set.buddySize), still: set.buddyReduceMotion && MediaQuery.disableAnimationsOf(context), awake: n.playing, sleepy: n.drowse.depth > .45);
  }

  bool _onPage(int s, int o) {
    if (!_paged) return _scroll.currentState?.shows(s, o) ?? false;
    final l = _layouts[s];
    if (s != _s || l == null) return false;
    final first = l.pageOf(_o) ~/ _spread * _spread, p = l.pageOf(o);
    return p >= first && p < first + _spread;
  }

  void _show(int s, int o) {
    _auto = true;
    final l = _layouts[s], next = _paged && l != null ? _spot(1) : null;
    if (next != null && next.$2 >= 0 && next.$1 == s && l!.pageOf(o) ~/ _spread * _spread == next.$2) {
      _pager.turn(1);
    } else if (_paged) {
      _goTo(s, l == null ? o : l.pages[l.pageOf(o) ~/ _spread * _spread].start, remember: false);
      _auto = false;
    } else {
      _scroll.currentState?.reveal(s, o);
      _auto = false;
    }
  }

  Found<Run>? _found;

  void _toFound(int i) {
    final f = _found!, r = f.hits[f.at = i % f.hits.length].place;
    _goTo(r.section, r.from, remember: false);
    setState(() => _chrome = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _marks
        ..flash = r
        ..changed();
    });
  }

  void _here() {
    final f = _found;
    if (f != null) _lose();
    setState(() => _away = false);
    unawaited(f == null ? app.narrator.jump(_s, _o) : app.narrator.jump(f.hits[f.at].place.section, f.hits[f.at].place.from));
  }

  void _lose() {
    _found?.dispose();
    _marks
      ..flash = null
      ..changed();
    setState(() => _found = null);
  }

  void _flash(Run r) {
    _marks
      ..flash = r
      ..changed();
    Timer(const Duration(milliseconds: 1600), () {
      if (_marks.flash == r) {
        _marks
          ..flash = null
          ..changed();
      }
    });
  }

  // Marks

  Saved? get _bookmark {
    final l = _layouts[_s];
    if (l == null) return null;
    final p = l.pageOf(_o), end = _paged ? l.pages[min(l.pages.length - 1, p + _spread - 1)].end : _o + 400;
    return lib.savedIn(item).where((x) => x.kind == MarkKind.bookmark && x.place['s'] == _s && (x.place['o'] as int) >= _o && (x.place['o'] as int) < max(end, _o + 1)).firstOrNull;
  }

  Future<void> _toggleBookmark() async {
    final old = _bookmark;
    if (old != null) {
      lib.dropSaved(old);
    } else {
      final d = _doc!, doc = await d.doc(_s);
      lib.putSaved(
        Saved(
          id: newId(),
          item: item.id,
          kind: MarkKind.bookmark,
          place: {'s': _s, 'o': _o, 'cfi': ?doc.cfi(_s, _o)},
          at: d.progress(_s, _o),
          text: doc.textBetween(_o, min(doc.length, _o + 120)).replaceAll('\n', ' ').trim(),
          createdAt: clock(),
        ),
      );
    }
    setState(() {});
  }

  void _select(Run? r) {
    _sel = r;
    _marks
      ..selection = _open == null ? r : null
      ..changed();
  }

  void _unselect() {
    _open = null;
    if (_sel != null) _select(null);
  }

  String _words(Run r) => _layouts[r.section]?.doc.textBetween(r.from, r.to) ?? '';

  Saved _keep(int color, {String note = ''}) {
    final r = _sel!, d = _doc!, doc = _layouts[r.section]!.doc;
    final s = Saved(
      id: newId(),
      item: item.id,
      kind: MarkKind.highlight,
      place: {'s': r.section, 'o': r.from, 'e': r.to, 'cfi': ?doc.cfi(r.section, r.from)},
      at: d.progress(r.section, r.from),
      text: _words(r),
      note: note,
      color: color,
      createdAt: clock(),
    );
    lib.putSaved(s);
    return s;
  }

  // Input

  bool _key(KeyEvent e) {
    if (e is KeyUpEvent || !mounted || !(ModalRoute.of(context)?.isCurrent ?? false)) return false;
    final ctrl = HardwareKeyboard.instance.isControlPressed;
    final k = e.logicalKey;
    if (app.settings.volumeKeys && Platform.isAndroid && (k == LogicalKeyboardKey.audioVolumeDown || k == LogicalKeyboardKey.audioVolumeUp)) {
      _turn(k == LogicalKeyboardKey.audioVolumeDown ? 1 : -1);
      return true;
    }
    if (ctrl) {
      if (k == LogicalKeyboardKey.keyF) {
        _contents(search: true);
      } else if (k == LogicalKeyboardKey.equal || k == LogicalKeyboardKey.numpadAdd || k == LogicalKeyboardKey.add) {
        app.settings.set('readerSize', min(36.0, app.settings.readerSize + 1));
      } else if (k == LogicalKeyboardKey.minus || k == LogicalKeyboardKey.numpadSubtract) {
        app.settings.set('readerSize', max(12.0, app.settings.readerSize - 1));
      } else if (k == LogicalKeyboardKey.keyC && _sel != null) {
        _copy();
        showNote(t('reader.copied'));
        setState(_unselect);
      } else {
        return false;
      }
      return true;
    }
    if (_found != null && (k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.f3)) {
      _toFound(_found!.at + (HardwareKeyboard.instance.isShiftPressed ? -1 : 1));
    } else if (_aloud && k == LogicalKeyboardKey.space) {
      app.narrator.toggle();
    } else if (k == LogicalKeyboardKey.arrowRight || k == LogicalKeyboardKey.pageDown || k == LogicalKeyboardKey.space || k == LogicalKeyboardKey.arrowDown) {
      _turn(HardwareKeyboard.instance.isShiftPressed && k == LogicalKeyboardKey.space ? -1 : 1);
    } else if (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.pageUp || k == LogicalKeyboardKey.arrowUp) {
      _turn(-1);
    } else if (k == LogicalKeyboardKey.home) {
      _goTo(0, 0);
    } else if (k == LogicalKeyboardKey.end) {
      _goTo(_doc!.sections - 1, max(0, _doc!.lens.last - 1));
    } else if (k == LogicalKeyboardKey.keyT) {
      _contents();
    } else if (k == LogicalKeyboardKey.keyB) {
      _toggleBookmark();
    } else if (k == LogicalKeyboardKey.keyL) {
      _aloud ? _hush() : _listen();
    } else if (k == LogicalKeyboardKey.f11) {
      toggleFullScreen();
    } else if (e.character == '?') {
      openKeys(context, [
        ([_aloud ? t('keys.arrows') : t('keys.space')], t('reader.nextPage')),
        ([t('keys.shift'), t('keys.space')], t('reader.previousPage')),
        if (_aloud) ([t('keys.space')], t('about.keys.playDoes')),
        (['L'], t(_aloud ? 'reader.stopAloud' : 'reader.listen')),
        (['T'], t('reader.contents')),
        ([t('keys.ctrl'), 'F'], t('reader.findWords')),
        (['B'], t('reader.markPage')),
        ([t('keys.ctrl'), '+', '-'], t('about.keys.sizeDoes')),
        ([t('keys.home'), t('keys.end')], t('about.keys.endsDoes')),
        if (canFullScreen) (['F11'], t('reader.fullScreen')),
        ([t('about.keys.esc')], t('common.close')),
      ]);
    } else if (k == LogicalKeyboardKey.escape) {
      if (_sel != null) {
        setState(_unselect);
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

  void _turn(int dir) {
    if (_paged) {
      _pager.turn(dir);
    } else {
      _scroll.currentState?.page(dir);
    }
  }

  void _tap(Offset at) {
    if (_sel != null) return setState(_unselect);
    final hit = _pieces.at(at);
    if (hit != null) {
      final (piece, local) = hit;
      final link = piece.linkAt(local);
      if (link != null) {
        unawaited(_follow(piece.widget.section, link, Rect.fromCenter(center: at, width: 20, height: 24)));
        return;
      }
      final o = piece.offsetAt(local);
      if (_aloud && piece.onText(local)) {
        _away = false;
        unawaited(app.narrator.jump(piece.widget.section, o));
        return;
      }
      final mark = piece.onText(local)
          ? lib
                .savedIn(item)
                .where((s) => s.kind != MarkKind.bookmark && s.place['s'] == piece.widget.section && (s.place['o'] as int) <= o && (s.place['e'] as int? ?? 0) > o)
                .firstOrNull
          : null;
      if (mark != null) {
        setState(() {
          _open = mark;
          _select(Run(mark.place['s'] as int, mark.place['o'] as int, mark.place['e'] as int));
        });
        return;
      }
      final picture = piece.pictureAt(local);
      // A tap on a cover brings up the bars first, like on any other page.
      if (picture != null && (_chrome || !piece.bare)) {
        Navigator.push(context, MaterialPageRoute<void>(builder: (_) => PictureView(_doc!.book, piece.widget.section, picture.image!)));
        return;
      }
    }
    final w = MediaQuery.sizeOf(context).width, zones = app.settings.tapZones;
    final x = at.dx / w;
    if (!_chrome && zones != 'off' && _paged) {
      if (zones == 'forward') {
        if (x < .3 && at.dy < MediaQuery.sizeOf(context).height * .35) return _turn(-1);
        if (x < .3 || x > .7) return _turn(1);
      } else {
        if (x < .3) return _turn(-1);
        if (x > .7) return _turn(1);
      }
    }
    setState(() => _chrome = !_chrome);
  }

  Future<void> _follow(int from, String href, Rect at) async {
    if (RegExp('^(https?|mailto):').hasMatch(href)) {
      if (await confirm(context, title: t('reader.openLink'), body: href, yes: t('common.open'))) await launchUrl(Uri.parse(href), mode: LaunchMode.externalApplication);
      return;
    }
    final d = _doc!;
    final to = d.book.resolve(d.book.sections[from].id, href);
    if (to == null) return;
    final (s, anchor) = to;
    final doc = await d.doc(s);
    final o = anchor == null ? 0 : doc.anchor(anchor) ?? 0;
    final b = doc.blockAt(o);
    final note = anchor != null && b != null && b.text.isNotEmpty && b.text.length < 900 && b.kind == BlockKind.text && (s != from || (o - _o).abs() > 800);
    if (!mounted) return;
    if (note && RegExp(r'^\W*(\d+|[*†‡]|[ivx]+)\W').hasMatch('${b.text} ')) {
      return openFootnote(context, at, b.text, () => _leap(s, o));
    }
    _leap(s, o);
  }

  void _leap(int s, int o) {
    final d = _doc!;
    _goTo(s, o);
    showNote(d.chapters.isEmpty ? t('reader.wentToNote') : t('reader.wentTo', {'chapter': chapterName(d.chapters[d.chapterAt(s, o)].title, 0)}), action: t('common.back'), onAction: _return);
  }

  void _return() {
    if (_back.isEmpty) return;
    final (s, o) = _back.removeLast();
    _goTo(s, o, remember: false);
  }

  void _copy() => Clipboard.setData(ClipboardData(text: _words(_sel!)));

  /// The box round the picked words, for what opens beside them.
  Rect? get _around {
    final b = _sel == null ? const <Rect>[] : _pieces.boxes(_sel!);
    return b.isEmpty ? null : b.reduce((a, b) => a.expandToInclude(b));
  }

  /// Opens something about the picked words, and puts their bar away meanwhile.
  Future<void> _ask(Future<void> Function() open) async {
    setState(() => _asking = true);
    await open();
    if (mounted) setState(() => _asking = false);
  }

  /// The voice waits while the reader says how a word sounds, and then says the sentence again.
  Future<void> _teach() async {
    final n = app.narrator, r = _sel!, played = n.playing;
    unawaited(n.pause());
    var did = false;
    await _ask(() async => did = await sayLikeThis(context, _words(r), book: item));
    if (!mounted) return;
    setState(_unselect);
    if (did && r.section == n.section) {
      final here = n.sentence;
      unawaited(n.jump(r.section, here != null && r.from >= here.start && r.from < here.end ? here.start : here?.from ?? r.from, start: played));
    } else if (played) {
      unawaited(n.play());
    }
  }

  Future<void> _contents({bool search = false}) async {
    final go = await openContents(context, _doc!, item, s: _s, o: _o, search: search);
    if (go == null || !mounted) return;
    if (_found != null) _lose();
    if (go is Found<Run>) {
      _back.add((_s, _o));
      _found = go;
      return _toFound(go.at);
    }
    if (go is! Run) return;
    if (_aloud) {
      // The page is there at once, the voice a moment later.
      _goTo(go.section, go.from);
      setState(() => _away = false);
      return app.narrator.jump(go.section, go.from);
    }
    _goTo(go.section, go.from);
    if (go.to > go.from) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _flash(go));
    }
  }

  void _listen() {
    final audio = lib.audioOf(item);
    if (audio != null) {
      final at = Pairing(lib, item, audio).msAt(_s, _o);
      _save();
      Navigator.pop(context);
      openPlayer(app.rootContext, audio, at: at);
      return;
    }
    _narrate();
  }

  @override
  Widget build(BuildContext context) {
    final set = app.settings, c = context.c;
    final ink = PageInk.of(context, set.readerTheme);
    if (_problem != null) {
      return A4Page(bar: TopBar(item.title), children: [const SizedBox(height: 80), Empty(A4Icons.fileText, t('reader.wontOpenTitle'), _problem is LockedFile ? '$_problem' : t('reader.wontOpen'), action: A4Button(t('reader.toLibrary'), () => Navigator.maybePop(context)))]);
    }
    final d = _doc;
    if (d == null) return ColoredBox(color: ink.paper, child: LinesSoon(ink: ink.text, label: t('reader.opening'), size: set.readerSize, margin: set.readerMargin, top: max(MediaQuery.paddingOf(context).top, 24.0) + 24));
    final size = MediaQuery.sizeOf(context), pad = MediaQuery.paddingOf(context);
    final spread = set.readerTwoPage && size.width >= Gap.expanded && size.width > size.height ? 2 : 1;
    final margin = max(_aloud ? max(26.0, set.readerMargin) : set.readerMargin, size.width >= Gap.wide ? 40.0 : 0.0);
    final gutter = margin * 2;
    final column = min(720.0, (size.width - margin * 2 - (spread - 1) * gutter) / spread);
    final paged = set.readerStyle == PageStyle.paged;
    final top = _aloud ? pad.top + 94 : max(pad.top, 24.0) + 20, bottom = pad.bottom + (_aloud ? NarrationBar.height(context) + 16 : 44);
    final look = PageLook(
      family: set.readerFont == 'book' ? 'Literata' : set.readerFont,
      own: set.readerFont == 'book',
      size: MediaQuery.textScalerOf(context).scale(set.readerSize),
      line: _aloud ? max(2.0, set.readerLine) : set.readerLine,
      gap: set.readerGap,
      justify: set.readerJustify,
      text: ink.text,
      link: ink.link,
      quiet: ink.quiet,
    );
    _measure(look, Size(column, size.height - top - bottom), spread, paged);
    _marks
      ..textSize = look.size
      ..paper = ink.paper
      ..selectionColor = c.accent.withValues(alpha: .32);
    final tint = ink.dark ? A4Colors.night : A4Colors.day;
    _marks
      ..band = tint.listenBand
      ..wordBox = tint.listenBox
      ..wordText = tint.onListenBox;
    if (_layouts[_s] == null) WidgetsBinding.instance.addPostFrameCallback((_) => _warm());
    WidgetsBinding.instance.addPostFrameCallback((_) => _warm());

    final chapter = d.chapters.isEmpty ? 0 : d.chapterAt(_s, _o);
    // Pages in front of the first chapter belong to none.
    final front = d.chapters.isNotEmpty && (d.chapters.first.a > _s || d.chapters.first.a == _s && d.chapters.first.b > _o);
    final name = d.chapters.isEmpty || front ? '' : chapterName(d.chapters[chapter].title, chapter);
    final here = _layouts[_s], page = here?.pageOf(_o) ?? 0;
    // Pages to the end of the chapter, when it ends in this part of the file.
    final (es, eo) = d.chapters.isEmpty ? (_s + 1, 0) : front ? (d.chapters.first.a, d.chapters.first.b) : d.endOf(chapter);
    final left = here == null ? null : es == _s ? here.pageOf(max(0, eo - 1)) - page : es == _s + 1 && eo == 0 ? here.pages.length - 1 - page : null;
    final progress = _atEnd(d) ? 1.0 : d.progress(_s, _o);
    final slide = _slide ?? (progress * 1000).round();
    final audio = lib.audioOf(item);

    Widget piece(int s, int p) {
      final l = _layouts[s];
      if (l == null || p < 0 || p >= l.pages.length) return const SizedBox();
      return Piece(key: ValueKey((s, p, _round)), section: s, layout: l, slices: l.pages[p].slices, marks: _marks, pieces: _pieces, look: look, over: _aloud ? _guide : null);
    }

    Widget? sheet(int distance) {
      final spot = _spot(distance);
      if (spot == null) return null;
      final (s, p) = spot;
      return ColoredBox(
        color: ink.paper,
        child: Padding(
          padding: EdgeInsets.only(top: top, bottom: bottom),
          child: p < 0
              ? const SizedBox.expand()
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var n = 0; n < spread; n++) ...[if (n > 0) SizedBox(width: gutter), SizedBox(width: column, height: _page.height, child: piece(s, p + n))],
                  ],
                ),
        ),
      );
    }

    final body = paged
        ? Pager(
            controller: _pager,
            page: sheet,
            onTurn: _turned,
            still: MediaQuery.disableAnimationsOf(context),
            swipe: _sel == null,
            onEdge: (dir) {
              if (dir > 0) _finished();
            },
          )
        : NotificationListener<UserScrollNotification>(
            onNotification: (n) {
              if (_chrome && n.direction != ScrollDirection.idle) setState(() => _chrome = false);
              return false;
            },
            child: _ScrollPages(
            key: _scroll,
            doc: d,
            round: _round,
            start: (_s, _o),
            width: column,
            top: top,
            bottom: bottom,
            lay: _lay,
            ready: (s) => _layouts[s],
            piece: (s, l, slices, h) => Piece(section: s, layout: l, slices: slices, marks: _marks, pieces: _pieces, look: look, height: h, over: _aloud ? _guide : null),
            onMove: (s, o) {
              _s = s;
              _o = o;
              _touch();
              setState(() {});
              _save(quiet: true);
            },
            ),
          );

    final whole = AnnotatedRegion<SystemUiOverlayStyle>(
      value: ink.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: ColoredBox(
        color: ink.paper,
        child: Stack(
          children: [
            Positioned.fill(
              child: _Touch(
                onTap: _tap,
                onHold: (at, {required bool start}) {
                  final hit = _pieces.at(at);
                  if (hit == null) return;
                  final (piece, local) = hit;
                  if (start) {
                    if (!piece.onText(local)) return;
                    Haptic.tick();
                    setState(() => _select(piece.wordAt(local)));
                    _anchorRun = _sel;
                  } else if (_anchorRun case final a? when a.section == piece.widget.section) {
                    final w = piece.wordAt(local);
                    final r = Run(a.section, min(a.from, w.from), max(a.to, w.to));
                    if (r != _sel) Haptic.tick();
                    setState(() => _select(r));
                  }
                },
                onDrag: (at, {required bool start}) {
                  final hit = _pieces.at(at);
                  if (hit == null) return;
                  final (piece, local) = hit;
                  final o = piece.offsetAt(local);
                  if (start) {
                    _dragFrom = Run(piece.widget.section, o, o);
                    _dragWord = piece.wordAt(local);
                  } else if (_dragFrom case final a? when a.section == piece.widget.section) {
                    // Whole words, like on every other page.
                    final w = piece.wordAt(local), first = _dragWord;
                    setState(() => _select(first == null || a.from == o ? null : Run(a.section, min(first.from, w.from), max(first.to, w.to))));
                  }
                },
                onDouble: (at) {
                  final hit = _pieces.at(at);
                  if (hit == null || !hit.$1.onText(hit.$2)) return;
                  setState(() {
                    _chrome = false;
                    _select(hit.$1.wordAt(hit.$2));
                  });
                },
                onWheel: paged ? (dy) => _turn(dy > 0 ? 1 : -1) : null,
                child: body,
              ),
            ),
            if (!_aloud)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: bottom,
                child: IgnorePointer(
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 150),
                    opacity: _chrome || _long || _found != null && MediaQuery.sizeOf(context).width < Gap.wide ? 0 : 1,
                    child: ColoredBox(
                      color: paged ? const Color(0x00000000) : ink.paper,
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(max(margin, 16), 12, max(margin, 16), 0),
                        child: Center(
                          heightFactor: 1,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(maxWidth: column * spread + gutter * (spread - 1)),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Text(
                                    name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: T.bodyS.copyWith(color: ink.quiet),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Text(
                                  paged && left != null && !front
                                      ? '${left <= 0 ? t('reader.lastPage') : t('reader.pagesLeft', {'n': left})} · ${percent(progress)}'
                                      : percent(progress),
                                  style: T.bodyS.copyWith(color: ink.quiet),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (!paged && !_aloud)
              Positioned(
                left: 0,
                right: 0,
                bottom: bottom,
                height: look.size * 1.4,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [ink.paper.withValues(alpha: 0), ink.paper])),
                  ),
                ),
              ),
            if (_aloud) ..._aloudBars(context, ink, name),
            if (_bookmark != null && !_aloud)
              Positioned(
                right: 20,
                top: pad.top,
                child: IgnorePointer(child: A4Icon(A4Icons.bookmark, color: c.accent, size: 20, filled: true)),
              ),
            if (!_aloud)
              ReaderChrome(
                show: _chrome,
                title: item.title,
                sub: name,
                actions: [IconBtn(A4Icons.search, t('reader.findWords'), () => _contents(search: true))],
                marked: _bookmark != null,
                onMark: _toggleBookmark,
                value: slide,
                count: 1001,
                left: percent(slide / 1000),
                right: '100%',
                place: t('reader.placeInBook'),
                say: (v) => percent(v / 1000),
                onSlide: (v) => setState(() => _slide = v),
                onSlideEnd: (v) {
                  final (s, o) = d.at(v / 1000);
                  _slide = null;
                  _goTo(s, o);
                },
                onPrevious: () {
                  if (d.chapters.isEmpty) return;
                  final on = d.chapters[chapter];
                  final to = on.a == _s && on.b >= _o - 1 ? max(0, chapter - 1) : chapter;
                  _goTo(d.chapters[to].a, d.chapters[to].b);
                },
                onNext: chapter + 1 < d.chapters.length ? () => _goTo(d.chapters[chapter + 1].a, d.chapters[chapter + 1].b) : null,
                tools: [
                  Tool(A4Icons.list, t('reader.contents'), _contents),
                  Tool(A4Icons.type, t('reader.text'), () => openSheet<void>(context, (_) => const _LookSheet(), tall: true), tip: t('look.title')),
                  Tool(A4Icons.headphones, t('reader.listen'), _listen, color: c.listenText, tip: audio != null ? t('reader.listenFromHere') : t('reader.readAloud')),
                  Tool(A4Icons.highlighter, t('reader.saved'), _openMarks, tip: t('reader.savedTip')),
                  if (canFullScreen)
                    Tool(A4Icons.maximize, t('reader.fullScreen'), () {
                      toggleFullScreen();
                      setState(() => _chrome = false);
                    }),
                ],
              ),
            if (_found case final f? when !_chrome && !_aloud)
              Positioned(
                left: 0,
                right: 0,
                bottom: pad.bottom + 1,
                child: Center(child: FoundBar(f, onStep: (by) => _toFound(f.at + by), onDone: _lose)),
              ),
            if (_long && !_chrome && !_aloud && _found == null && _spot(-1) != null)
              Positioned(
                left: 0,
                right: 0,
                bottom: pad.bottom + 4,
                child: Center(
                  child: WhereWereWe(
                    onBack: () {
                      setState(() => _long = false);
                      _turn(-1);
                    },
                    onDone: () => setState(() => _long = false),
                  ),
                ),
              ),
            if (_sel != null && !_asking) _selection(context),
          ],
        ),
      ),
    );
    return ValueListenableBuilder(valueListenable: narrationHigh, builder: (context, high, child) => Dusk(app.narrator, floor: _aloud ? high + pad.bottom : 0, child: child!), child: whole);
  }

  void _openMarks() => openSheet<void>(
    context,
    (_) => MarksSheet(
      item,
      onGo: (s) {
        final p = s.place;
        if (p['s'] == null) return;
        _goTo(p['s'] as int, p['o'] as int);
        if (p['e'] != null) _flash(Run(p['s'] as int, p['o'] as int, p['e'] as int));
      },
    ),
    tall: true,
  );

  /// While a book is read out its title stays on top and the voice at the bottom.
  List<Widget> _aloudBars(BuildContext context, PageInk ink, String name) {
    final c = ink.dark == context.c.dark ? context.c : (ink.dark ? A4Colors.night : A4Colors.day), pad = MediaQuery.paddingOf(context);
    return [
      Positioned(
        left: 0,
        right: 0,
        top: 0,
        child: A4Theme(
          colors: c,
          child: Container(
            color: ink.paper,
            padding: EdgeInsets.only(top: pad.top),
            child: Builder(
              builder: (context) => TopBar(
                item.title,
                sub: name,
                actions: [
                  Builder(
                    builder: (context) => IconBtn(
                      A4Icons.ellipsisVertical,
                      t('common.moreOptions'),
                      () => openMenu(context, [
                        MenuItem(t('reader.contents'), A4Icons.list, _contents),
                        MenuItem(t('reader.findWords'), A4Icons.search, () => _contents(search: true)),
                        MenuItem(t('look.title'), A4Icons.type, () => openSheet<void>(this.context, (_) => const _LookSheet(), tall: true)),
                        MenuItem(t('common.readingBuddy'), A4Icons.sparkles, () => openBuddies(this.context)),
                        MenuItem(t('marks.title'), A4Icons.highlighter, _openMarks),
                        MenuItem(t('reader.stopAloud'), A4Icons.x, _hush),
                      ], place: Place.readerMenu),
                      color: c.text2,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: NarrationBar(
          marked: _bookmark != null,
          onMark: _toggleBookmark,
          onStop: _hush,
          above: !_away && _found == null
              ? null
              : FloatingBars(
                  over: ink.paper,
                  children: [
                    if (_found case final f?)
                      FoundBar(f, onStep: (by) => _toFound(f.at + by), onDone: _lose, onListen: _away ? _here : null)
                    else
                      VoiceAway(onBack: () => setState(() => _away = false), onHere: _here),
                  ],
                ),
        ),
      ),
    ];
  }

  Run? _anchorRun, _dragFrom, _dragWord;
  int _pin = 0;

  void _finished() {
    if (!_atEnd(_doc!)) return;
    _save();
    showNote(t('reader.finished', {'title': item.title}), action: t('common.close'), onAction: () => Navigator.maybePop(context));
  }

  Widget _selection(BuildContext context) {
    final r = _sel!;
    return SelectionBar(
      floor: _aloud ? narrationHigh.value + MediaQuery.paddingOf(context).bottom : 0,
      boxes: () => _pieces.boxes(r),
      open: _open,
      onGrab: ({required bool end}) => _pin = end ? _sel!.from : _sel!.to,
      onHandle: (at) {
        final hit = _pieces.at(at);
        if (hit == null || hit.$1.widget.section != r.section) return;
        final o = hit.$1.offsetAt(hit.$2);
        if (o != _pin) setState(() => _select(Run(r.section, min(o, _pin), max(o, _pin))));
      },
      onColor: (color) {
        final o = _open;
        if (o != null) {
          o
            ..color = color
            ..updatedAt = clock();
          lib.putSaved(o);
        } else {
          _keep(color);
        }
        setState(_unselect);
      },
      onNote: () async {
        final o = _open;
        final note = await writeNote(context, text: o?.note ?? '', quote: _words(r), color: o?.color ?? 0);
        if (note == null) return;
        if (o != null) {
          o
            ..note = note
            ..updatedAt = clock();
          lib.putSaved(o);
        } else {
          _keep(0, note: note);
        }
        setState(_unselect);
      },
      onCopy: _copy,
      onCopied: () => mounted ? setState(_unselect) : null,
      onSay: _aloud && _open == null && r.to - r.from < 60 ? _teach : null,
      onLook: () => _ask(() => lookUpWord(context, _words(r), item.language, from: _around)),
      onTranslate: () => translate(_words(r)),
      onDelete: _open == null
          ? null
          : () {
              lib.dropSaved(_open!);
              setState(_unselect);
            },
    );
  }
}

class _LookSheet extends StatelessWidget {
  const _LookSheet();
  @override
  Widget build(BuildContext context) => ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [SheetTitle(t('look.title')), const LookControls()]);
}

/// Taps, holds and mouse drags over a page. Swipes stay with the pager.
class _Touch extends StatelessWidget {
  const _Touch({required this.child, required this.onTap, required this.onHold, required this.onDrag, required this.onDouble, this.onWheel});
  final Widget child;
  final ValueChanged<Offset> onTap, onDouble;
  final void Function(Offset at, {required bool start}) onHold, onDrag;
  final ValueChanged<double>? onWheel;

  @override
  Widget build(BuildContext context) => Listener(
    onPointerSignal: onWheel == null
        ? null
        : (e) {
            if (e is PointerScrollEvent) GestureBinding.instance.pointerSignalResolver.register(e, (_) => _wheel(e.scrollDelta.dy));
          },
    child: RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      gestures: {
        TapGestureRecognizer: GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
          TapGestureRecognizer.new,
          (r) => r.onTapUp = (d) {
            final now = DateTime.now();
            final at = d.globalPosition;
            if (d.kind != PointerDeviceKind.mouse) return onTap(at);
            _later?.cancel();
            if (now.difference(_tapped).inMilliseconds < 350 && (at - _spot).distance < 8) return onDouble(at);
            _tapped = now;
            _spot = at;
            _later = Timer(const Duration(milliseconds: 260), () => onTap(at));
          },
        ),
        LongPressGestureRecognizer: GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
          LongPressGestureRecognizer.new,
          (r) => r
            ..onLongPressStart = ((d) => onHold(d.globalPosition, start: true))
            ..onLongPressMoveUpdate = ((d) => onHold(d.globalPosition, start: false)),
        ),
        PanGestureRecognizer: GestureRecognizerFactoryWithHandlers<PanGestureRecognizer>(
          () => PanGestureRecognizer(supportedDevices: const {PointerDeviceKind.mouse}),
          (r) => r
            ..dragStartBehavior = DragStartBehavior.down
            ..onStart = ((d) => onDrag(d.globalPosition, start: true))
            ..onUpdate = ((d) => onDrag(d.globalPosition, start: false)),
        ),
      },
      child: child,
    ),
  );

  static DateTime _last = DateTime(0), _tapped = DateTime(0);
  static Offset _spot = Offset.zero;
  static Timer? _later;
  void _wheel(double dy) {
    final now = DateTime.now();
    if (dy.abs() < 4 || now.difference(_last).inMilliseconds < 180) return;
    _last = now;
    onWheel!(dy);
  }
}

/// The whole book as one long page.
class _ScrollPages extends StatefulWidget {
  const _ScrollPages({
    super.key,
    required this.doc,
    required this.round,
    required this.start,
    required this.width,
    required this.top,
    required this.bottom,
    required this.lay,
    required this.ready,
    required this.piece,
    required this.onMove,
  });
  final Document doc;
  final int round;
  final (int, int) start;
  final double width, top, bottom;
  final Future<SectionLayout> Function(int) lay;
  final SectionLayout? Function(int) ready;
  final Widget Function(int s, SectionLayout l, List<Slice> slices, double height) piece;
  final void Function(int s, int o) onMove;
  @override
  State<_ScrollPages> createState() => _ScrollPagesState();
}

class _Row {
  _Row(this.s, this.layout, this.index, this.top);
  final int s, index;
  final SectionLayout layout;

  /// Distance from the start line: positive going down, negative going up.
  final double top;
  Laid get laid => layout.laid[index];
  double get height => laid.gap + laid.height + (index == layout.laid.length - 1 ? 72 : 0);
}

class _ScrollPagesState extends State<_ScrollPages> {
  final _center = GlobalKey();
  ScrollController _c = ScrollController();
  final _down = <_Row>[], _up = <_Row>[];
  int _first = 0, _last = -1;
  bool _busy = false;
  int _round = -1;

  bool get atEnd => _c.hasClients && _last >= widget.doc.sections - 1 && _c.position.pixels >= _c.position.maxScrollExtent - 40;

  @override
  void initState() {
    super.initState();
    _begin(widget.start.$1, widget.start.$2);
  }

  @override
  void didUpdateWidget(_ScrollPages old) {
    super.didUpdateWidget(old);
    if (_round != widget.round) _begin(widget.start.$1, widget.start.$2);
  }

  void jump(int s, int o) => _begin(s, o);

  double? _yOf(int s, int o) {
    for (final r in _down.followedBy(_up)) {
      final b = r.laid.block;
      if (r.s != s || o < b.start || o > b.end) continue;
      return r.top + r.laid.gap + (r.laid.lines.isEmpty ? 0 : r.laid.lines[r.laid.lineAt(o - b.start)].top);
    }
    return null;
  }

  bool shows(int s, int o) {
    final y = _yOf(s, o);
    if (y == null || !_c.hasClients) return false;
    final d = y - _c.position.pixels, room = _c.position.viewportDimension - widget.top - widget.bottom;
    return d >= -4 && d < room * .8;
  }

  void reveal(int s, int o) {
    final y = _yOf(s, o);
    if (y == null) {
      jump(s, o);
      return;
    }
    if (_c.position.isScrollingNotifier.value) return;
    unawaited(_c.animateTo(max(_c.position.minScrollExtent, y - _c.position.viewportDimension * .12), duration: const Duration(milliseconds: 420), curve: Curves.easeInOutCubic));
  }

  void page(int dir) {
    final p = _c.position;
    _c.animateTo(
      (p.pixels + dir * (p.viewportDimension - widget.top - widget.bottom - 40)).clamp(p.minScrollExtent, p.maxScrollExtent),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _begin(int s, int o) async {
    _round = widget.round;
    final round = _round;
    final l = await widget.lay(s);
    if (!mounted || round != widget.round) return;
    _down.clear();
    _up.clear();
    _first = s;
    _last = s - 1;
    _addDown(s, l);
    var at = 0.0;
    for (final r in _down) {
      if (r.laid.block.start <= o) {
        at = r.top + r.laid.gap + (r.laid.lines.isEmpty ? 0 : r.laid.lines[r.laid.lineAt(o - r.laid.block.start)].top);
      }
    }
    final old = _c;
    _c = ScrollController(initialScrollOffset: max(0, at))..addListener(_scrolled);
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    unawaited(_more());
  }

  void _addDown(int s, SectionLayout l) {
    var y = _down.isEmpty ? 0.0 : _down.last.top + _down.last.height;
    for (var i = 0; i < l.laid.length; i++) {
      final r = _Row(s, l, i, y);
      _down.add(r);
      y += r.height;
    }
    _last = s;
  }

  void _addUp(int s, SectionLayout l) {
    var y = _up.isEmpty ? 0.0 : _up.last.top;
    for (var i = l.laid.length - 1; i >= 0; i--) {
      final h = _Row(s, l, i, 0).height;
      y -= h;
      _up.add(_Row(s, l, i, y));
    }
    _first = s;
  }

  Future<void> _more() async {
    if (_busy) return;
    _busy = true;
    final round = _round;
    try {
      while (mounted && round == widget.round) {
        final at = _c.hasClients ? _c.position.pixels : 0.0;
        final low = _down.isEmpty ? 0.0 : _down.last.top + _down.last.height, high = _up.isEmpty ? 0.0 : _up.last.top;
        if (_last + 1 < widget.doc.sections && low - at < 3000) {
          final l = await widget.lay(_last + 1);
          if (!mounted || round != widget.round) return;
          setState(() => _addDown(_last + 1, l));
        } else if (_first > 0 && at - high < 2000) {
          final l = await widget.lay(_first - 1);
          if (!mounted || round != widget.round) return;
          setState(() => _addUp(_first - 1, l));
        } else {
          return;
        }
      }
    } finally {
      _busy = false;
    }
  }

  Timer? _settle;
  void _scrolled() {
    unawaited(_more());
    _settle ??= Timer(const Duration(milliseconds: 180), () {
      _settle = null;
      if (!mounted || !_c.hasClients) return;
      final y = _c.position.pixels;
      final list = y >= 0 ? _down : _up;
      for (final r in list) {
        final top = r.top + r.laid.gap;
        if (y < r.top + r.height && y >= r.top - .5) {
          var o = r.laid.block.start;
          for (final l in r.laid.lines) {
            if (top + l.top + l.height * .5 >= y) {
              o += l.start;
              break;
            }
          }
          widget.onMove(r.s, o);
          return;
        }
      }
    });
  }

  @override
  void dispose() {
    _settle?.cancel();
    _c.dispose();
    super.dispose();
  }

  Widget _build(_Row r) => Center(
    child: SizedBox(
      width: widget.width,
      height: r.height,
      child: Padding(
        padding: EdgeInsets.only(top: r.laid.gap),
        child: widget.piece(r.s, r.layout, [Slice(r.index, 0, max(0, r.laid.lines.length - 1), 0)], r.laid.height),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => CustomScrollView(
    key: ValueKey(_c),
    controller: _c,
    center: _center,
    anchor: widget.top / MediaQuery.sizeOf(context).height,
    slivers: [
      SliverList.builder(itemCount: _up.length, itemBuilder: (_, i) => _build(_up[i])),
      SliverList.builder(key: _center, itemCount: _down.length, itemBuilder: (_, i) => _build(_down[i])),
      SliverToBoxAdapter(child: SizedBox(height: widget.bottom + 40)),
    ],
  );
}

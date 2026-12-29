import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';

import '../audio/packs.dart';
import '../audio/player.dart';
import '../audio/read_along.dart';
import '../buddy/buddy.dart';
import '../data/fmt.dart' as f;
import '../data/fmt.dart' show percent, span, timer;
import '../data/lang.dart';
import '../data/library.dart';
import '../data/models.dart';
import '../motion/data.dart';
import '../motion/fx.dart' show FxRole;
import '../motion/haptics.dart';
import '../motion/style.dart' show Motion;
import '../reader/document.dart';
import '../theme/icon.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'book_stats_screen.dart';
import 'buddies.dart';
import 'covers.dart';
import 'dusk.dart';
import 'fall.dart';
import 'guide.dart';
import 'item_actions.dart';
import 'keys_card.dart';
import 'listening_settings.dart' show openBuddies;
import 'lyrics_view.dart';
import 'marks_sheet.dart';
import 'matching.dart';
import 'open.dart';
import 'pack_sheet.dart';
import 'reader_chrome.dart' show askNumber;
import 'shell.dart';
import 'soon.dart';
import 'widgets.dart';
import 'work_strip.dart';

class PlayerScreen extends StatefulWidget {
  const PlayerScreen({super.key, this.along = false});
  final bool along;
  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

_PlayerScreenState? _open;

/// Whether the words of [audio] are on the screen.
bool alongShows(Item audio) => _open != null && _open!._along && _open!.p.item?.id == audio.id;

class _PlayerScreenState extends State<PlayerScreen> {
  Player get p => app.player;
  late bool _along = widget.along;
  Document? _doc;
  Lyrics? _lyrics;
  int _of = -1, _job = 0;
  String? _book;
  bool _loading = false, _plain = false;
  HSLColor? _hue;
  Object? _seenState;

  // Smooth time between the engine's reports.
  final _clock = Stopwatch()..start();
  int _seen = 0, _seenAt = 0;
  int _now() {
    if (p.ms != _seen) {
      _seen = p.ms;
      _seenAt = _clock.elapsedMilliseconds;
    }
    if (!p.playing) return p.ms;
    return min(p.total, _seen + min(600, ((_clock.elapsedMilliseconds - _seenAt) * p.speed).round()));
  }

  @override
  void initState() {
    super.initState();
    _open = this;
    p.addListener(_follow);
    app.lib.addListener(_follow);
    app.matcher.addListener(_pointed);
    app.packs.addListener(_packed);
    HardwareKeyboard.instance.addHandler(_key);
    WidgetsBinding.instance.addPostFrameCallback((_) => _follow());
  }

  @override
  void dispose() {
    _job++;
    if (_open == this) _open = null;
    p.removeListener(_follow);
    app.lib.removeListener(_follow);
    app.matcher.removeListener(_pointed);
    app.packs.removeListener(_packed);
    HardwareKeyboard.instance.removeHandler(_key);
    unawaited(_doc?.close());
    super.dispose();
  }

  /// Goes on with the words once the download that they wait for is in.
  late bool _ears = app.packs.ready(Pack.ears);
  void _packed() {
    final had = _ears;
    _ears = app.packs.ready(Pack.ears);
    if (_ears && !had && _along && p.item != null) _load();
  }

  void _pointed() {
    if (_plain && !_loading && p.item != null && _of == p.chapterIndex && !app.matcher.plain(p.item!, _of)) _load();
  }

  void _follow() {
    if (!mounted) return;
    if (p.item == null) {
      Navigator.maybePop(context);
      return;
    }
    if (_book != '${p.item!.id}|${p.item!.pair}') {
      _book = '${p.item!.id}|${p.item!.pair}';
      _of = -1;
      _lyrics = null;
      unawaited(_doc?.close());
      _doc = null;
      final book = _book;
      unawaited(coverColor(app.lib.titleOf(p.item!)).then((h) => mounted && _book == book ? setState(() => _hue = h) : null));
    }
    if (_along && _of != p.chapterIndex) _load();
    // Where the voice is changes all the time, and is drawn by the parts that
    // show it. The whole page only follows what changes now and then.
    final state = (p.item, p.chapterIndex, p.playing, p.speed, p.sleepLabel, p.problem, p.pairing, p.total);
    if (state != _seenState) setState(() => _seenState = state);
  }

  Future<void> _load() async {
    final job = ++_job, n = _of = p.chapterIndex, audio = p.item!, pair = p.pairing;
    setState(() => _loading = true);
    Lyrics? l;
    try {
      if (pair != null) {
        _doc ??= await Document.open(app.lib, pair.text);
        l = await lyricsFromEbook(pair, _doc!, n);
      }
      if (l == null && app.matcher.plain(audio, n)) await app.matcher.polish(audio, n);
      l ??= lyricsFromSpeech(app.lib, audio, n);
    } on Object catch (e) {
      debugPrint('lyrics: $e');
    }
    if (!mounted || job != _job) return;
    setState(() {
      _lyrics = l;
      _loading = false;
      _plain = l != null && !l.fromEbook && app.matcher.plain(audio, n);
    });
    if (pair != null || app.matcher.wants(audio)) unawaited(app.matcher.ask(audio, pair, n).then((did) => did && mounted && _of == n ? _load() : null));
  }

  bool _key(KeyEvent e) {
    if (e is KeyUpEvent || !mounted || !(ModalRoute.of(context)?.isCurrent ?? false)) return false;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.space) {
      p.toggle();
    } else if (k == LogicalKeyboardKey.arrowLeft) {
      p.back();
    } else if (k == LogicalKeyboardKey.arrowRight) {
      p.forward();
    } else if (k == LogicalKeyboardKey.arrowUp) {
      p.setSpeed(p.speed + .1);
    } else if (k == LogicalKeyboardKey.arrowDown) {
      p.setSpeed(p.speed - .1);
    } else if (k == LogicalKeyboardKey.pageUp || k == LogicalKeyboardKey.pageDown) {
      k == LogicalKeyboardKey.pageDown ? p.nextChapter() : p.previousChapter();
    } else if (k == LogicalKeyboardKey.keyB) {
      _bookmark();
    } else if (k == LogicalKeyboardKey.keyR) {
      _toggleAlong();
    } else if (e.character == '?') {
      openKeys(context, [
        ([t('keys.space')], t('about.keys.playDoes')),
        (['←'], t('player.skipBack', {'n': app.settings.skipBack})),
        (['→'], t('player.skipForward', {'n': app.settings.skipForward})),
        (['↑', '↓'], t('keys.speed')),
        ([t('keys.pageUp'), t('keys.pageDown')], t('keys.chapters')),
        (['B'], t('player.markMoment')),
        (['R'], t('lyrics.readAlong')),
        ([t('about.keys.esc')], t('player.close')),
      ]);
    } else if (k == LogicalKeyboardKey.escape) {
      Navigator.maybePop(context);
    } else {
      return false;
    }
    return true;
  }

  Future<void> _toggleAlong() async {
    if (_along) return setState(() => _along = false);
    if (p.pairing == null && !app.matcher.has(p.item!) && !app.matcher.wants(p.item!)) {
      final pick = await openSheet<String>(context, (_) => _NeedsText(p.item!));
      if (pick == null || !mounted) return;
      if (pick == 'link') {
        if (!await linkOther(context, p.item!) || !mounted) return;
        p.reloadPairing();
      } else if (!await startTranscribing(context, p.item!)) {
        return;
      }
      if (!mounted) return;
    }
    setState(() => _along = true);
    _of = -1;
    _follow();
  }

  Future<void> _bookmark() async {
    final a = p.item!, at = p.ms, ch = p.chapterIndex;
    if (app.lib.savedIn(a).any((s) => s.kind == MarkKind.bookmark && ((s.place['ms'] as int? ?? -9999) - at).abs() < 1500)) return showNote(t('player.markedAlready'));
    final s = Saved(
        id: newId(), item: a.id, kind: MarkKind.bookmark, place: {'ms': at}, at: at / max(1, a.durationMs), text: chapterName(p.chapters[ch].title, ch), createdAt: clock());
    app.lib.putSaved(s);
    showNote(t('player.marked', {'time': timer(at)}), action: t('marks.addNote'), onAction: () async {
      final note = await writeNote(app.rootContext, quote: '${s.text} · ${timer(at)}', listen: true);
      if (note == null || note.isEmpty) return;
      s.note = note;
      app.lib.putSaved(s);
    });
  }

  void _more(BuildContext context) => openMenu(context, [
        MenuItem(t('player.sound'), A4Icons.gauge, () => openSheet<void>(this.context, (_) => const SoundSheet())),
        MenuItem(t('common.readingBuddy'), A4Icons.sparkles, () => openBuddies(this.context)),
        MenuItem(t('player.markMoment'), A4Icons.bookmark, _bookmark),
        if (p.text != null) MenuItem(t('player.readFromHere'), A4Icons.bookOpen, _read),
        MenuItem(t('player.bookPage'), A4Icons.info, () {
          final i = p.item!;
          Navigator.pop(this.context);
          goToItem(i);
        }),
        MenuItem(t('player.bookStats'), A4Icons.chartLine, () {
          final i = app.lib.titleOf(p.item!);
          Navigator.pop(this.context);
          goTo(BookStatsScreen(id: i.id));
        }),
        MenuItem(t('player.stop'), A4Icons.x, () => p.close()),
      ], place: Place.readerMenu);

  void _read() {
    final t = p.text!, pair = p.pairing!;
    final (s, o) = pair.placeAt(p.ms);
    p.pause();
    Navigator.pop(context);
    openBook(app.rootContext, t, place: {'s': s, 'o': o});
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([app.settings, app.matcher]),
        builder: (context, _) {
          final c = context.c, i = p.item;
          if (i == null) return ColoredBox(color: c.canvas);
          final size = MediaQuery.sizeOf(context);
          final wide = size.width >= 900;
          return Dusk(
            p,
            child: Fall(
              _back(0),
              _back(1),
              child: SafeArea(child: wide ? _wide(context, i) : (_along ? _alongView(context, i) : _cover(context, i, size))),
            ),
          );
        },
      );

  Widget _left(A4Colors c) => ListenableBuilder(
        listenable: p,
        builder: (context, _) => Text(t('player.bookLeft', {'percent': percent(p.progress), 'time': span(p.leftMs ~/ 1000)}), textAlign: TextAlign.center, style: T.labelM.copyWith(color: c.text3)),
      );
  Widget _close(BuildContext context) => IconBtn(A4Icons.chevronDown, t('player.close'), () => Navigator.maybePop(context), color: context.c.text);
  Widget _dots() => Builder(builder: (context) => IconBtn(A4Icons.ellipsisVertical, t('common.moreOptions'), () => _more(context), color: context.c.text));

  String _sub(Item i) => '${i.author.isEmpty ? '' : '${i.author} · '}${t('common.chapterOf', {'n': p.chapterIndex + 1, 'count': p.chapters.length})}';

  Widget _cover(BuildContext context, Item i, Size size) {
    final c = context.c, book = app.lib.titleOf(i);
    return Column(children: [
      SizedBox(
        height: 56,
        child: Row(children: [
          const SizedBox(width: 4),
          _close(context),
          Expanded(child: Text(t('player.listening'), textAlign: TextAlign.center, style: T.titleS.copyWith(color: c.text2))),
          _dots(),
          const SizedBox(width: 4),
        ]),
      ),
      Expanded(
        child: LayoutBuilder(builder: (context, box) {
          final linked = p.pairing != null;
          final g = grow(context), room = box.maxHeight - 394 - 130 * (g - 1) - (linked ? 12 : 0) - (book.title.length * g > 26 ? 32 * g : 0);
          final cover = min(room / 1.5, min(size.width * .72, 300.0));
          return SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const SizedBox(height: 12),
                if (cover > 60) ...[Center(child: _Raised(Cover(book, width: cover, radius: 10.5))), const SizedBox(height: 24)],
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(book.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: T.headline.copyWith(color: c.text)),
                    const SizedBox(height: 4),
                    Text(_sub(i), maxLines: 1, overflow: TextOverflow.ellipsis, style: T.bodyM.copyWith(color: c.text2)),
                    if (linked)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Row(children: [
                          A4Icon2(A4Icons.link, c.accent, size: 16),
                          const SizedBox(width: 6),
                          Expanded(child: Text(t('player.linked', {'format': p.text!.badge}), maxLines: 1, overflow: TextOverflow.ellipsis, style: T.labelM.copyWith(color: c.accent))),
                        ]),
                      ),
                    if (p.problem != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(p.problem!, style: T.bodyS.copyWith(color: c.error))),
                    BookWork(i, pad: const EdgeInsets.only(top: 12)),
                  ]),
                ),
                SizedBox(height: linked ? 0 : 20),
                Scrubber(p, back: _back(.66)),
                const SizedBox(height: 10),
                _left(c),
                const SizedBox(height: 18),
                Padding(padding: const EdgeInsets.symmetric(horizontal: 28), child: Controls(p, big: 76)),
                const SizedBox(height: 24),
              ]),
            ),
          );
        }),
      ),
      _tools(context, i),
    ]);
  }

  Widget _tools(BuildContext context, Item i) {
    final c = context.c;
    Widget tool(IconPaths icon, String label, VoidCallback go) => Expanded(
          child: Center(
            child: Tap(
              radius: 12,
              onTap: go,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  A4Icon2(icon, c.text2, size: 22),
                  const SizedBox(height: 4),
                  FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1, style: T.labelM.copyWith(color: c.text2))),
                ]),
              ),
            ),
          ),
        );
    return SizedBox(
      height: 60 + 16 * grow(context),
      child: Row(children: [
        const SizedBox(width: 12),
        tool(A4Icons.list, t('player.chapters'), () => openSheet<void>(context, (_) => ChaptersSheet(p), tall: true)),
        Tap(
          radius: 20,
          onTap: _toggleAlong,
          label: _along ? t('lyrics.close') : t('lyrics.readAlong'),
          selected: _along,
          child: Ink(
            height: 40,
            padding: const EdgeInsets.only(left: 14, right: 16),
            decoration: BoxDecoration(color: _along ? c.listen : c.listenBox, borderRadius: BorderRadius.circular(20)),
            child: Row(children: [
              A4Icon2(A4Icons.bookOpenText, _along ? A4Colors.night.inverse : c.onListenBox, size: 20),
              const SizedBox(width: 8),
              Text(t('lyrics.readAlong'), style: T.labelL.copyWith(color: _along ? A4Colors.night.inverse : c.onListenBox)),
            ]),
          ),
        ),
        tool(A4Icons.bookmark, t('marks.bookmarks'), () => openSheet<void>(
              context,
              (context) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: ListenableBuilder(
                    listenable: p,
                    builder: (context, _) => A4Button(t('player.mark', {'time': timer(p.ms)}), () {
                      Navigator.pop(context);
                      _bookmark();
                    }, icon: A4Icons.plus, look: Look.listenTonal, expand: true),
                  ),
                ),
                const SizedBox(height: 12),
                Flexible(child: MarksSheet(i, only: MarkKind.bookmark, onGo: (s) => p.seek(s.place['ms'] as int? ?? -9999))),
              ]),
              tall: true,
            )),
        const SizedBox(width: 12),
      ]),
    );
  }

  /// Where the words come from, or what is done about them now.
  Widget _source(BuildContext context, Item i) => ListenableBuilder(
        listenable: app.packs,
        builder: (context, _) {
          final c = context.c, l = _lyrics;
          if (runningFor(i) != null) return BookWork(i);
          if (l == null) return const SizedBox(width: double.infinity);
          Widget link(String text, Color color, VoidCallback go) => Tap(radius: 8, onTap: go, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10), child: Text(text, style: T.labelM.copyWith(color: color))));
          return Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Row(mainAxisSize: MainAxisSize.min, children: [
              A4Icon2(l.fromEbook ? A4Icons.link : A4Icons.audioLines, l.fromEbook ? c.accent : c.listenText, size: 16),
              const SizedBox(width: 8),
              Flexible(child: Text(!l.fromEbook ? t('lyrics.fromAudio') : p.text == null ? t(l.exact ? 'lyrics.fromEbook' : 'lyrics.fromEbookGuessed') : t(l.exact ? 'lyrics.fromFile' : 'lyrics.fromFileGuessed', {'format': p.text!.badge}), style: T.bodyS.copyWith(color: c.text2))),
            ]),
            if (!l.fromEbook && _plain)
              link(t('lyrics.punctuate'), c.listenText, () async {
                if (await needPack(context, Pack.points, title: t('lyrics.punctuate'), body: t('lyrics.punctuateSub'))) await _load();
              }),
            if (l.fromEbook && !l.exact) link(t('lyrics.match'), c.accent, () => startMatching(context, i)),
          ]);
        },
      );

  Color _back(double at) => backAt(_hue, context.c, at);

  Widget _words(BuildContext context, Item i) {
    final l = _lyrics;
    if (l != null) return LyricsView(lyrics: l, ms: _now, running: () => p.playing, onSeek: p.seek, back: _back);
    if (_loading) return LinesSoon(ink: context.c.text, label: t('lyrics.coming'), size: 30, margin: 24, top: 90);
    final m = app.matcher, n = p.chapterIndex;
    void write() {
      i.extra['hear'] = true;
      app.lib.store.putItem(i);
      m.wish(i, n);
      if (app.packs.ready(Pack.ears)) return unawaited(_load());
      unawaited(getPack(Pack.ears));
      unawaited(getPack(Pack.points));
    }

    if (p.pairing == null && !app.packs.ready(Pack.ears)) {
      return ListenableBuilder(
        listenable: app.packs,
        builder: (context, _) {
          final error = app.packs.error(Pack.ears), all = [for (final k in [Pack.ears, Pack.points]) if (!app.packs.ready(k)) app.packs.offer(k).bytes - app.packs.kept(k)].fold(0, (a, b) => a + b);
          if (app.packs.progress(Pack.ears) case final now?) {
            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Placed(
                      Place.setUp,
                      StepsData([t('setUp.download'), t('setUp.place'), t('setUp.listen')], now.step.index > PackStep.downloading.index ? 1 : 0, role: FxRole.listen),
                      plain: (context, _) => A4Icon(A4Icons.audioLines, size: 36, color: context.c.text3),
                    ),
                    const SizedBox(height: 16),
                    Text(t('lyrics.gettingReady'), textAlign: TextAlign.center, style: T.titleM.copyWith(color: context.c.text)),
                    const SizedBox(height: 6),
                    Text(t('lyrics.gettingReadySub'), textAlign: TextAlign.center, style: T.bodyM.copyWith(color: context.c.text2)),
                  ]),
                ),
              ),
            );
          }
          return Empty(A4Icons.audioLines, t('lyrics.noWords'), error ?? t('lyrics.noWordsSub'), action: A4Button(error == null ? t('lyrics.download', {'size': f.bytes(all)}) : t('common.tryAgain'), write));
        },
      );
    }
    if (m.now(i) case final now? when now.chapter == n) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Placed(
                Place.matching,
                WorkData(now.part <= 0 ? Work.thinking : p.pairing != null ? Work.searching : Work.writing, t('lyrics.working'), part: now.part <= 0 ? null : now.part),
                plain: (context, d) => Column(children: [
                  A4Icon(A4Icons.audioLines, size: 36, color: context.c.text3),
                  const SizedBox(height: 16),
                  Text(d.label, textAlign: TextAlign.center, style: T.titleM.copyWith(color: context.c.text)),
                ]),
              ),
              const SizedBox(height: 12),
              Text(t('lyrics.workingSub'), textAlign: TextAlign.center, style: T.bodyM.copyWith(color: context.c.text2)),
            ]),
          ),
        ),
      );
    }
    if (p.pairing != null) {
      return m.off(i)
          ? Empty(A4Icons.audioLines, t('lyrics.noText'), t('lyrics.matchStopped'), action: A4Button(t('lyrics.goOn'), () {
              m.on(i);
              _load();
            }))
          : Empty(A4Icons.audioLines, t('lyrics.noText'), t('lyrics.noMatch'));
    }
    final failed = m.failed(i, n);
    return Empty(A4Icons.audioLines, failed ? t('lyrics.failed') : t('lyrics.noWordsHere'), failed ? t('lyrics.failedSub') : t('lyrics.noWordsHereSub'), action: A4Button(failed ? t('common.tryAgain') : t('lyrics.write'), write));
  }

  Widget _alongView(BuildContext context, Item i) {
    final c = context.c;
    return Column(children: [
      ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Row(children: [
          const SizedBox(width: 4),
          _close(context),
          Expanded(
            child: Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(app.lib.titleOf(i).title, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.titleS.copyWith(color: c.text)),
              Text(t('lyrics.chapterAlong', {'n': p.chapterIndex + 1}), textAlign: TextAlign.center, style: T.bodyS.copyWith(color: c.text2)),
            ]),
          ),
          _dots(),
          const SizedBox(width: 4),
        ]),
      ),
      Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 12), child: _source(context, i)),
      Expanded(child: _words(context, i)),
      Container(height: 1, color: c.line),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Column(children: [
          const SizedBox(height: 12),
          ThinSlider(p, back: _back(.82)),
          const SizedBox(height: 10),
          Controls(p, big: 64),
          const SizedBox(height: 4),
        ]),
      ),
      _tools(context, i),
    ]);
  }

  Widget _wide(BuildContext context, Item i) {
    final c = context.c, book = app.lib.titleOf(i);
    return Column(children: [
      SizedBox(
        height: 56,
        child: Row(children: [
          const SizedBox(width: 8),
          _close(context),
          Expanded(child: Text(t('player.listening'), textAlign: TextAlign.center, style: T.titleS.copyWith(color: c.text2))),
          _dots(),
          const SizedBox(width: 8),
        ]),
      ),
      Expanded(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
            width: 440,
            child: LayoutBuilder(
              builder: (context, box) => SingleChildScrollView(
                child: Column(children: [
                  const SizedBox(height: 8),
                  _Raised(Cover(book, width: ((box.maxHeight - 420) / 1.5).clamp(110, 230), radius: 10.5)),
                  const SizedBox(height: 20),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: SizedBox(
                      width: double.infinity,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(book.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: T.headline.copyWith(color: c.text)),
                        const SizedBox(height: 4),
                        Text(_sub(i), style: T.bodyM.copyWith(color: c.text2)),
                        if (p.problem != null) Text(p.problem!, style: T.bodyS.copyWith(color: c.error)),
                        BookWork(i, pad: const EdgeInsets.only(top: 12)),
                      ]),
                    ),
                  ),
                  Scrubber(p, buddy: !_along, back: _back(.62)),
                  const SizedBox(height: 10),
                  _left(c),
                  const SizedBox(height: 14),
                  Padding(padding: const EdgeInsets.symmetric(horizontal: 28), child: Controls(p, big: 72)),
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, children: [
                    A4Button(_along ? t('player.showChapters') : t('lyrics.readAlong'), _toggleAlong, icon: _along ? A4Icons.list : A4Icons.bookOpenText, look: _along ? Look.outline : Look.listenTonal),
                    A4Button(t('player.bookmark'), _bookmark, icon: A4Icons.bookmark, look: Look.outline),
                  ]),
                  const SizedBox(height: 20),
                ]),
              ),
            ),
          ),
          Container(width: 1, color: c.line),
          Expanded(
            child: _along
                ? Column(children: [
                    Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 8), child: _source(context, i)),
                    Expanded(child: _words(context, i)),
                  ])
                : Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: ChaptersSheet(p, panel: true)),
          ),
        ]),
      ),
    ]);
  }
}

class _Raised extends StatelessWidget {
  const _Raised(this.child);
  final Widget child;
  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(10.5), boxShadow: [BoxShadow(color: Color.fromRGBO(0, 0, 0, context.c.dark ? .45 : .20), blurRadius: 28, offset: const Offset(0, 10))]),
        child: child,
      );
}

class _NeedsText extends StatelessWidget {
  const _NeedsText(this.item);
  final Item item;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    Widget option(IconPaths icon, Color color, String title, String body, String pick) => Tap(
          radius: 12,
          onTap: () => Navigator.pop(context, pick),
          child: Ink(
            padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
            decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              A4Icon2(icon, color),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: T.titleS.copyWith(color: c.text)),
                  const SizedBox(height: 4),
                  Text(body, style: T.bodyS.copyWith(color: c.text2)),
                ]),
              ),
              const SizedBox(width: 14),
              A4Icon2(A4Icons.chevronRight, c.text3, size: 20),
            ]),
          ),
        );
    return ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(20, 0, 20, 0), children: [
      Text(t('lyrics.needsText'), style: T.titleL.copyWith(color: c.text)),
      const SizedBox(height: 12),
      Text(t('lyrics.needsTextSub', {'title': item.title}), style: T.bodyM.copyWith(color: c.text2)),
      const SizedBox(height: 12),
      option(A4Icons.link, c.accent, t('lyrics.link'), t('lyrics.linkSub'), 'link'),
      const SizedBox(height: 12),
      option(A4Icons.audioLines, c.listenText, t('lyrics.transcribe'), t('lyrics.transcribeSub'), 'transcribe'),
      const SizedBox(height: 12),
      A4Button(t('common.notNow'), () => Navigator.pop(context), look: Look.text, expand: true),
    ]);
  }
}

/// The rail with a tick for every minute of the chapter and the buddy walking
/// behind the thumb.
class Scrubber extends StatefulWidget {
  const Scrubber(this.p, {super.key, this.buddy = true, this.back});
  final Player p;
  final bool buddy;

  /// The colour of the page behind it.
  final Color? back;
  @override
  State<Scrubber> createState() => _ScrubberState();
}

class _ScrubberState extends State<Scrubber> with SingleTickerProviderStateMixin {
  late final _beat = Beat(this, _tick);
  Walker? _walker;
  double _x = 0, _w = 1, _last = 0;
  double? _drag;
  final _paint = ValueNotifier(0), _steps = ValueNotifier(0);

  @override
  void initState() {
    super.initState();
    _beat.start();
  }

  @override
  void dispose() {
    _beat.dispose();
    _paint.dispose();
    _steps.dispose();
    super.dispose();
  }

  bool _leads = false;
  double get _part => _drag ?? widget.p.part.clamp(0, 1);

  bool _tick(double dt) {
    final s = app.settings, on = widget.buddy && s.buddyOn && buddyOpen(s.buddy), to = 9 + (_w - 18) * _part;
    if ((_x - to).abs() > .2) {
      _x = to;
      _paint.value++;
    }
    if (!on) {
      if (_walker != null) _steps.value++;
      _walker = null;
      return true;
    }
    final kind = speciesOf(s.buddy), fresh = _walker?.species != kind;
    final w = _walker = fresh ? Walker(kind, listens: true) : _walker!;
    w
      ..size = 80 * Guide.sizeOf(s.buddySize)
      ..sleepy = widget.p.drowse.depth > .45;
    // Behind the thumb, or in front of it while there is no room behind.
    final behind = _x - w.size * .86, first = behind < w.size * (_leads ? .74 : .60), turned = first != _leads;
    _leads = first;
    final target = Offset(first ? _x + w.size * .92 : behind, 0);
    if (turned && !fresh && _drag == null) w.leap(target);
    if (fresh || MediaQuery.disableAnimationsOf(context) && s.buddyReduceMotion) w.place(target);
    // Out of the way when the thumb comes at it.
    w.step(dt, target, awake: widget.p.playing, pull: (w.at.dx > target.dx + 6) != first ? 26 : 11);
    _steps.value++;
    return w.resting && (w.at.dx - target.dx).abs() < 1;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, p = widget.p;
    void at(double dx, {bool end = false}) {
      final v = ((dx - 28 - 9) / (_w - 18)).clamp(0.0, 1.0);
      // A touch for every minute that goes by under the finger.
      if (_drag != null && (v * p.chapterLengthMs) ~/ 60000 != (_drag! * p.chapterLengthMs) ~/ 60000) Haptic.tick();
      if (end) Haptic.beat();
      setState(() => _drag = end ? null : v);
      _beat.wake();
      if (end) p.seekInChapter((v * p.chapterLengthMs).round());
    }

    int spot() => ((_drag ?? p.part) * p.chapterLengthMs).round().clamp(0, p.chapterLengthMs);
    final rail = LayoutBuilder(builder: (context, box) {
      _w = box.maxWidth - 56;
      final size = Size(box.maxWidth, _railAt + 16);
      return Stack(clipBehavior: Clip.none, children: [
        RepaintBoundary(child: CustomPaint(size: size, painter: _RailPainter(this, c, p.chapterLengthMs))),
        RepaintBoundary(child: CustomPaint(size: size, painter: _StepsPainter(this, c, widget.back ?? c.canvas))),
      ]);
    });
    return ListenableBuilder(listenable: p, child: rail, builder: (context, rail) {
    final here = spot();
    return Semantics(
      slider: true,
      label: t('player.place'),
      value: t('player.timeOf', {'time': timer(here), 'length': timer(p.chapterLengthMs)}),
      increasedValue: timer(min(here + app.settings.skipForward * 1000, p.chapterLengthMs)),
      decreasedValue: timer(max(here - app.settings.skipBack * 1000, 0)),
      onIncrease: p.forward,
      onDecrease: p.back,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (d) => at(_last = d.localPosition.dx),
        onHorizontalDragUpdate: (d) => at(_last = d.localPosition.dx),
        onHorizontalDragEnd: (_) => at(_last, end: true),
        onHorizontalDragCancel: () => setState(() => _drag = null),
        onTapUp: (d) {
          final b = _walker;
          if (b != null && d.localPosition.dy < _railAt - 14 && b.bounds.shift(const Offset(28, _railAt)).inflate(4).contains(d.localPosition)) {
            b.cheer();
            _beat.wake();
            unawaited(openBuddies(context));
            return;
          }
          at(d.localPosition.dx, end: true);
        },
        child: Column(children: [
          rail!,
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Row(children: [
              Text(timer(here), style: T.timer.copyWith(color: c.text2)),
              const Spacer(),
              Text('−${timer(p.chapterLengthMs - here)}', style: T.timer.copyWith(color: c.text2)),
            ]),
          ),
        ]),
      ),
    );
    });
  }
}

/// How far down the rail is, which leaves the buddy room to stand and jump.
const _railAt = 96.0;

class _StepsPainter extends CustomPainter {
  _StepsPainter(this.s, this.c, this.back) : super(repaint: Listenable.merge([s._steps, s._paint]));
  final _ScrubberState s;
  final A4Colors c;
  final Color back;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..translate(28, _railAt - 1);
    s._walker?.paint(canvas, day: !c.dark);
    canvas.restore();
    // The thumb stays in front, also where the two meet at the start.
    final at = Offset(28 + 9 + (s._w - 18) * s._part, _railAt);
    canvas
      ..drawCircle(at, 12, Paint()..color = back)
      ..drawCircle(at, 9, Paint()..color = c.listen);
  }

  @override
  bool shouldRepaint(_StepsPainter old) => old.s != s || old.c != c || old.back != back;
}

class _RailPainter extends CustomPainter {
  _RailPainter(this.s, this.c, this.length) : super(repaint: s._paint);
  final _ScrubberState s;
  final A4Colors c;
  final int length;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(28, _railAt);
    final w = s._w, x = 9 + (w - 18) * s._part;
    final on = Paint()..color = c.listen, off = Paint()..color = c.track;
    canvas
      ..drawRRect(RRect.fromLTRBR(0, -2, w, 2, const Radius.circular(2)), off)
      ..drawRRect(RRect.fromLTRBR(0, -2, x, 2, const Radius.circular(2)), on);
    final minutes = length ~/ 60000, step = minutes <= 40 ? 1 : (minutes <= 120 ? 5 : 15);
    for (var m = step; m < length / 60000; m += step) {
      final t = w * m * 60000 / length;
      if (t > w - 3) break;
      if ((t - x).abs() < 15) continue;
      canvas.drawRRect(RRect.fromLTRBR(t - 1, -5, t + 1, 5, const Radius.circular(1)), t < x ? on : off);
    }
  }

  @override
  bool shouldRepaint(_RailPainter old) => old.s != s || old.c != c || old.length != length;
}

class ThinSlider extends StatelessWidget {
  const ThinSlider(this.p, {super.key, this.back});
  final Player p;
  final Color? back;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    void at(double dx, double w) => p.seekInChapter((((dx - 7) / (w - 14)).clamp(0.0, 1.0) * p.chapterLengthMs).round());
    return LayoutBuilder(
      builder: (context, box) => ListenableBuilder(listenable: p, builder: (context, _) => Semantics(
        slider: true,
        label: t('player.place'),
        value: t('player.timeOf', {'time': timer(p.chapterMs), 'length': timer(p.chapterLengthMs)}),
        increasedValue: timer(min(p.chapterMs + app.settings.skipForward * 1000, p.chapterLengthMs)),
        decreasedValue: timer(max(p.chapterMs - app.settings.skipBack * 1000, 0)),
        onIncrease: p.forward,
        onDecrease: p.back,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) => at(d.localPosition.dx, box.maxWidth),
          onHorizontalDragUpdate: (d) => at(d.localPosition.dx, box.maxWidth),
          child: Column(children: [
            SizedBox(
              height: 22,
              child: Stack(alignment: Alignment.centerLeft, children: [
                Container(height: 4, decoration: BoxDecoration(color: c.track, borderRadius: BorderRadius.circular(2))),
                Container(height: 4, width: 7 + (box.maxWidth - 14) * p.part.clamp(0.0, 1.0), decoration: BoxDecoration(color: c.listen, borderRadius: BorderRadius.circular(2))),
                Positioned(
                  left: (box.maxWidth - 14) * p.part.clamp(0, 1) - 2,
                  child: Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(color: c.listen, shape: BoxShape.circle, border: Border.all(color: back ?? c.canvas, width: 2)),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 6),
            Row(children: [
              Text(timer(p.chapterMs), style: T.timer.copyWith(color: c.text2)),
              const Spacer(),
              Text('−${timer(p.chapterLengthMs - p.chapterMs)}', style: T.timer.copyWith(color: c.text2)),
            ]),
          ]),
        ),
      )),
    );
  }
}

class Skip extends StatelessWidget {
  const Skip(this.icon, this.seconds, this.tip, this.onTap, {super.key});
  final IconPaths icon;
  final int seconds;
  final String tip;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Stack(alignment: Alignment.center, children: [
        IconBtn(icon, tip, onTap, size: 28, box: 56, color: context.c.text),
        IgnorePointer(child: ExcludeSemantics(child: Text('$seconds', style: T.badge.copyWith(color: context.c.text)))),
      ]);
}

class SpeedPill extends StatelessWidget {
  const SpeedPill(this.speed, this.onTap, {super.key, this.small = false});
  final double speed;
  final VoidCallback onTap;
  final bool small;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Tap(
      radius: 20,
      onTap: onTap,
      label: t('player.speedIs', {'speed': f.speed(speed)}),
      child: Ink(
        padding: EdgeInsets.symmetric(horizontal: 12, vertical: small ? 6 : 8),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), border: Border.all(color: c.lineStrong)),
        child: Text(f.speed(speed), style: (small ? T.labelM : T.labelL).copyWith(color: c.text)),
      ),
    );
  }
}

class Controls extends StatelessWidget {
  const Controls(this.p, {super.key, required this.big});
  final Player p;
  final double big;

  @override
  Widget build(BuildContext context) {
    final c = context.c, s = app.settings;
    // Narrow phones and large text get the same row, a little smaller.
    final need = 212 + 150 * MediaQuery.textScalerOf(context).scale(12) / 12;
    return SizedBox(
      height: 80,
      child: LayoutBuilder(
        builder: (context, box) => FittedBox(
          fit: BoxFit.scaleDown,
          child: SizedBox(
            width: max(box.maxWidth, need),
            height: 80,
            // The two ends are never the same width, and play stays in the middle.
            child: Row(children: [
        Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: SpeedPill(p.speed, () => openSheet<void>(context, (_) => const SoundSheet())))),
        Skip(A4Icons.rotateCcw, s.skipBack, t('player.skipBack', {'n': s.skipBack}), p.back),
        SizedBox(width: max(0, (min(box.maxWidth, 420) - 340) * .16)),
        IconBtn(p.playing ? A4Icons.pause : A4Icons.play, p.playing ? t('common.pause') : t('common.play'), p.toggle, size: big * .42, box: big, color: A4Colors.night.inverse, back: c.listen),
        SizedBox(width: max(0, (min(box.maxWidth, 420) - 340) * .16)),
        Skip(A4Icons.rotateCw, s.skipForward, t('player.skipForward', {'n': s.skipForward}), p.forward),
        Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: SleepPill(label: p.sleepLabel, onTap: () => openSheet<void>(context, (_) => SleepSheet(value: p.sleep, onPick: p.setSleep, chapter: true))))),
      ]),
          ),
        ),
      ),
    );
  }
}

class SleepPill extends StatelessWidget {
  const SleepPill({super.key, required this.label, required this.onTap});
  final String? label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final c = context.c, on = label != null;
    return Tap(
      radius: 17,
      onTap: onTap,
      label: on ? t('player.sleepIs', {'time': label!}) : t('player.sleepOff'),
      child: Ink(
        height: 34,
        padding: const EdgeInsets.only(left: 10, right: 12),
        decoration: BoxDecoration(color: on ? c.listenBox : null, borderRadius: BorderRadius.circular(17), border: on ? null : Border.all(color: c.lineStrong)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          A4Icon2(A4Icons.timer, on ? c.onListenBox : c.text2, size: 18),
          const SizedBox(width: 4),
          Text(label ?? t('player.sleep'), style: T.labelM.copyWith(color: on ? c.onListenBox : c.text2)),
        ]),
      ),
    );
  }
}

/// How long the voice goes on: a ring to turn, a number to type, or the end of the chapter.
class SleepSheet extends StatefulWidget {
  const SleepSheet({super.key, required this.value, required this.onPick, this.chapter = true});
  final Sleep? value;
  final ValueChanged<Sleep?> onPick;
  final bool chapter;
  @override
  State<SleepSheet> createState() => _SleepSheetState();
}

class _SleepSheetState extends State<SleepSheet> {
  late int _n = widget.value == null || widget.value!.chapter ? app.settings.raw('sleepLast') as int? ?? 30 : widget.value!.minutes;

  void _pick(Sleep? v) {
    if (v != null && !v.chapter) app.settings.note('sleepLast', v.minutes);
    widget.onPick(v);
    Navigator.pop(context);
  }

  Future<void> _own() async {
    final n = await askNumber(context, title: t('sleep.own'), label: t('sleep.minutes'), yes: t('sleep.set'), now: _n, max: 240, listen: true);
    if (n != null && mounted) setState(() => _n = n);
  }

  @override
  Widget build(BuildContext context) {
    if (Motion.of(context).at(Place.sleep) == null) return _plain(context);
    final on = widget.value, low = MediaQuery.sizeOf(context).height < 480;
    final ring = Center(
      child: Placed(
        Place.sleep,
        AmountData(_n.toDouble().clamp(5, 90), min: 5, max: 90, steps: 17, usual: 30, label: t('player.sleepTimer'), say: (v) => t('player.sleepAfter', {'n': _n < 5 || _n > 90 ? _n : v.round()}), onChanged: (v) => setState(() => _n = v.round()), onAsk: _own, role: FxRole.listen),
        plain: (_, _) => const SizedBox(),
      ),
    );
    final buttons = [
      A4Button(t('sleep.start', {'n': _n}), () => _pick(Sleep.minutes(_n)), icon: low ? null : A4Icons.moon, look: Look.listen, expand: true),
      if (widget.chapter) ...[const SizedBox(height: 8), A4Button(t('player.sleepChapter'), () => _pick(const Sleep.chapterEnd()), icon: on?.chapter ?? false ? A4Icons.check : null, look: Look.outline, expand: true)],
      const SizedBox(height: 4),
      A4Button(t(on == null ? 'common.cancel' : 'sleep.off'), () => on == null ? Navigator.pop(context) : _pick(null), look: Look.text, expand: true),
    ];
    return ListView(shrinkWrap: true, padding: const EdgeInsets.symmetric(horizontal: 20), children: [
      Text(t('player.sleepTimer'), style: T.titleL.copyWith(color: context.c.text)),
      const SizedBox(height: 4),
      Text(t('sleep.sub'), style: T.bodyM.copyWith(color: context.c.text2)),
      SizedBox(height: low ? 0 : 12),
      if (low) Row(children: [Expanded(child: ring), const SizedBox(width: 8), Expanded(child: Column(children: buttons))]) else ...[ring, const SizedBox(height: 12), ...buttons],
    ]);
  }

  Widget _plain(BuildContext context) => ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [
        SheetTitle(t('player.sleepTimer')),
        for (final (name, v) in [
          (t('common.off'), null),
          if (widget.chapter) (t('player.sleepChapter'), const Sleep.chapterEnd()),
          for (final m in const [5, 10, 15, 30, 45, 60, 90]) (t('player.sleepAfter', {'n': m}), Sleep.minutes(m)),
        ])
          A4Row(name, onTap: () => _pick(v), trailing: widget.value?.chapter == v?.chapter && widget.value?.minutes == v?.minutes ? A4Icon2(A4Icons.check, context.c.listenText) : null),
      ]);
}

/// How fast a voice reads: a dial, and the speeds that most people take.
class SpeedPick extends StatelessWidget {
  const SpeedPick(this.speed, this.onChanged, {super.key, this.most = 3, this.usual = const [.8, 1.0, 1.2, 1.5, 1.75, 2.0, 2.5]});
  final double speed, most;
  final ValueChanged<double> onChanged;
  final List<double> usual;

  @override
  Widget build(BuildContext context) => Column(children: [
        Placed(
          Place.speed,
          AmountData(speed, min: .5, max: most, steps: ((most - .5) * 20).round(), usual: 1, label: t('player.speed'), say: f.speed, onChanged: onChanged, role: FxRole.listen),
          plain: (context, d) => Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: A4Slider(value: speed, min: d.min, max: d.max, steps: d.steps, listen: true, label: d.label, say: d.say, onChanged: onChanged)),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
          child: Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [for (final v in usual) A4Chip(f.speed(v), on: (speed - v).abs() < .01, listen: true, onTap: () => onChanged(v))]),
        ),
      ]);
}

class SoundSheet extends StatelessWidget {
  const SoundSheet({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app.player,
        builder: (context, _) {
          final c = context.c, p = app.player;
          final louder = A4Slider(value: p.boost, min: 0, max: 12, steps: 12, listen: true, place: Place.volume, label: t('player.louder'), say: (v) => v == 0 ? t('common.off') : t('player.decibels', {'n': v.round()}), onChanged: p.setBoost);
          return ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [
            SheetTitle(t('player.sound'), trailing: Text(f.speed(p.speed), style: T.titleL.copyWith(color: c.listenText))),
            SpeedPick(p.speed, p.setSpeed),
            A4Row(t('player.skipSilence'), icon: A4Icons.audioLines, listen: true, sub: t('player.skipSilenceSub'), on: p.skipSilence, onTap: () => p.setSkipSilence(!p.skipSilence)),
            A4Row(t('player.louder'), icon: A4Icons.volume2, listen: true, sub: t('player.louderSub'), value: p.boost == 0 ? t('common.off') : '+${p.boost.round()} dB'),
            Motion.of(context).at(Place.volume) == null ? Padding(padding: const EdgeInsets.fromLTRB(56, 0, 12, 8), child: louder) : Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 8), child: SizedBox(height: 147, child: Center(child: louder))),
          ]);
        },
      );
}

class ChaptersSheet extends StatefulWidget {
  const ChaptersSheet(this.p, {super.key, this.panel = false});
  final Player p;
  final bool panel;
  @override
  State<ChaptersSheet> createState() => _ChaptersSheetState();
}

class _ChaptersSheetState extends State<ChaptersSheet> {
  late final _list = ScrollController(initialScrollOffset: max(0, widget.p.chapterIndex * 56.0 - 160));

  @override
  void dispose() {
    _list.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.p,
        builder: (context, _) {
          final c = context.c, p = widget.p;
          return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SheetTitle(t('player.chapters'), sub: '${t('common.chapters', {'n': p.chapters.length})} · ${span(p.total ~/ 1000)}'),
            Flexible(
              child: ListView.builder(
                controller: _list,
                shrinkWrap: !widget.panel,
                padding: const EdgeInsets.only(bottom: 16),
                itemCount: p.chapters.length,
                itemExtent: 56,
                itemBuilder: (context, i) {
                  final ch = p.chapters[i], on = i == p.chapterIndex;
                  return Tap(
                    selected: on,
                    onTap: () {
                      p
                        ..seek(ch.a)
                        ..play();
                      if (!widget.panel) Navigator.pop(context);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Row(children: [
                        SizedBox(width: 24, child: on ? A4Icon2(A4Icons.audioLines, c.listenText, size: 18) : null),
                        const SizedBox(width: 8),
                        Expanded(
                            child: Text(chapterName(ch.title, i), maxLines: 1, overflow: TextOverflow.ellipsis, style: T.bodyL.copyWith(color: on ? c.listenText : i < p.chapterIndex ? c.text3 : c.text))),
                        const SizedBox(width: 12),
                        Text(timer(ch.b - ch.a), style: T.timer.copyWith(color: c.text2)),
                      ]),
                    ),
                  );
                },
              ),
            ),
          ]);
        },
      );
}


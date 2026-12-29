import 'dart:io';
import 'dart:math';

import '../data/fmt.dart';
import '../data/lang.dart';
import '../data/models.dart';
import '../data/open_library.dart';
import '../platform/files.dart';
import '../reader/document.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'book_stats_screen.dart';
import 'covers.dart';
import 'item_actions.dart';
import 'marks_sheet.dart';
import 'open.dart';
import 'shell.dart';
import 'tabs_screen.dart';
import 'widgets.dart';

class ItemScreen extends StatefulWidget {
  const ItemScreen({super.key, required this.id});
  final String id;
  @override
  State<ItemScreen> createState() => _ItemScreenState();
}

class _ItemScreenState extends State<ItemScreen> {
  bool _newest = false, _looking = false, _wholeStory = false;
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _lookUp(Item i) async {
    setState(() => _looking = true);
    try {
      final f = await lookUp(i);
      if (!mounted) return;
      if (f == null) {
        showNote(t('item.notKnown'));
      } else {
        await openSheet<void>(context, (_) => EditDetails(i, found: f), tall: true, share: .7);
      }
    } on Object {
      showNote(t('item.offline'));
    } finally {
      if (mounted) setState(() => _looking = false);
    }
  }

  List<MenuItem> _menu(Item i) => [
    MenuItem(t('item.stats'), A4Icons.chartLine, () => goTo(BookStatsScreen(id: i.id))),
    MenuItem(t('item.marks'), A4Icons.highlighter, () => openSheet<void>(context, (_) => MarksSheet(i), tall: true)),
    MenuItem(t('common.addToTab'), A4Icons.folderInput, () => addToTabs(context, {i.id})),
    if (i.kind == Kind.ebook || i.isAudio)
      i.pair == null
          ? MenuItem(t(i.isAudio ? 'item.linkEbook' : 'item.linkAudiobook'), A4Icons.link, () => linkOther(context, i))
          : MenuItem(t('item.unlink'), A4Icons.link, () {
              app.lib.unlink(i);
              app.player.reloadPairing();
              showNote(t('item.unlinked'));
            }),
    if (!i.finished) MenuItem(t('common.markFinished'), A4Icons.check, () => app.lib.setStatus([i], Status.finished)),
    if (i.status != Status.want) MenuItem(t('common.markNotStarted'), A4Icons.rotateCcw, () => app.lib.setStatus([i], Status.want)),
    MenuItem(t('item.saveCopy'), A4Icons.arrowDownToLine, () async {
      final name = '${i.title.replaceAll(RegExp(r'[\\/:*?"<>|]'), ' ')}.${i.fmt == 'cbr' || i.fmt == 'cb7' || i.fmt == 'cbt' ? 'cbz' : i.fmt}';
      if (await Files.saveBytes(name, 'application/octet-stream', await File(app.lib.path(i)).readAsBytes())) showNote(t('item.savedFile', {'name': name}));
    }),
    MenuItem(t('common.deleteFromDevice'), A4Icons.trash2, () async {
      if (await deleteBooks(context, [i]) && mounted) await Navigator.maybePop(context);
    }, danger: true),
  ];

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([app.lib, app.sound]),
    builder: (context, _) {
      final i = app.lib[widget.id];
      if (i == null) return ColoredBox(color: context.c.canvas);
      final c = context.c, wide = isWide(context);
      final chapters = _rows(i);
      final head = _head(context, i, wide);
      return ColoredBox(
        color: c.canvas,
        child: Stack(
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: 380,
              child: ListenableBuilder(
                listenable: _scroll,
                builder: (context, child) => Transform.translate(offset: Offset(0, -max(0.0, _scroll.hasClients ? _scroll.offset : 0.0)), child: child),
                child: _Backdrop(i),
              ),
            ),
            Positioned.fill(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 860),
                  child: CustomScrollView(
                    controller: _scroll,
                    slivers: [
                      SliverToBoxAdapter(child: SizedBox(height: 64 + MediaQuery.paddingOf(context).top)),
                      SliverToBoxAdapter(child: head),
                      if (chapters.isNotEmpty)
                        SliverToBoxAdapter(
                          child: SizedBox(
                            height: 48,
                            child: Row(
                              children: [
                                const SizedBox(width: 20),
                                Expanded(
                                  child: Text(
                                    i.kind == Kind.pdf
                                        ? t('item.outline')
                                        : i.kind == Kind.comic
                                        ? t('item.issues', {'n': chapters.length})
                                        : i.unitsLong,
                                    style: T.titleM.copyWith(color: c.text),
                                  ),
                                ),
                                IconBtn(
                                  A4Icons.listFilter,
                                  t(_newest ? 'item.firstToLast' : 'item.lastToFirst'),
                                  () => setState(() => _newest = !_newest),
                                  color: _newest ? c.accent : null,
                                ),
                                const SizedBox(width: 8),
                              ],
                            ),
                          ),
                        ),
                      if (chapters.isNotEmpty) const SliverToBoxAdapter(child: SizedBox(height: 16)),
                      SliverList.builder(itemCount: chapters.length, itemBuilder: (context, n) => _ChapterRow(chapters[_newest ? chapters.length - 1 - n : n])),
                      SliverToBoxAdapter(child: SizedBox(height: 60 + MediaQuery.paddingOf(context).bottom)),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(left: 0, right: 0, top: 0, child: _bar(i)),
          ],
        ),
      );
    },
  );

  /// Clear over the cover, solid once the page is scrolled, with the title when
  /// the big one is gone.
  Widget _bar(Item i) {
    final c = context.c, top = MediaQuery.paddingOf(context).top;
    return ListenableBuilder(
      listenable: _scroll,
      builder: (context, child) {
        final y = _scroll.hasClients ? _scroll.offset : 0.0, on = (y / 56).clamp(0, 1).toDouble(), named = y > 96;
        return DecoratedBox(
          decoration: BoxDecoration(
            color: c.canvas.withValues(alpha: on),
            border: Border(bottom: BorderSide(color: c.line.withValues(alpha: c.line.a * on))),
          ),
          child: Padding(
            padding: EdgeInsets.only(top: top),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 860),
                child: SizedBox(
                  height: 64,
                  child: Row(children: [
                    const SizedBox(width: 4),
                    IconBtn(A4Icons.arrowLeft, t('common.back'), () => Navigator.maybePop(context)),
                    Expanded(
                      child: ExcludeSemantics(
                        child: AnimatedOpacity(
                          opacity: named ? 1 : 0,
                          duration: const Duration(milliseconds: 160),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Text(i.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.titleM.copyWith(color: c.text)),
                          ),
                        ),
                      ),
                    ),
                    child!,
                  ]),
                ),
              ),
            ),
          ),
        );
      },
      child: Row(children: [
        IconBtn(A4Icons.pencil, t('item.edit'), () => openSheet<void>(context, (_) => EditDetails(i), tall: true, share: .7)),
        MoreBtn(() => _menu(i)),
        const SizedBox(width: 4),
      ]),
    );
  }

  /// "Letter 2 · 2 of 28"
  String _spot(Item i) {
    if (i.kind != Kind.ebook && i.kind != Kind.audio) return i.place$;
    final list = app.lib.store.chapters(i.id);
    if (i.unit >= list.length) return i.place$;
    final name = chapterName(list[i.unit].title, i.unit);
    return name.length > 28 || name == 'Chapter ${i.unit + 1}' || name == t('common.chapterNo', {'n': i.unit + 1}) ? i.place$ : t('item.spot', {'chapter': name, 'n': i.unit + 1, 'all': list.length});
  }

  Widget _head(BuildContext context, Item i, bool wide) {
    final c = context.c;
    final audio = app.lib.audioOf(i);
    final started = i.progress > 0 && !i.finished;
    final missing = !i.isAudio && (i.year == null || i.description == null || i.author.isEmpty) || i.isAudio && i.author.isEmpty;
    final status = i.finished
        ? t('common.finished')
        : started
        ? t(i.isAudio ? 'item.nowListening' : 'item.nowReading', {'place': _spot(i)})
        : t('common.notStarted');
    final narrating = app.sound.value?.item?.id == i.id && (app.sound.value?.playing ?? false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Cover(i, width: wide ? 168 : 118),
              SizedBox(width: wide ? 24 : 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        i.title,
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                        style: T.headline.copyWith(color: c.text),
                      ),
                    ),
                    if (i.author.isNotEmpty) ...[const SizedBox(height: 6), Text(i.author, style: T.bodyM.copyWith(color: c.text2))],
                    if (i.series != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        i.seriesNo == null ? i.series! : t('item.series', {'series': i.series!, 'n': decimal(i.seriesNo!, i.seriesNo! % 1 == 0 ? 0 : i.seriesNo! * 10 % 1 == 0 ? 1 : 2)}),
                        style: T.bodyS.copyWith(color: c.text3),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        A4Icon2(i.isAudio ? A4Icons.headphones : A4Icons.bookOpen, i.isAudio ? c.listenText : c.accent, size: 16),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(status, style: T.labelM.copyWith(color: i.isAudio ? c.listenText : c.accent)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        FormatBadge(i.badge, over: false, audio: i.isAudio),
                        if (audio != null && audio != i) FormatBadge(audio.badge, over: false, audio: true),
                        if (i.year != null)
                          Padding(
                            padding: const EdgeInsets.only(left: 4, top: 1),
                            child: Text('${i.year}', style: T.bodyS.copyWith(color: c.text3)),
                          ),
                      ],
                    ),
                    if (wide) ...[const SizedBox(height: 24), _actions(context, i, narrating)],
                  ],
                ),
              ),
            ],
          ),
        ),
        if (!wide) Padding(padding: const EdgeInsets.fromLTRB(20, 20, 20, 0), child: _actions(context, i, narrating)),
        if (i.tags.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final tag in i.tags)
                  A4Chip(
                    tag,
                    onTap: () {
                      app.settings.set('libraryFilter', ['t:$tag']);
                      shellNav.currentState?.popUntil((r) => r.isFirst);
                      shellTab.value = 0;
                    },
                  ),
              ],
            ),
          ),
        if (i.description != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            child: Tap(
              radius: 8,
              onTap: () => setState(() => _wholeStory = !_wholeStory),
              label: t(_wholeStory ? 'item.showLess' : 'item.showAll'),
              child: Text(
                i.description!.replaceAll(RegExp(r'<[^>]+>'), ' ').trim(),
                maxLines: _wholeStory ? null : 4,
                overflow: _wholeStory ? null : TextOverflow.ellipsis,
                style: T.bodyM.copyWith(color: c.text2),
              ),
            ),
          ),
        if (missing)
          Container(
            margin: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
            decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(12)),
            child: Row(
              children: [
                A4Icon2(A4Icons.globe, c.accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t('item.fill'), style: T.titleS.copyWith(color: c.text)),
                      Text(t('item.fill.body'), style: T.bodyS.copyWith(color: c.text2)),
                    ],
                  ),
                ),
                A4Button(t(_looking ? 'item.lookingUp' : 'item.lookUp'), _looking ? null : () => _lookUp(i), look: Look.text),
              ],
            ),
          ),
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _actions(BuildContext context, Item i, bool sounding) {
    final started = i.progress > 0 && !i.finished;
    if (i.isAudio) {
      return Wrap(
        spacing: 12,
        runSpacing: 10,
        children: [
          A4Button(
            t(sounding
                ? 'item.playing'
                : started
                ? 'item.continueListening'
                : 'common.listen'),
            () => openBook(context, i),
            icon: A4Icons.headphones,
            look: Look.listen,
          ),
          A4Button(t('item.linkEbook'), () => linkOther(context, i), icon: A4Icons.link, look: Look.outline),
        ],
      );
    }
    return Wrap(
      spacing: 12,
      runSpacing: 10,
      children: [
        A4Button(
          t(started
              ? 'item.continueReading'
              : i.finished
              ? 'item.readAgain'
              : 'item.startReading'),
          () {
            if (i.finished) app.lib.setStatus([i], Status.want);
            openBook(context, i);
          },
          icon: A4Icons.play,
        ),
        if (i.pair != null)
          A4Button(t('common.listen'), () => openPlayer(context, app.lib.audioOf(i)!), icon: A4Icons.headphones, look: Look.listen)
        else if (i.kind == Kind.ebook || i.kind == Kind.pdf)
          A4Button(t('common.listen'), () => openBook(context, i, narrate: true), icon: A4Icons.headphones, look: Look.listen),
      ],
    );
  }

  List<_ChapterRow$> _rows(Item i) {
    final list = app.lib.store.chapters(i.id);
    if (i.kind == Kind.pdf || i.kind == Kind.comic) {
      return [
        for (final ch in list) _ChapterRow$(ch.title, t('common.pageNo', {'n': ch.a + 1}), _State.none, () => openBook(context, i, place: {'page': ch.a}), indent: ch.depth),
      ];
    }
    final sound = app.sound.value;
    final playing = sound?.item?.id == i.id || (i.pair != null && sound?.item?.id == i.pair);
    final out = <_ChapterRow$>[];
    if (i.isAudio) {
      final ms = i.place?['ms'] as int? ?? 0;
      for (final (n, ch) in list.indexed) {
        final here = i.progress > 0 && !i.finished && n == i.unit;
        final part = (ms - ch.a) / (ch.b - ch.a).clamp(1, 1 << 40);
        out.add(
          _ChapterRow$(
            chapterName(ch.title, n),
            here ? t(playing ? 'item.chapter.listening' : 'item.chapter.leftOff', {'time': timer(ch.b - ms)}) : (i.finished || n < i.unit ? t('common.finished') : span((ch.b - ch.a) ~/ 1000)),
            here ? (playing ? _State.sounding : _State.here) : (i.finished || n < i.unit ? _State.done : _State.none),
            () => openBook(context, i, place: {'ms': here ? ms : ch.a}),
            part: here ? part : 0,
            listen: true,
          ),
        );
      }
      return out;
    }
    final lens = ((i.extra['lens'] as List?) ?? const []).cast<int>();
    final starts = [0];
    for (final l in lens) {
      starts.add(starts.last + l);
    }
    int global(int s, int o) => starts[s.clamp(0, lens.length)] + o;
    final total = starts.last;
    final here = i.place?['s'] == null ? 0 : global(i.place!['s'] as int, i.place!['o'] as int);
    final leaves = list.where((c) => c.depth >= 0).toList();
    var n = -1;
    for (final ch in list) {
      if (ch.depth < 0) {
        out.add(_ChapterRow$(ch.title, null, _State.group, () => openBook(context, i, place: {'s': ch.a, 'o': ch.b})));
        continue;
      }
      n++;
      final a = global(ch.a, ch.b), b = n + 1 < leaves.length ? global(leaves[n + 1].a, leaves[n + 1].b) : total;
      final on = i.progress > 0 && !i.finished && n == i.unit;
      final part = b <= a ? 0.0 : ((here - a) / (b - a)).clamp(0.0, 1.0);
      out.add(
        _ChapterRow$(
          chapterName(ch.title, n),
          on ? t(playing ? 'item.chapter.narrating' : 'item.chapter.reading', {'percent': percent(part)}) : t(i.finished || n < i.unit ? 'item.chapter.read' : 'common.notStarted'),
          on ? (playing ? _State.sounding : _State.here) : (i.finished || n < i.unit ? _State.done : _State.none),
          () => openBook(context, i, place: on ? null : {'s': ch.a, 'o': ch.b}),
          part: on ? part : 0,
        ),
      );
    }
    return out;
  }

}

enum _State { none, here, sounding, done, group }

class _ChapterRow$ {
  _ChapterRow$(this.title, this.sub, this.state, this.go, {this.part = 0, this.listen = false, this.indent = 0});
  final String title;
  final String? sub;
  final _State state;
  final VoidCallback go;
  final double part;
  final bool listen;
  final int indent;
}

class _ChapterRow extends StatelessWidget {
  const _ChapterRow(this.row);
  final _ChapterRow$ row;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    if (row.state == _State.group) {
      return Tap(
        onTap: row.go,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
          child: Text(row.title, style: T.titleS.copyWith(color: c.text2)),
        ),
      );
    }
    final sounding = row.state == _State.sounding, here = row.state == _State.here;
    return Tap(
      onTap: row.go,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 66),
        child: Padding(
          padding: EdgeInsets.fromLTRB(20.0 + row.indent * 16, 10, 20, 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      row.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: T.bodyL.copyWith(color: row.state == _State.done ? c.text3 : c.text),
                    ),
                    if (row.sub != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        row.sub!,
                        style: T.bodyS.copyWith(
                          color: sounding
                              ? c.listenText
                              : here
                              ? (row.listen ? c.listenText : c.accent)
                              : c.text3,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              switch (row.state) {
                _State.sounding => A4Icon2(A4Icons.audioLines, c.listenText, size: 20),
                _State.done => A4Icon2(A4Icons.check, c.text3, size: 20),
                _ => A4Icon2(A4Icons.play, here ? (row.listen ? c.listenText : c.accent) : c.text3, size: 20),
              },
            ],
          ),
        ),
      ),
    );
  }
}

class _Backdrop extends StatelessWidget {
  const _Backdrop(this.item);
  final Item item;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              SoftCover(item),
              CustomPaint(painter: _Fade(c.canvas)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Drawn in strips, because some software renderers cut a see-through gradient
/// off halfway down.
class _Fade extends CustomPainter {
  const _Fade(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const strip = 4.0;
    final top = (size.height * .5 / strip).floor() * strip, length = size.height - top;
    for (var y = 0.0; y < length; y += strip) {
      final paint = Paint()
        ..isAntiAlias = false
        ..color = color.withValues(alpha: (y + strip) / (length + strip));
      canvas.drawRect(Rect.fromLTWH(0, top + y, size.width, strip), paint);
    }
  }

  @override
  bool shouldRepaint(_Fade old) => old.color != color;
}

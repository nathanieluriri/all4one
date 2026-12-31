import 'dart:math';

import 'package:flutter/rendering.dart' show ScrollDirection;

import '../data/fmt.dart';
import '../data/importer.dart' show ImportState;
import '../data/lang.dart';
import '../data/library.dart';
import '../data/models.dart';
import '../motion/data.dart';
import '../motion/haptics.dart';
import '../motion/style.dart';
import '../platform/files.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'covers.dart';
import 'home_card.dart';
import 'item_actions.dart';
import 'landing.dart';
import 'news_card.dart';
import 'nook.dart';
import 'nook_room.dart';
import 'party.dart';
import 'pull_page.dart';
import 'shell.dart';
import 'splash.dart';
import 'tabs_screen.dart';
import 'widgets.dart';

final librarySearch = ValueNotifier(false);
final libraryQuery = TextEditingController();
final libraryPull = GlobalKey<PullPageState>();

Map<String, String> get sorts => {for (final by in const ['opened', 'added', 'title', 'author', 'progress', 'series']) by: t('library.sort.$by')};

final _article = RegExp(r'^(the|a|an) ');

List<Item> sorted(Iterable<Item> items, String by) {
  final keys = <String, String>{};
  String key(String s) => keys[s] ??= s.toLowerCase().replaceFirst(_article, '');
  final names = <String, String>{};
  int title(Item a, Item b) => key(a.title).compareTo(key(b.title));
  return items.toList()..sort(switch (by) {
    'title' => title,
    'author' => (a, b) {
      String last(Item i) => names[i.author] ??= i.author.split(',').first.trim().split(' ').last.toLowerCase();
      final n = last(a).compareTo(last(b));
      return n != 0 ? n : title(a, b);
    },
    'added' => (a, b) => b.addedAt.compareTo(a.addedAt),
    'progress' => (a, b) => b.progress.compareTo(a.progress),
    'series' => (a, b) {
      if ((a.series == null) != (b.series == null)) return a.series == null ? 1 : -1;
      final n = key(a.series ?? '').compareTo(key(b.series ?? ''));
      return n != 0 ? n : (a.seriesNo ?? 0).compareTo(b.seriesNo ?? 0);
    },
    _ => (a, b) => (b.openedAt ?? b.addedAt).compareTo(a.openedAt ?? a.addedAt),
  });
}

bool fits(Item i, Set<String> filter) {
  if (filter.isEmpty) return true;
  final status = filter.where((f) => f.startsWith('s:')).toSet();
  final kind = filter.where((f) => f.startsWith('k:')).toSet();
  final tags = filter.where((f) => f.startsWith('t:')).toSet();
  final kinds = {'k:${i.kind.name}', if (i.pair != null) 'k:audio'};
  return (status.isEmpty || status.contains('s:${i.status.name}')) &&
      (kind.isEmpty || kind.any(kinds.contains)) &&
      (tags.isEmpty || i.tags.any((t) => tags.contains('t:$t')));
}

bool matches(Item i, String query) {
  final hay = '${i.title} ${i.author} ${i.series ?? ''} ${i.tags.join(' ')} ${i.fmt}'.toLowerCase();
  return query.toLowerCase().split(RegExp(r'\s+')).every(hay.contains);
}

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});
  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> with TickerProviderStateMixin {
  final _picked = <String>{};
  final _query = libraryQuery;
  final _focus = FocusNode();
  late TabController _tabs = _controller(0);
  Library get lib => app.lib;

  TabController _controller(int at) => TabController(length: max(1, lib.tabs.length), vsync: this, initialIndex: at.clamp(0, max(0, lib.tabs.length - 1)));

  @override
  void initState() {
    super.initState();
    final last = lib.tabs.indexWhere((t) => t.id == app.settings.raw('lastTab'));
    if (last > 0) _tabs = _controller(last);
    _tabs.addListener(_moved);
    librarySearch.addListener(_searching);
  }

  @override
  void dispose() {
    librarySearch.removeListener(_searching);
    _tabs.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _moved() {
    _rolls.value = false;
    if (!_tabs.indexIsChanging && _tabs.index < lib.tabs.length) app.settings.note('lastTab', lib.tabs[_tabs.index].id);
  }

  final _rolls = ValueNotifier(false);
  bool _rolled(UserScrollNotification n) {
    if (n.metrics.axis != Axis.vertical) return false;
    if (n.direction == ScrollDirection.reverse) _rolls.value = true;
    if (n.direction == ScrollDirection.forward) _rolls.value = false;
    return false;
  }

  void _searching() {
    setState(() {});
    if (librarySearch.value) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
    } else {
      _query.clear();
    }
  }

  void _pick(String id) {
    Haptic.tick();
    setState(() => _picked.contains(id) ? _picked.remove(id) : _picked.add(id));
    shellBusy.value = _picked.isNotEmpty;
  }

  void _clear() {
    setState(_picked.clear);
    shellBusy.value = false;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([lib, app.settings]),
    builder: (context, _) {
      if (_tabs.length != max(1, lib.tabs.length)) {
        final at = _tabs.index;
        _tabs
          ..removeListener(_moved)
          ..dispose();
        _tabs = _controller(at)..addListener(_moved);
      }
      _picked.removeWhere((id) => lib[id] == null);
      final empty = lib.everything.isEmpty;
      return PopScope(
        canPop: _picked.isEmpty && !librarySearch.value,
        onPopInvokedWithResult: (did, _) {
          if (did) return;
          _picked.isNotEmpty ? _clear() : librarySearch.value = false;
        },
        child: ColoredBox(
          color: context.c.canvas,
          child: SafeArea(
            bottom: false,
            child: Column(
              children: [
                _bar(context),
                if (_picked.isEmpty && !librarySearch.value) const NewsCard(),
                if (empty && !librarySearch.value)
                  const Expanded(child: Rise(far: 120, child: _EmptyLibrary()))
                else if (librarySearch.value)
                  Expanded(child: _finds ? Padding(padding: EdgeInsets.fromLTRB(12, 4, 14, 12 + MediaQuery.viewInsetsOf(context).bottom), child: Align(alignment: Alignment.topCenter, child: Material(type: MaterialType.transparency, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640), child: _command())))) : OverKeyboard(child: _results()))
                else ...[
                  TabStrip(controller: _tabs, tabs: [for (final tab in lib.tabs) (tab.title, lib.inTab(tab).length)], onEdit: () => goTo(const TabsScreen())),
                  Expanded(
                    child: NotificationListener<UserScrollNotification>(onNotification: _rolled, child: Stack(children: [
                      PullPage(
                        key: libraryPull,
                        onPull: app.sync.run,
                        label: (far, busy) => t(!app.sync.on ? (busy ? 'home.pull.here' : far ? 'home.pull.go' : 'home.pull.down') : busy ? 'home.pull.syncing' : far ? 'home.pull.go' : 'home.pull.sync'),
                        child: TabBarView(
                          controller: _tabs,
                          children: [for (final (n, t) in lib.tabs.indexed) Builder(builder: (_) => _grid(lib.inTab(t), t, first: n == 0)), if (lib.tabs.isEmpty) _grid(lib.titles.toList(), null, first: true)],
                        ),
                      ),
                      if (!isWide(context) && _picked.isEmpty && Motion.of(context).at(Place.add) != null)
                        ListenableBuilder(
                          listenable: app.sound,
                          builder: (context, child) => Positioned(right: 16, bottom: 16 + (app.sound.value == null ? 0 : 76), child: child!),
                          // It makes room while the shelf rolls by.
                          child: ValueListenableBuilder(
                            valueListenable: _rolls,
                            builder: (context, away, child) => TweenAnimationBuilder(
                              tween: Tween<double>(end: away ? 0 : 1),
                              duration: Duration(milliseconds: Motion.of(context).reduced ? 0 : 180),
                              curve: Curves.easeOut,
                              builder: (context, k, child) => k == 0 ? const SizedBox.square(dimension: 64) : Transform.scale(scale: k, child: child),
                              child: child,
                            ),
                            child: Placed(Place.add, AddData(t('library.addFiles'), addItems()), plain: (_, _) => const SizedBox()),
                          ),
                        ),
                    ])),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    },
  );

  Widget _bar(BuildContext context) {
    final c = context.c;
    if (_picked.isNotEmpty) {
      final here = lib.tabs.isEmpty ? lib.titles : lib.inTab(lib.tabs[_tabs.index]);
      return TopBar(
        t('library.selected', {'n': _picked.length}),
        close: true,
        onBack: _clear,
        actions: [
          IconBtn(A4Icons.squareCheck, t('library.selectAll'), () => setState(() => _picked.addAll(here.map((i) => i.id)))),
          IconBtn(A4Icons.folderInput, t('common.addToTab'), () async {
            if (await addToTabs(context, {..._picked})) _clear();
          }, color: c.accent),
          MoreBtn(
            () => [
              MenuItem(t('common.markFinished'), A4Icons.check, () => _mark(Status.finished)),
              MenuItem(t('common.markNotStarted'), A4Icons.rotateCcw, () => _mark(Status.want)),
              if (lib.tabs.isNotEmpty && lib.tabs[_tabs.index].kind == TabKind.custom)
                MenuItem(t('library.takeOut', {'tab': lib.tabs[_tabs.index].title}), A4Icons.x, () {
                  lib.tabs[_tabs.index].items.removeAll(_picked);
                  lib.saveTabs();
                  _clear();
                }),
              MenuItem(t('common.deleteFromDevice'), A4Icons.trash2, () async {
                if (await deleteBooks(context, [for (final id in _picked) lib[id]!])) _clear();
              }, danger: true),
            ],
          ),
        ],
      );
    }
    if (_finds) {
      final found = _found();
      return TopBar(
        t('library.search.title'),
        onBack: () => librarySearch.value = false,
        actions: [if (found.length > 1) IconBtn(A4Icons.squareCheck, t('library.selectAll'), () {
          setState(() => _picked.addAll(found.map((i) => i.id)));
          shellBusy.value = true;
        })],
      );
    }
    if (librarySearch.value) {
      return TopBar(
        '',
        onBack: () => librarySearch.value = false,
        bar: Material(
          type: MaterialType.transparency,
          child: TextField(
            controller: _query,
            focusNode: _focus,
            cursorColor: c.accent,
            style: T.bodyL.copyWith(color: c.text),
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration.collapsed(
              hintText: t('library.search.hint'),
              hintStyle: T.bodyL.copyWith(color: c.text3),
            ),
          ),
        ),
        actions: [if (_query.text.isNotEmpty) IconBtn(A4Icons.x, t('common.clear'), () => setState(_query.clear))],
      );
    }
    return TopBar(
      t('library.title'),
      root: true,
      logo: isWide(context) ? null : const Nook(home: 1),
      actions: [
        IconBtn(A4Icons.search, t('library.search'), () => librarySearch.value = true),
        IconBtn(
          A4Icons.listFilter,
          t('library.filter'),
          () => openSheet<void>(context, (_) => const FilterSheet()),
          color: app.settings.libraryFilter.isEmpty ? null : c.accent,
        ),
        if (!isWide(context) && (Motion.of(context).at(Place.add) == null || lib.everything.isEmpty)) IconBtn(A4Icons.plus, t('library.addFiles'), addBooks),
        MoreBtn(
          () => [
            if (lib.titles.any((i) => !i.finished)) ...[
              MenuItem(t('next.title'), A4Icons.bookOpen, () => openNext(context)),
              MenuItem(t('surprise.go'), A4Icons.sparkles, () => openSurprise(context)),
            ],
            MenuItem(t('library.addFiles'), A4Icons.plus, addBooks),
            MenuItem(t('library.addFolder'), A4Icons.folderPlus, () => addBooks(folder: true)),
            MenuItem(t('library.editTabs'), A4Icons.pencilLine, () => goTo(const TabsScreen())),
          ],
        ),
      ],
    );
  }

  void _mark(Status s) {
    final books = [for (final id in _picked) lib[id]!], one = books.length == 1 && s == Status.finished && !books.first.finished;
    lib.setStatus(books, s);
    _clear();
    if (one) bookFinished(books.first);
  }

  /// The search as one card with its field and what it found. Books that are picked need the shelf.
  bool get _finds => librarySearch.value && _picked.isEmpty && Motion.of(context).at(Place.find) != null;

  List<Item> _found() {
    final q = _query.text.trim();
    return q.isEmpty ? const [] : sorted(lib.titles.where((i) => matches(i, q) || (i.pair != null && matches(lib[i.pair]!, q))), 'title');
  }

  Widget _command() {
    final q = _query.text.trim(), list = _found(), first = q.toLowerCase().split(RegExp(r'\s+')).first;
    final recent = (lib.titles.where((i) => i.openedAt != null).toList()..sort((a, b) => b.openedAt!.compareTo(a.openedAt!))).take(8).toList(), c = context.c;
    return Placed(
      Place.find,
      FindData(
        FieldData(_query, hint: t('library.search.hint'), label: t('library.search.title'), focus: _focus, onChanged: (_) => setState(() {})),
        [
          for (final i in list)
            Option(
              i.title,
              sub: [if (i.author.isNotEmpty) i.author, i.badge].join(' · '),
              icon: i.isAudio ? A4Icons.headphones : A4Icons.bookOpen,
              mark: switch (i.title.toLowerCase().indexOf(first)) { >= 0 && final at when q.isNotEmpty => (at, at + first.length), _ => null },
            ),
        ],
        0,
        (n) => goToItem(list[n]),
        note: q.isEmpty ? t('library.search.body') : list.isEmpty ? t('library.search.noneBody', {'words': q}) : t('library.search.found', {'n': list.length}),
        child: q.isNotEmpty || recent.isEmpty
            ? null
            : SizedBox(
                height: 150,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                  itemCount: recent.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (context, n) => Tap(radius: 6, label: t('library.coverOf', {'title': recent[n].title}), onTap: () => goToItem(recent[n]), child: DecoratedBox(decoration: BoxDecoration(borderRadius: BorderRadius.circular(5), border: Border.all(color: c.line)), child: Cover(recent[n], width: 84))),
                ),
              ),
      ),
      plain: (_, _) => const SizedBox(),
    );
  }

  Widget _results() {
    final q = _query.text.trim(), list = _found();
    if (q.isEmpty)
      return Empty(A4Icons.search, t('library.search.title'), t('library.search.body'));
    if (list.isEmpty) return Empty(A4Icons.search, t('library.search.none'), t('library.search.noneBody', {'words': q}));
    return BookGrid(list, picked: _picked, onTap: _tap, onHold: _hold);
  }

  Widget _grid(List<Item> all, ShelfTab? tab, {bool first = false}) {
    final filter = app.settings.libraryFilter;
    final list = sorted(all.where((i) => fits(i, filter)), app.settings.librarySort);
    final tip = tab?.kind == TabKind.unsorted && !app.settings.hideUnsortedTip && all.isNotEmpty;
    if (all.isEmpty) {
      return Empty(
        A4Icons.libraryBig,
        tab == null ? t('library.nothingHere') : tab.kind == TabKind.unsorted ? t('library.allInTabs') : t('library.nothingInTab', {'tab': tab.title}),
        t(tab?.kind == TabKind.unsorted ? 'library.allInTabs.body' : 'library.nothingInTab.body'),
      );
    }
    if (list.isEmpty) {
      return Empty(
        A4Icons.listFilter,
        t('library.filter.none'),
        t('library.filter.hidden', {'n': all.length}),
        action: A4Button(t('library.filter.clear'), () => app.settings.set('libraryFilter', null), look: Look.tonal),
      );
    }
    return BookGrid(
      list,
      picked: _picked,
      onTap: _tap,
      onHold: _hold,
      key: PageStorageKey(tab?.id ?? 'all'),
      head: tip ? _UnsortedTip(onClose: () => app.settings.set('hideUnsortedTip', true)) : first && filter.isEmpty ? IgnorePointer(ignoring: _picked.isNotEmpty, child: const HomeCard()) : null,
      coming: tab == null || tab.auto,
    );
  }

  void _tap(Item i) => _picked.isEmpty ? goToItem(i) : _pick(i.id);
  void _hold(Item i) => _pick(i.id);
}

class _UnsortedTip extends StatelessWidget {
  const _UnsortedTip({required this.onClose});
  final VoidCallback onClose;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      constraints: const BoxConstraints(minHeight: 72),
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          A4Icon2(A4Icons.folderInput, c.accent),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              t(isWide(context) ? 'library.tip.mouse' : 'library.tip'),
              style: T.bodyS.copyWith(color: c.text2),
            ),
          ),
          IconBtn(A4Icons.x, t('library.tip.hide'), onClose, size: 20, color: c.text2),
        ],
      ),
    );
  }
}

class BookGrid extends StatelessWidget {
  const BookGrid(this.items, {super.key, this.picked = const {}, required this.onTap, required this.onHold, this.head, this.coming = false});
  final List<Item> items;
  final Set<String> picked;
  final ValueChanged<Item> onTap, onHold;
  final Widget? head;

  /// Whether books on their way in are shown in front.
  final bool coming;

  @override
  Widget build(BuildContext context) => coming ? ValueListenableBuilder(valueListenable: app.importer.state, builder: (context, now, _) => _shelf(context, now)) : _shelf(context, null);

  Widget _shelf(BuildContext context, ImportState? now) => LayoutBuilder(
    builder: (context, box) {
      final wide = MediaQuery.sizeOf(context).width >= Gap.wide;
      final target = wide ? const [116.0, 148.0, 190.0][app.settings.coverSize] : const [88.0, 118.0, 180.0][app.settings.coverSize];
      final side = wide ? 24.0 : 16.0, gap = wide ? 20.0 : 13.0;
      final room = box.maxWidth - side * 2;
      final n = max(app.settings.coverSize == 2 ? 1 : 2, ((room + gap) / (target + gap)).round());
      final w = (room - gap * (n - 1)) / n;
      final way = now == null ? 0 : 1, rows = ((items.length + way) / n).ceil();
      final top = head == null ? 0 : 1;
      return ListView.builder(
        padding: EdgeInsets.only(top: head == null ? 16 : 0, bottom: 110 + MediaQuery.paddingOf(context).bottom),
        itemCount: rows + top,
        itemBuilder: (context, r) {
          if (r < top) return Padding(padding: const EdgeInsets.only(bottom: 12), child: head);
          final at = (r - top) * n;
          return Padding(
            padding: EdgeInsets.fromLTRB(side, 0, side, wide ? 24 : 18),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var k = 0; k < n; k++) ...[
                  if (k > 0) SizedBox(width: gap),
                  if (at + k < way)
                    Coming(now!, width: w)
                  else if (at + k - way < items.length)
                    Builder(
                      key: ValueKey(items[at + k - way].id),
                      builder: (context) {
                        final i = items[at + k - way];
                        return Rise(
                          // Row by row and one after the other, as in the film.
                          wait: min(.24, .10 * (r - top) + .10 * k / max(1, n - 1)),
                          child: Tap(
                          radius: 8,
                          label: t(i.author.isEmpty ? 'library.tile' : 'library.tileBy', {
                            'title': i.title,
                            'author': i.author,
                            'format': i.badge,
                            'state': i.finished
                                ? t('common.finished')
                                : i.progress > 0
                                ? percent(i.progress)
                                : t('common.notStarted'),
                          }),
                          selected: picked.isEmpty ? null : picked.contains(i.id),
                          onTap: () => onTap(i),
                          onLongPress: () => onHold(i),
                          onSecondary: () => onHold(i),
                          child: Landing(i.id, child: BookTile(i, width: w, selected: picked.contains(i.id), selecting: picked.isNotEmpty)),
                          ),
                        );
                      },
                    )
                  else
                    SizedBox(width: w),
                ],
              ],
            ),
          );
        },
      );
    },
  );
}

class TabStrip extends StatelessWidget {
  const TabStrip({super.key, required this.controller, required this.tabs, required this.onEdit});
  final TabController controller;
  final List<(String, int)> tabs;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final c = context.c, narrow = MediaQuery.sizeOf(context).width < 400;
    return Container(
      height: 49,
      padding: EdgeInsets.only(left: isWide(context) ? 12 : 4, right: 4),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: Row(
        children: [
          Expanded(
            child: tabs.isEmpty
                ? const SizedBox()
                : ListenableBuilder(listenable: controller, builder: (context, _) => Placed(Place.tabs, ChoiceData([for (final (n, (name, count)) in tabs.indexed) Option(name, count: narrow && n != controller.index ? null : count)], controller.index, controller.animateTo, along: controller.animation), plain: (context, _) => TabBar(
                    controller: controller,
                    isScrollable: true,
                    tabAlignment: TabAlignment.start,
                    dividerHeight: 0,
                    labelPadding: const EdgeInsets.symmetric(horizontal: 12),
                    indicatorSize: TabBarIndicatorSize.label,
                    splashBorderRadius: BorderRadius.circular(8),
                    overlayColor: WidgetStatePropertyAll(c.text.withValues(alpha: .05)),
                    indicator: UnderlineTabIndicator(
                      borderSide: BorderSide(color: c.accent, width: 3),
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                    ),
                    tabs: [
                      for (final (i, (name, count)) in tabs.indexed)
                        AnimatedBuilder(
                          animation: controller.animation!,
                          builder: (context, _) {
                            final on = 1 - (controller.animation!.value - i).abs().clamp(0.0, 1.0);
                            final color = Color.lerp(c.text2, c.accent, on)!;
                            return SizedBox(
                              height: 48,
                              child: Row(
                                children: [
                                  Text(name, style: T.titleS.copyWith(color: color)),
                                  const SizedBox(width: 6),
                                  Text('$count', style: T.labelM.copyWith(color: Color.lerp(c.text3, c.accent, on))),
                                ],
                              ),
                            );
                          },
                        ),
                    ],
                  ))),
          ),
          // On a narrow phone the names need the room. The menu has it too.
          if (!narrow) IconBtn(A4Icons.pencilLine, t('library.editTabs'), onEdit, size: 20),
        ],
      ),
    );
  }
}

class FilterSheet extends StatefulWidget {
  const FilterSheet({super.key});
  @override
  State<FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<FilterSheet> {
  @override
  Widget build(BuildContext context) {
    final s = app.settings, c = context.c;
    final filter = s.libraryFilter;
    final tags = <String, int>{};
    for (final i in app.lib.titles) {
      for (final tag in i.tags) {
        tags[tag] = (tags[tag] ?? 0) + 1;
      }
    }
    final best = (tags.keys.toList()..sort((a, b) => tags[b]! - tags[a]!)).take(16);
    Widget label(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
      child: Text(text, style: T.labelM.copyWith(color: c.text3)),
    );
    Widget chips(Map<String, String> m) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Placed(
        Place.shelves,
        TagsData([for (final name in m.values) Option(name)], {for (final (n, k) in m.keys.indexed) if (filter.contains(k)) n}, (n) {
          final k = m.keys.elementAt(n);
          filter.contains(k) ? filter.remove(k) : filter.add(k);
          setState(() => s.set('libraryFilter', filter.isEmpty ? null : filter.toList()));
        }),
        plain: (context, d) => Wrap(spacing: 8, children: [for (final (n, o) in d.options.indexed) A4Chip(o.label, roomy: true, on: d.picked.contains(n), onTap: () => d.onTap(n))]),
      ),
    );
    return ListView(
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      children: [
        SheetTitle(t('library.filter'), trailing: filter.isEmpty ? null : A4Button(t('common.clear'), () => setState(() => s.set('libraryFilter', null)), look: Look.text)),
        label(t('library.filter.sortBy')),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Wrap(
            spacing: 8,
            children: [for (final e in sorts.entries) A4Chip(e.value, roomy: true, on: s.librarySort == e.key, onTap: () => setState(() => s.set('librarySort', e.key)))],
          ),
        ),
        label(t('library.filter.show')),
        chips({'s:reading': t('common.inProgress'), 's:want': t('common.notStarted'), 's:finished': t('common.finished')}),
        label(t('library.filter.kind')),
        chips({'k:ebook': t('library.kind.ebooks'), 'k:pdf': t('library.kind.pdfs'), 'k:comic': t('library.kind.comics'), 'k:audio': t('library.kind.audiobooks')}),
        if (best.isNotEmpty) ...[
          label(t('library.filter.tags')),
          chips({for (final tag in best) 't:$tag': tag}),
        ],
        label(t('library.coverSize')),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Seg({0: t('library.coverSize.small'), 1: t('library.coverSize.medium'), 2: t('library.coverSize.large')}, s.coverSize, (v) => setState(() => s.set('coverSize', v))),
        ),
      ],
    );
  }
}

/// The nook from inside, with three ways to begin.
class _EmptyLibrary extends StatefulWidget {
  const _EmptyLibrary();
  @override
  State<_EmptyLibrary> createState() => _EmptyLibraryState();
}

class _EmptyLibraryState extends State<_EmptyLibrary> {
  bool _busy = false;

  Future<void> _alice() async {
    if (_busy) return;
    setState(() => _busy = true);
    await addAlice();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return LayoutBuilder(builder: (context, box) {
      final beside = box.maxWidth > box.maxHeight * 1.25 && box.maxWidth >= 560, w = beside ? min(460.0, min((box.maxHeight - 24) * 360 / 226, box.maxWidth * .5)) : min(400.0, min(box.maxWidth - 40, box.maxHeight * .44 * 360 / 226));
      final small = T.bodyS.copyWith(color: c.text3);
      final words = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Semantics(header: true, child: Text(t('library.empty.title'), textAlign: TextAlign.center, style: T.headline.copyWith(color: c.text))),
        const SizedBox(height: 8),
        Text(t('library.empty.body'), textAlign: TextAlign.center, style: T.bodyM.copyWith(color: c.text2)),
        const SizedBox(height: 20),
        A4Button(t('library.addFiles'), addBooks, icon: A4Icons.plus, expand: true),
        const SizedBox(height: 12),
        A4Button(t('library.empty.folder'), () => addBooks(folder: true), icon: A4Icons.folderPlus, look: Look.outline, expand: true),
        const SizedBox(height: 12),
        A4Button(t(_busy ? 'welcome.books.opening' : 'welcome.books.alice'), _busy ? null : _alice, icon: A4Icons.sparkles, look: Look.tonal, expand: true),
        const SizedBox(height: 22),
        Text('EPUB · MOBI · AZW3 · FB2 · PDF · DOCX · TXT · MD · CBZ · CBR · CB7 · M4B · MP3', textAlign: TextAlign.center, style: T.badge.copyWith(color: c.text3, height: 1.6)),
        const SizedBox(height: 8),
        Text([t('library.empty.drm'), if (!Files.copies) t('library.empty.drop')].join('\n'), textAlign: TextAlign.center, style: small),
      ]);
      return SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, beside ? 12 : 8, 20, 32),
        child: Center(
          child: beside
              ? Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [NookRoom(width: w), const SizedBox(width: 32), SizedBox(width: min(340, box.maxWidth - w - 80), child: words)])
              : Column(children: [NookRoom(width: w), const SizedBox(height: 20), SizedBox(width: min(340, box.maxWidth - 40), child: words)]),
        ),
      );
    });
  }
}

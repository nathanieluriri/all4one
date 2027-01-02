import 'dart:async';
import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/services.dart';

import '../audio/sound.dart';
import '../data/fmt.dart';
import '../data/lang.dart';
import '../data/models.dart';
import '../motion/data.dart';
import '../motion/style.dart';
import '../platform/files.dart';
import '../theme/icon.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'book_stats_screen.dart';
import 'covers.dart';
import 'flight.dart';
import 'history_screen.dart';
import 'hold_bar.dart';
import 'item_screen.dart';
import 'keys_sheet.dart';
import 'library_screen.dart';
import 'mates_screen.dart';
import 'more_screen.dart';
import 'nook.dart';
import 'open.dart';
import 'party.dart';
import 'settings_screen.dart';
import 'side_menu.dart';
import 'stats_screen.dart';
import 'tabs_screen.dart';
import 'welcome_pages.dart' show aliceFile;
import 'widgets.dart';
import 'work_strip.dart';

final shellNav = GlobalKey<NavigatorState>();
final shellTab = ValueNotifier(0);

/// Gives the shell the keyboard, unless something else took it.
VoidCallback? holdKeys;

/// Hides the bottom bars while books are being picked.
final shellBusy = ValueNotifier(false);

bool isWide(BuildContext context) => MediaQuery.sizeOf(context).width >= Gap.wide;

void goTo(Widget page) => shellNav.currentState?.push(MaterialPageRoute<void>(settings: RouteSettings(arguments: page.runtimeType), builder: (_) => page));

/// Whether the page on top is of this kind.
bool isAt(Type page) {
  var here = false;
  shellNav.currentState?.popUntil((r) {
    here = r.settings.arguments == page;
    return true;
  });
  return here;
}

void goToItem(Item i) {
  final book = app.lib.titleOf(i), nav = shellNav.currentState;
  nav?.push(shelfRoute(nav.context, book, ItemScreen(id: book.id)));
}

/// What the add button holds.
List<MenuItem> addItems() => [
      MenuItem(t('library.addFiles'), A4Icons.fileText, addBooks),
      MenuItem(t('library.addFolder'), A4Icons.folderPlus, () => addBooks(folder: true)),
      MenuItem(t('tabs.new'), A4Icons.libraryBig, () => newTab(shellNav.currentContext!)),
      if (app.lib.everything.length > 1) MenuItem(t('surprise.go'), A4Icons.sparkles, () => openSurprise(shellNav.currentContext!)) else MenuItem(t('welcome.books.alice'), A4Icons.sparkles, addAlice),
    ];

/// The book that comes with the app.
Future<void> addAlice() async => importPaths([await aliceFile()], move: true);

Future<void> addBooks({bool folder = false}) async {
  final paths = folder ? [?await Files.pickFolder(button: t('import.folderButton'))] : await Files.pickBooks();
  if (paths.isNotEmpty) await importPaths(paths, move: Files.copies);
}

/// With [open], a single book goes straight to its page.
Future<void> importPaths(List<String> paths, {bool move = false, bool open = false}) async {
  final r = await app.importer.add(paths, move: move);
  if (open && r.left == 0 && r.failed.isEmpty && r.added.length + r.already.length == 1) {
    await WidgetsBinding.instance.endOfFrame;
    app.navigator.currentState!.popUntil((r) => r.isFirst);
    return openBook(app.rootContext, [...r.added, ...r.already].first);
  }
  final notes = [
    if (r.left > 0)
      Note(r.added.isEmpty ? t('import.stoppedNone') : t('import.stopped', {'n': r.added.length, 'left': r.left}))
    else if (r.added.length == 1 && r.paired.isEmpty)
      Note(t('import.addedOne', {'title': r.added.first.title}), action: t('common.open'), onAction: () => goToItem(r.added.first))
    else if (r.added.length > 1 || r.added.isNotEmpty && r.paired.length < r.added.length)
      Note(t('import.added', {'n': r.added.length})),
    for (final i in r.paired.take(2)) Note(t('import.paired', {'title': i.title}), action: t('common.open'), onAction: () => goToItem(i)),
    if (r.already.length == 1)
      Note(t('import.already', {'title': r.already.first.title}), action: t('common.open'), onAction: () => goToItem(r.already.first))
    else if (r.already.isNotEmpty)
      Note(t('import.alreadyMany')),
    if (r.failed.isNotEmpty && r.added.isNotEmpty) Note(t('import.failed', {'n': r.failed.length}), action: t('import.why'), onAction: () => _tellFailed(r.failed)),
    if (r.added.isEmpty && r.failed.isEmpty && r.already.isEmpty && r.left == 0) Note(t('import.nothing'), action: t('import.other'), onAction: addBooks),
  ];
  showNotes(notes);
  // Nothing came in, so why is the first thing to know.
  if (r.failed.isNotEmpty && r.added.isEmpty) _tellFailed(r.failed);
}

/// What was wrong, that nothing else happened, and a way on.
void _tellFailed(List<(String, String)> failed) {
  final ctx = shellNav.currentContext;
  if (ctx == null || !ctx.mounted) return;
  final (name, why) = failed.first;
  if (failed.length == 1 && {for (final k in const ['damaged', 'pdfDamaged', 'archiveDamaged', 'noSpace']) t('import.$k')}.contains(why)) return unawaited(showAlarm(ctx, name, why));
  unawaited(() async {
    final again = await openDialog<bool>(
      ctx,
      t('import.failed', {'n': failed.length}),
      (context) => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .5),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (name, why) in failed.take(30)) ...[
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: T.titleS.copyWith(color: context.c.text),
                ),
                Text(why, style: T.bodyS.copyWith(color: context.c.text2)),
                const SizedBox(height: 10),
              ],
              if (failed.length > 30) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(t('import.failedMore', {'n': failed.length - 30}), style: T.bodyS.copyWith(color: context.c.text3))),
              Text(t('import.safe'), style: T.bodyS.copyWith(color: context.c.text2)),
            ],
          ),
        ),
      ),
      [(t('common.close'), false), (t('import.other'), true)],
    );
    if (again ?? false) await addBooks();
  }());
}

/// A file that is broken, or no room for it.
Future<void> showAlarm(BuildContext context, String name, String why) async {
  final full = why == t('import.noSpace'), action = t(full ? 'import.makeRoom' : 'import.other');
  void help(BuildContext context) {
    Navigator.pop(context);
    full ? goTo(const StorageSettings()) : addBooks();
  }

  if (Motion.read(context).at(Place.alarm) == null) {
    final yes = await openDialog<bool>(context, name, (context) => Text('$why ${t('import.safe')}', style: T.bodyM.copyWith(color: context.c.text2)), [(t('common.close'), false), (action, true)]);
    if (yes ?? false) full ? goTo(const StorageSettings()) : unawaited(addBooks());
    return;
  }
  return showDialog<void>(
    context: context,
    useRootNavigator: true,
    barrierColor: Colors.black.withValues(alpha: .6),
    builder: (inner) => A4Theme(
      colors: context.c,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Material(
              type: MaterialType.transparency,
              child: Placed(Place.alarm, AlarmData(t(full ? 'import.alarmFull' : 'import.alarm'), '$name. $why ${t('import.safe')}', action: action, onAction: () => help(inner), close: () => Navigator.maybePop(inner)), plain: (_, _) => const SizedBox()),
            ),
          ),
        ),
      ),
    ),
  );
}

List<(String, IconPaths)> get _places => [(t('library.title'), A4Icons.libraryBig), (t('history.title'), A4Icons.history), (t('stats.title'), A4Icons.chartLine), (t('library.more'), A4Icons.ellipsis)];

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  final _depth = ValueNotifier(0);
  late final _watch = _Depth(_depth);
  bool _dropping = false;

  /// Files that were just let go, until they were seen landing.
  List<String> _landed = const [];
  final _node = FocusNode(debugLabel: 'shell');

  @override
  void initState() {
    super.initState();
    app.lib.onFinished = bookFinished;
    dropDemo = (over, names) => setState(() {
          _dropping = over;
          _landed = names;
        });
    FocusManager.instance.addListener(_hold);
    holdKeys = _hold;
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_hold);
    if (holdKeys == _hold) holdKeys = null;
    _node.dispose();
    super.dispose();
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent || e.character != '?' || FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<EditableText>() != null) return KeyEventResult.ignored;
    unawaited(showKeys(context));
    return KeyEventResult.handled;
  }

  static Widget _plainDrop(BuildContext context) => IgnorePointer(
        child: Container(
          margin: const EdgeInsets.all(12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: context.c.accentBox.withValues(alpha: .92),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: context.c.accent, width: 2),
          ),
          child: Text(t('library.drop'), textAlign: TextAlign.center, style: T.titleL.copyWith(color: context.c.onAccentBox)),
        ),
      );

  /// Takes the keyboard back when a reader, the player or the lock closes.
  void _hold() {
    final now = FocusManager.instance.primaryFocus;
    if (!mounted || now == _node || now is! FocusScopeNode || now.ancestors.contains(_node)) return;
    if (ModalRoute.of(context)?.isCurrent ?? false) _node.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context), low = MediaQuery.sizeOf(context).height < 420, bar = low ? 58.0 : 76.0;
    final nav = NavigatorPopHandler(
      onPopWithResult: (_) => shellNav.currentState?.maybePop(),
      child: Navigator(
        key: shellNav,
        observers: [_watch],
        onGenerateRoute: (_) => PageRouteBuilder<void>(pageBuilder: (_, _, _) => const _Places()),
      ),
    );
    Widget body = ListenableBuilder(
      listenable: Listenable.merge([_depth, shellBusy, app.sound, shellTab, stripHeight]),
      builder: (context, _) {
        final top = _depth.value == 0 && !shellBusy.value;
        final sound = app.sound.value, strip = shellBusy.value ? 0.0 : stripHeight.value;
        final adds = top && shellTab.value == 0 && !wide && Motion.of(context).at(Place.add) != null ? 72 : 0;
        WidgetsBinding.instance.addPostFrameCallback((_) => liftNotes(strip + adds + (wide ? (sound == null ? 16 : 88) : (top ? bar + (sound == null ? 12 : 88) : sound == null || shellBusy.value ? 16 : 88))));
        if (wide) {
          return Row(
            children: [
              _Rail(),
              Expanded(
                child: Column(
                  children: [
                    Expanded(child: nav),
                    if (!shellBusy.value) WorkStrip(safe: sound == null, roomy: top && shellTab.value == 0 && !low),
                    if (sound != null) _WideBar(sound),
                  ],
                ),
              ),
            ],
          );
        }
        return Column(
          children: [
            Expanded(
              child: Stack(
                children: [
                  MediaQuery.removePadding(context: context, removeBottom: !top && (sound != null || strip > 0) && !shellBusy.value, child: nav),
                  if (top && sound != null) Positioned(left: 8, right: 8, bottom: 12, child: MiniPlayer(sound)),
                ],
              ),
            ),
            if (!shellBusy.value) WorkStrip(safe: !top && sound == null, roomy: top && shellTab.value == 0 && !low),
            if (top)
              _NavBar()
            else if (sound != null && !shellBusy.value)
              SafeArea(top: false, child: Padding(padding: const EdgeInsets.fromLTRB(8, 4, 8, 8), child: MiniPlayer(sound))),
          ],
        );
      },
    );
    if (Platform.isLinux || Platform.isWindows) {
      body = DropTarget(
        onDragEntered: (_) => setState(() => _dropping = true),
        onDragExited: (_) {
          nookSees.value = null;
          setState(() => _dropping = false);
        },
        onDragUpdated: (d) => nookSees.value = d.globalPosition,
        onDragDone: (d) {
          nookSees.value = null;
          final paths = [for (final f in d.files) f.path];
          setState(() {
            _dropping = false;
            _landed = [for (final p in paths) p.split(RegExp(r'[/\\]')).last];
          });
          importPaths(paths);
        },
        child: Stack(
          children: [
            body,
            // The logo stays free: somebody in it looks after the files.
            Positioned(
              left: wide ? _Rail.width(context) : 0,
              right: 0,
              bottom: 0,
              top: wide ? 0 : 64 + MediaQuery.paddingOf(context).top,
              child: Placed(Place.drop, DropData(over: _dropping, names: _landed, label: t('library.drop'), onGone: () => setState(() => _landed = const [])), plain: (context, d) => d.over ? _plainDrop(context) : const SizedBox()),
            ),
          ],
        ),
      );
    }
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () => shellNav.currentState?.maybePop(),
        const SingleActivator(LogicalKeyboardKey.keyO, control: true): addBooks,
        const SingleActivator(LogicalKeyboardKey.keyF, control: true): () {
          shellNav.currentState?.popUntil((r) => r.isFirst);
          shellTab.value = 0;
          librarySearch.value = true;
        },
        for (var i = 0; i < 4; i++)
          SingleActivator([LogicalKeyboardKey.digit1, LogicalKeyboardKey.digit2, LogicalKeyboardKey.digit3, LogicalKeyboardKey.digit4][i], control: true): () =>
              _go(i),
      },
      child: Focus(
        focusNode: _node,
        autofocus: true,
        onKeyEvent: _key,
        child: SideMenu(key: sideMenu, child: ColoredBox(color: context.c.canvas, child: body)),
      ),
    );
  }
}

/// For pictures of files over the window.
void Function(bool over, List<String> names)? dropDemo;

void goToTab(int i) => _go(i);
void _go(int i) {
  shellNav.currentState?.popUntil((r) => r.isFirst);
  shellTab.value = i;
}

class _Depth extends NavigatorObserver {
  _Depth(this.n);
  final ValueNotifier<int> n;
  void _set(int by) => WidgetsBinding.instance.addPostFrameCallback((_) => n.value += by);
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute != null && route is PageRoute) _set(1);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute != null && route is PageRoute) _set(-1);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PageRoute) _set(-1);
  }
}

class _Places extends StatelessWidget {
  const _Places();
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([shellTab, barPeek]),
    builder: (context, _) {
      final peek = barPeek.value, tab = shellTab.value;
      return PopScope(
      canPop: tab == 0,
      onPopInvokedWithResult: (did, _) {
        if (!did) shellTab.value = 0;
      },
      child: AnimatedOpacity(
        opacity: peek == null ? 1 : .42,
        duration: Duration(milliseconds: Motion.of(context).reduced ? 0 : 160),
        child: IndexedStack(
        index: peek ?? tab,
        children: [
          for (final (i, w) in const [LibraryScreen(), HistoryScreen(), StatsScreen(), MoreScreen()].indexed)
            TickerMode(
              enabled: i == tab,
              child: ExcludeFocus(excluding: i != tab, child: w),
            ),
        ],
      )),
    );
    },
  );
}

/// What one may want from a place without going there first.
List<MenuItem> _quick(int place) {
  final last = (app.lib.titles.where((i) => i.openedAt != null).toList()..sort((a, b) => b.openedAt!.compareTo(a.openedAt!))).take(place == 0 ? 4 : 3);
  return switch (place) {
    0 => [
        for (final i in last) MenuItem(i.title, i.isAudio ? A4Icons.headphones : A4Icons.bookOpen, () => openBook(app.rootContext, i)),
        MenuItem(t('library.addFiles'), A4Icons.plus, addBooks),
      ],
    1 => [
        if (app.lib.titles.any((i) => !i.finished)) ...[
          MenuItem(t('next.title'), A4Icons.bookOpen, () => openNext(shellNav.currentContext!)),
          MenuItem(t('surprise.go'), A4Icons.sparkles, () => openSurprise(shellNav.currentContext!)),
        ],
      ],
    2 => [for (final i in last) MenuItem(i.title, A4Icons.chartLine, () => goTo(BookStatsScreen(id: i.id)))],
    _ => [
        MenuItem(t('settings.incognito'), A4Icons.glasses, () => app.settings.set('incognito', !app.settings.incognito)),
        MenuItem(t('settings.mates.title'), A4Icons.smartphone, () => goTo(const MatesScreen())),
        MenuItem(t('more.settings'), A4Icons.settings, () => goTo(const SettingsScreen())),
      ],
  };
}

class _NavBar extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Container(
    color: context.c.surface2,
    padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
    height: (MediaQuery.sizeOf(context).height < 420 ? 58 : 76) + MediaQuery.paddingOf(context).bottom,
    child: HoldBar(
      places: _places,
      at: shellTab.value,
      onPick: _go,
      quick: _quick,
      height: MediaQuery.sizeOf(context).height < 420 ? 58 : 76,
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Placed(Place.tabs, ChoiceData([for (final (name, icon) in _places) Option(name, icon: icon)], shellTab.value, _go), plain: (context, _) => _plain(context))),
    ),
  );

  Widget _plain(BuildContext context) {
    final c = context.c, low = MediaQuery.sizeOf(context).height < 420;
    return Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (final (i, (name, icon)) in _places.indexed)
            Flexible(
              child: SizedBox(
                width: 88,
                child: Tap(
                  radius: 16,
                  onTap: () => _go(i),
                  label: name,
                  selected: shellTab.value == i,
                  child: SizedBox(
                    height: low ? 58 : 76,
                    child: Column(
                      children: [
                        SizedBox(height: low ? 4 : 12),
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          width: 64,
                          height: low ? 28 : 32,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: shellTab.value == i ? c.accentBox : c.accentBox.withValues(alpha: 0),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: A4Icon(icon, color: shellTab.value == i ? c.onAccentBox : c.text2),
                        ),
                        const SizedBox(height: 4),
                        FittedBox(fit: BoxFit.scaleDown, child: Text(name, maxLines: 1, style: T.labelM.copyWith(color: shellTab.value == i ? c.text : c.text2))),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
  }
}

class _Rail extends StatelessWidget {
  static double width(BuildContext context) => (MediaQuery.sizeOf(context).width >= Gap.expanded ? 216 : 88) + MediaQuery.paddingOf(context).left;

  @override
  Widget build(BuildContext context) {
    final c = context.c, low = MediaQuery.sizeOf(context).height < 520;
    final long = MediaQuery.sizeOf(context).width >= Gap.expanded;
    return Container(
      width: width(context),
      color: c.surface2,
      child: SafeArea(
        right: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: low ? 52 : 72,
              child: Align(
                alignment: long ? Alignment.centerLeft : Alignment.center,
                child: Padding(
                  padding: EdgeInsets.only(left: long ? 28 : 0),
                  child: Nook(home: 1, word: long, scale: long ? .42 : low ? .42 : .5),
                ),
              ),
            ),
            Expanded(child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final (i, (name, icon)) in _places.indexed)
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 12, vertical: long ? 3 : low ? 1 : 4),
                child: Tap(
                  radius: 24,
                  onTap: () => _go(i),
                  label: name,
                  selected: shellTab.value == i,
                  child: long
                      ? Ink(
                          height: 48,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          decoration: BoxDecoration(color: shellTab.value == i ? c.accentBox : null, borderRadius: BorderRadius.circular(24)),
                          child: Row(
                            children: [
                              A4Icon(icon, color: shellTab.value == i ? c.onAccentBox : c.text2),
                              const SizedBox(width: 14),
                              Flexible(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.labelL.copyWith(color: shellTab.value == i ? c.onAccentBox : c.text2))),
                            ],
                          ),
                        )
                      : SizedBox(
                          height: low ? 56 : 60,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                width: 56,
                                height: 32,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(color: shellTab.value == i ? c.accentBox : null, borderRadius: BorderRadius.circular(16)),
                                child: A4Icon(icon, color: shellTab.value == i ? c.onAccentBox : c.text2),
                              ),
                              const SizedBox(height: 4),
                              Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(name, maxLines: 1, style: T.labelM.copyWith(color: shellTab.value == i ? c.text : c.text2)))),
                            ],
                          ),
                        ),
                ),
              ),
            ]))),
            Padding(
              padding: EdgeInsets.all(low ? 6 : 16),
              child: Align(
                alignment: long ? Alignment.centerLeft : Alignment.center,
                child: Placed(
                  Place.add,
                  AddData(t('library.addFiles'), addItems()),
                  plain: (context, d) => long ? A4Button(d.label, addBooks, icon: A4Icons.plus, look: Look.tonal, expand: true) : IconBtn(A4Icons.plus, d.label, addBooks, back: c.accentBox, color: c.onAccentBox),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class MiniPlayer extends StatelessWidget {
  const MiniPlayer(this.sound, {super.key});
  final Sound sound;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: sound,
    builder: (context, _) {
      final c = context.c, item = sound.item;
      if (item == null) return const SizedBox();
      return HoldPlayer(sound, child: Dismissible(
        key: ValueKey(item.id),
        direction: sound.playing ? DismissDirection.none : DismissDirection.horizontal,
        onDismissed: (_) => sound.close(),
        child: Container(
          height: 20 + 44 * grow(context),
          decoration: BoxDecoration(
            color: c.surface3,
            borderRadius: BorderRadius.circular(12),
            boxShadow: const [BoxShadow(color: Color(0x80000000), blurRadius: 16, offset: Offset(0, -4))],
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              Tap(
                label: t('library.openPlayer', {'book': sound.heading, 'place': sound.line}),
                onTap: () => openSound(context, sound),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(
                    children: [
                      Cover(app.lib.titleOf(item), width: 32, radius: 3),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              sound.heading,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: T.titleS.copyWith(color: c.text),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              sound.line,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: T.bodyS.copyWith(color: c.text2),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 108),
                    ],
                  ),
                ),
              ),
              Positioned(
                right: 4,
                top: 8,
                child: Row(
                  children: [
                    IconBtn(A4Icons.rotateCcw, t('common.back'), sound.back),
                    const SizedBox(width: 12),
                    IconBtn(sound.playing ? A4Icons.pause : A4Icons.play, t(sound.playing ? 'common.pause' : 'common.play'), sound.toggle, color: c.listenText),
                  ],
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: sound.part.clamp(0.0, 1.0),
                  child: Container(height: 2, color: c.listen),
                ),
              ),
            ],
          ),
        ),
      ));
    },
  );
}

class _WideBar extends StatelessWidget {
  const _WideBar(this.sound);
  final Sound sound;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: sound,
    builder: (context, _) {
      final c = context.c, item = sound.item;
      if (item == null) return const SizedBox();
      final roomy = MediaQuery.sizeOf(context).width >= 1000;
      return Container(
        height: 76,
        color: c.surface3,
        child: Stack(
          children: [
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Tap(
                    label: t('library.openPlayer', {'book': sound.heading, 'place': sound.line}),
                    onTap: () => openSound(context, sound),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      child: Row(
                        children: [
                          Cover(app.lib.titleOf(item), width: 37, radius: 3),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  sound.heading,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: T.titleS.copyWith(color: c.text),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  sound.line,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: T.bodyS.copyWith(color: c.text2),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                IconBtn(A4Icons.skipBack, t('common.previousChapter'), sound.previousChapter),
                IconBtn(A4Icons.rotateCcw, t('common.back'), sound.back),
                IconBtn(
                  sound.playing ? A4Icons.pause : A4Icons.play,
                  t(sound.playing ? 'common.pause' : 'common.play'),
                  sound.toggle,
                  color: A4Colors.night.inverse,
                  back: c.listen,
                ),
                IconBtn(A4Icons.rotateCw, t('common.forward'), sound.forward),
                IconBtn(A4Icons.skipForward, t('common.nextChapter'), sound.nextChapter),
                if (roomy)
                  Expanded(
                    flex: 3,
                    child: Row(
                      children: [
                        const SizedBox(width: 12),
                        Text(timer(sound.chapterMs), style: T.timer.copyWith(color: c.text2)),
                        Expanded(
                          child: A4Slider(
                            value: sound.part.clamp(0, 1),
                            min: 0,
                            max: 1,
                            listen: true,
                            label: t('library.placeInChapter'),
                            onChanged: (v) => sound.seekInChapter((v * sound.chapterLengthMs).round()),
                          ),
                        ),
                        Text('−${timer(sound.chapterLengthMs - sound.chapterMs)}', style: T.timer.copyWith(color: c.text2)),
                      ],
                    ),
                  ),
                IconBtn(A4Icons.x, t('library.closePlayer'), sound.close),
                const SizedBox(width: 8),
              ],
            ),
            if (!roomy)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: sound.part.clamp(0.0, 1.0),
                  child: Container(height: 2, color: c.listen),
                ),
              ),
          ],
        ),
      );
    },
  );
}

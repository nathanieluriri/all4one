import 'dart:async';
import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/services.dart';

import '../audio/sound.dart';
import '../data/fmt.dart';
import '../data/importer.dart';
import '../data/models.dart';
import '../platform/files.dart';
import '../theme/icon.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'covers.dart';
import 'history_screen.dart';
import 'item_screen.dart';
import 'library_screen.dart';
import 'more_screen.dart';
import 'open.dart';
import 'stats_screen.dart';
import 'widgets.dart';

final shellNav = GlobalKey<NavigatorState>();
final shellTab = ValueNotifier(0);

/// Hides the bottom bars while books are being picked.
final shellBusy = ValueNotifier(false);

bool isWide(BuildContext context) => MediaQuery.sizeOf(context).width >= Gap.wide;

void goTo(Widget page) => shellNav.currentState?.push(MaterialPageRoute<void>(builder: (_) => page));

void goToItem(Item i) => goTo(ItemScreen(id: app.lib.titleOf(i).id));

Future<void> addBooks({bool folder = false}) async {
  final paths = folder ? [?await Files.pickFolder(button: 'Add this folder')] : await Files.pickBooks();
  if (paths.isNotEmpty) await importPaths(paths, move: Files.copies);
}

/// With [open], a single book goes straight to its page.
Future<void> importPaths(List<String> paths, {bool move = false, bool open = false}) async {
  final r = await app.importer.add(paths, move: move);
  if (open && r.failed.isEmpty && r.added.length + r.already.length == 1) {
    await WidgetsBinding.instance.endOfFrame;
    app.navigator.currentState!.popUntil((r) => r.isFirst);
    return openBook(app.rootContext, [...r.added, ...r.already].first);
  }
  final ctx = shellNav.currentContext;
  if (r.failed.isNotEmpty && ctx != null && ctx.mounted) {
    unawaited(
      openDialog<int>(
        ctx,
        '${many(r.failed.length, 'file')} not added',
        (context) => ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .5),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (name, why) in r.failed.take(30)) ...[
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: T.titleS.copyWith(color: context.c.text),
                  ),
                  Text('$why.', style: T.bodyS.copyWith(color: context.c.text2)),
                  const SizedBox(height: 10),
                ],
                if (r.failed.length > 30) Text('and ${r.failed.length - 30} more', style: T.bodyS.copyWith(color: context.c.text3)),
              ],
            ),
          ),
        ),
        [('Close', 0)],
      ),
    );
  }
  if (r.added.isEmpty && r.failed.isEmpty && r.already.isEmpty) {
    showNote('No books, comics or audio in there');
  } else if (r.added.isEmpty && r.already.isNotEmpty) {
    final i = r.already.first;
    showNote(
      r.already.length == 1 ? '${i.title} is already in your library' : 'Those are already in your library',
      action: r.already.length == 1 ? 'Open' : null,
      onAction: () => goToItem(i),
    );
  } else if (r.paired.isNotEmpty) {
    final i = r.paired.first;
    showNote('${i.title}: ebook and audiobook linked', action: 'Open', onAction: () => goToItem(i));
  } else if (r.added.length == 1) {
    showNote('Added ${r.added.first.title}', action: 'Open', onAction: () => goToItem(r.added.first));
  } else if (r.added.isNotEmpty) {
    showNote('Added ${many(r.added.length, 'book')}');
  }
}

const _places = [('Library', A4Icons.libraryBig), ('History', A4Icons.history), ('Stats', A4Icons.chartLine), ('More', A4Icons.ellipsis)];

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  final _depth = ValueNotifier(0);
  late final _watch = _Depth(_depth);
  bool _dropping = false;
  final _node = FocusNode(debugLabel: 'shell');

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_hold);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_hold);
    _node.dispose();
    super.dispose();
  }

  /// Takes the keyboard back when a reader or the player closes.
  void _hold() {
    final now = FocusManager.instance.primaryFocus;
    if (!mounted || now == _node || now is! FocusScopeNode || now.ancestors.contains(_node)) return;
    if (ModalRoute.of(context)?.isCurrent ?? false) _node.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context);
    final nav = NavigatorPopHandler(
      onPopWithResult: (_) => shellNav.currentState?.maybePop(),
      child: Navigator(
        key: shellNav,
        observers: [_watch],
        onGenerateRoute: (_) => PageRouteBuilder<void>(pageBuilder: (_, _, _) => const _Places()),
      ),
    );
    Widget body = ListenableBuilder(
      listenable: Listenable.merge([_depth, shellBusy, app.sound, shellTab]),
      builder: (context, _) {
        final top = _depth.value == 0 && !shellBusy.value;
        final sound = app.sound.value;
        WidgetsBinding.instance.addPostFrameCallback((_) => liftNotes(wide ? (sound == null ? 16 : 88) : (top ? 76 + (sound == null ? 12 : 88) : sound == null || shellBusy.value ? 16 : 88)));
        if (wide) {
          return Row(
            children: [
              _Rail(),
              Expanded(
                child: Column(
                  children: [
                    Expanded(child: nav),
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
                  MediaQuery.removePadding(context: context, removeBottom: !top && sound != null && !shellBusy.value, child: nav),
                  if (top && sound != null) Positioned(left: 8, right: 8, bottom: 12, child: MiniPlayer(sound)),
                ],
              ),
            ),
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
        onDragExited: (_) => setState(() => _dropping = false),
        onDragDone: (d) {
          setState(() => _dropping = false);
          importPaths([for (final f in d.files) f.path]);
        },
        child: Stack(
          children: [
            body,
            if (_dropping)
              Positioned.fill(
                child: IgnorePointer(
                  child: Container(
                    margin: const EdgeInsets.all(12),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: context.c.accentBox.withValues(alpha: .92),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: context.c.accent, width: 2),
                    ),
                    child: Text('Drop to add to your library', style: T.titleL.copyWith(color: context.c.onAccentBox)),
                  ),
                ),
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
        child: ColoredBox(color: context.c.canvas, child: body),
      ),
    );
  }
}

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
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: shellTab,
    builder: (context, tab, _) => PopScope(
      canPop: tab == 0,
      onPopInvokedWithResult: (did, _) {
        if (!did) shellTab.value = 0;
      },
      child: IndexedStack(
        index: tab,
        children: [
          for (final (i, w) in const [LibraryScreen(), HistoryScreen(), StatsScreen(), MoreScreen()].indexed)
            TickerMode(
              enabled: i == tab,
              child: ExcludeFocus(excluding: i != tab, child: w),
            ),
        ],
      ),
    ),
  );
}

class _NavBar extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Container(
    color: context.c.surface2,
    padding: EdgeInsets.fromLTRB(12, 0, 12, MediaQuery.paddingOf(context).bottom),
    height: 76 + MediaQuery.paddingOf(context).bottom,
    child: Placed(Place.tabs, ChoiceData([for (final (name, icon) in _places) Option(name, icon: icon)], shellTab.value, _go), plain: (context, _) => _plain(context)),
  );

  Widget _plain(BuildContext context) {
    final c = context.c;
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
                    height: 76,
                    child: Column(
                      children: [
                        const SizedBox(height: 12),
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          width: 64,
                          height: 32,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: shellTab.value == i ? c.accentBox : c.accentBox.withValues(alpha: 0),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: A4Icon(icon, color: shellTab.value == i ? c.onAccentBox : c.text2),
                        ),
                        const SizedBox(height: 4),
                        Text(name, maxLines: 1, style: T.labelM.copyWith(color: shellTab.value == i ? c.text : c.text2)),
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
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final long = MediaQuery.sizeOf(context).width >= Gap.expanded;
    return Container(
      width: long ? 216 : 88,
      color: c.surface2,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 72,
              child: Align(
                alignment: long ? Alignment.centerLeft : Alignment.center,
                child: Padding(
                  padding: EdgeInsets.only(left: long ? 28 : 0),
                  child: Text(
                    long ? 'all4one' : 'a4o',
                    style: T.headline.copyWith(color: c.text, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ),
            for (final (i, (name, icon)) in _places.indexed)
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 12, vertical: long ? 3 : 4),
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
                              Text(name, style: T.labelL.copyWith(color: shellTab.value == i ? c.onAccentBox : c.text2)),
                            ],
                          ),
                        )
                      : SizedBox(
                          height: 60,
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
                              Text(name, style: T.labelM.copyWith(color: shellTab.value == i ? c.text : c.text2)),
                            ],
                          ),
                        ),
                ),
              ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.all(16),
              child: long
                  ? A4Button('Add files', addBooks, icon: A4Icons.plus, look: Look.tonal, expand: true)
                  : Center(
                      child: IconBtn(A4Icons.plus, 'Add files', addBooks, back: c.accentBox, color: c.onAccentBox),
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
      return Dismissible(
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
                label: 'Open the player: ${sound.heading}, ${sound.line}',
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
                    IconBtn(A4Icons.rotateCcw, 'Back', sound.back),
                    const SizedBox(width: 12),
                    IconBtn(sound.playing ? A4Icons.pause : A4Icons.play, sound.playing ? 'Pause' : 'Play', sound.toggle, color: c.listenText),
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
      );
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
                    label: 'Open the player',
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
                IconBtn(A4Icons.skipBack, 'Previous chapter', sound.previousChapter),
                IconBtn(A4Icons.rotateCcw, 'Back', sound.back),
                IconBtn(
                  sound.playing ? A4Icons.pause : A4Icons.play,
                  sound.playing ? 'Pause' : 'Play',
                  sound.toggle,
                  color: A4Colors.night.inverse,
                  back: c.listen,
                ),
                IconBtn(A4Icons.rotateCw, 'Forward', sound.forward),
                IconBtn(A4Icons.skipForward, 'Next chapter', sound.nextChapter),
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
                            label: 'Place in the chapter',
                            onChanged: (v) => sound.seekInChapter((v * sound.chapterLengthMs).round()),
                          ),
                        ),
                        Text('−${timer(sound.chapterLengthMs - sound.chapterMs)}', style: T.timer.copyWith(color: c.text2)),
                      ],
                    ),
                  ),
                IconBtn(A4Icons.x, 'Close the player', sound.close),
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

/// The strip that shows what is being added.
class ImportStrip extends StatelessWidget {
  const ImportStrip({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ImportState?>(
    valueListenable: app.importer.state,
    builder: (context, s, _) => AnimatedSize(
      duration: const Duration(milliseconds: 180),
      child: s == null
          ? const SizedBox(width: double.infinity)
          : Semantics(
              liveRegion: true,
              child: Container(
                margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                decoration: BoxDecoration(color: context.c.surface2, borderRadius: BorderRadius.circular(12)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            s.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: T.bodyS.copyWith(color: context.c.text2),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text('Adding ${s.done + 1} of ${s.total}', style: T.labelM.copyWith(color: context.c.accent)),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Bar((s.done + .5) / s.total, height: 4),
                  ],
                ),
              ),
            ),
    ),
  );
}

import 'dart:async';
import 'dart:math';

import '../data/fmt.dart';
import '../data/lang.dart';
import '../data/lend.dart';
import '../data/models.dart';
import '../motion/haptics.dart';
import '../motion/style.dart';
import '../theme/icon.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'covers.dart';
import 'library_screen.dart';
import 'open.dart';
import 'shell.dart';
import 'widgets.dart';

/// Whose library is shown. Null for the one of this device.
final shownDevice = ValueNotifier<String?>(null);

void showDevice(String? mate) {
  goToTab(0);
  shownDevice.value = mate;
}

/// Lets the app ask and tell things about books of other devices.
void meetShelves() {
  app.player.source = app.lend.source;
  Cover.missing = (i) {
    if (shownDevice.value case final m?) app.lend.cover(m, i);
  };
  app.lend
    ..room = (() => app.packs.free(app.dir))
    ..onTrouble = showNote
    ..onAsk = (m) async {
      final context = app.navigator.currentContext;
      return context != null && await confirm(context, title: t('far.ask', {'name': m.name}), body: t('far.askBody', {'name': m.name}), yes: t('far.allow'), no: t('common.notNow'));
    }
    ..onKept = ((i) => showNote(t('far.kept', {'book': i.title}), action: t('common.open'), onAction: () => goToItem(i)))
    ..onSounds = ((i) => unawaited(app.tally.count(i)));
}

/// This device and the others, in one slim row. It is only there once there are others.
class DeviceRow extends StatelessWidget {
  const DeviceRow({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([app.mates, shownDevice, app.settings]),
        builder: (context, _) {
          final all = app.mates.all, c = context.c;
          if (all.isEmpty || app.settings.incognito) return const SizedBox();
          Widget pill(String? id, String name, IconPaths icon, {bool? here}) {
            final on = shownDevice.value == id;
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Tap(
                radius: 20,
                selected: on,
                label: here == null ? name : '$name, ${t(here ? 'mates.here' : 'mates.offline')}',
                onTap: () {
                  if (on) return;
                  Haptic.beat();
                  shownDevice.value = id;
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(color: on ? c.accentBox : c.surface2, borderRadius: BorderRadius.circular(20)),
                  child: Row(children: [
                    A4Icon(icon, size: 18, color: on ? c.onAccentBox : c.text2),
                    const SizedBox(width: 8),
                    Text(name, style: T.labelL.copyWith(color: on ? c.onAccentBox : c.text2)),
                    if (here ?? false) ...[const SizedBox(width: 8), Container(width: 7, height: 7, decoration: BoxDecoration(color: c.success, shape: BoxShape.circle))],
                  ]),
                ),
              ),
            );
          }

          return SizedBox(
            height: 40.0 + 12,
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: ListView(scrollDirection: Axis.horizontal, padding: EdgeInsets.fromLTRB(isWide(context) ? 24 : 16, 4, 8, 8), children: [
                pill(null, t('far.here'), isWide(context) ? A4Icons.monitor : A4Icons.smartphone),
                for (final m in all) pill(m.id, m.name, isWide(context) ? A4Icons.smartphone : A4Icons.monitor, here: m.here),
              ]),
            ),
          );
        },
      );
}

/// Shows the library of one device. When it changes, the page shrinks to a device of its own, moves out, and the next
/// one moves in and grows to the full size.
class DeviceSwitch extends StatefulWidget {
  const DeviceSwitch({super.key, required this.builder});
  final Widget Function(BuildContext context, String? device) builder;
  @override
  State<DeviceSwitch> createState() => _DeviceSwitchState();
}

class _DeviceSwitchState extends State<DeviceSwitch> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 620), value: 1);
  String? _now = shownDevice.value, _was;
  bool _right = true;

  @override
  void initState() {
    super.initState();
    shownDevice.addListener(_changed);
    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed) setState(() {});
    });
  }

  @override
  void dispose() {
    shownDevice.removeListener(_changed);
    _c.dispose();
    super.dispose();
  }

  int _place(String? id) => id == null ? -1 : app.mates.all.indexWhere((m) => m.id == id);

  void _changed() {
    if (shownDevice.value == _now) return;
    setState(() {
      _was = _now;
      _now = shownDevice.value;
      _right = _place(_now) > _place(_was);
    });
    Motion.read(context).reduced ? _c.value = 1 : _c.forward(from: 0);
  }

  Widget _page(String? id, double x, double small) {
    final c = context.c;
    return Transform(
      key: ValueKey(id),
      alignment: Alignment.center,
      transform: Matrix4.identity()
        ..setEntry(3, 2, .0009)
        ..translateByDouble(x, 0, 0, 1)
        ..rotateY(small == 0 ? 0 : -x.sign * small * .28)
        ..scaleByDouble(1 - .16 * small, 1 - .16 * small, 1, 1),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: small == 0 ? const BoxDecoration() : BoxDecoration(borderRadius: BorderRadius.circular(30 * small), border: Border.all(color: c.lineStrong, width: 3 * small)),
        child: ClipRRect(borderRadius: BorderRadius.circular(30 * small), clipBehavior: small == 0 ? Clip.none : Clip.antiAlias, child: ColoredBox(color: c.canvas, child: widget.builder(context, id))),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) => AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final k = _c.value, go = _right ? 1 : -1;
            if (k == 1) return _page(_now, 0, 0);
            final small = Curves.easeOut.transform(min(1, min(k, 1 - k) / .32)), way = Curves.easeInOutCubic.transform(((k - .12) / .76).clamp(0, 1)) * box.maxWidth * 1.04;
            return IgnorePointer(
              child: ColoredBox(
                color: context.c.surface,
                child: ClipRect(child: Stack(fit: StackFit.expand, children: [_page(_was, -way * go, small), _page(_now, (box.maxWidth * 1.04 - way) * go, small)])),
              ),
            );
          },
        ),
      );
}

/// The library of another device.
class FarLibrary extends StatefulWidget {
  const FarLibrary(this.mate, {super.key});
  final String mate;
  @override
  State<FarLibrary> createState() => _FarLibraryState();
}

class _FarLibraryState extends State<FarLibrary> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() => app.lend.look(widget.mate));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([app.lend, app.settings]),
        builder: (context, _) {
          final name = app.mates[widget.mate]?.name ?? '', s = app.lend.shelf(widget.mate), names = {'name': name};
          Widget again(String key) => A4Button(t(key), () => app.lend.look(widget.mate), look: Look.tonal);
          if (s != null && s.books.isNotEmpty && const {Reach.open, Reach.asking, Reach.away}.contains(s.reach)) {
            return BookGrid(
              sorted(s.titles, app.settings.librarySort),
              key: PageStorageKey('far ${widget.mate}'),
              onTap: (i) => farBook(context, widget.mate, i),
              onHold: (i) => farBook(context, widget.mate, i),
              head: s.reach == Reach.away ? Padding(padding: const EdgeInsets.fromLTRB(16, 14, 16, 0), child: Text(t('far.away', names), style: T.bodyM.copyWith(color: context.c.text2))) : null,
            );
          }
          return switch (s?.reach ?? Reach.asking) {
            Reach.asking => Empty(A4Icons.smartphone, t('far.asking', names), t('far.askingSub')),
            Reach.refused => Empty(A4Icons.lock, t('far.refused', names), t('far.refusedSub'), action: again('common.tryAgain')),
            Reach.away => Empty(A4Icons.cloudOff, name, t('far.away', names), action: again('common.tryAgain')),
            Reach.old => Empty(A4Icons.download, name, t('far.old', names), action: again('common.tryAgain')),
            Reach.open => Empty(A4Icons.libraryBig, t('far.empty', names), ''),
          };
        },
      );
}

/// What can be done with a book of another device.
Future<void> farBook(BuildContext context, String mate, Item book) => openSheet<void>(context, (_) => _FarBook(mate, book));

class _FarBook extends StatefulWidget {
  const _FarBook(this.mate, this.book);
  final String mate;
  final Item book;
  @override
  State<_FarBook> createState() => _FarBookState();
}

class _FarBookState extends State<_FarBook> {
  Loan? _loan;
  bool _busy = false;

  Future<void> _now(Item i) async {
    setState(() => _busy = true);
    final l = await app.lend.get(widget.mate, i, keep: false);
    if (mounted) setState(() => _loan = l);
    final ok = l != null && (i.isAudio || await app.lend.ready(l));
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return;
    Navigator.pop(context);
    await openBook(app.rootContext, l.item);
  }

  void _copy(Item? sound) {
    Haptic.beat();
    unawaited(app.lend.get(widget.mate, widget.book, keep: true));
    if (sound != null && app.lend.mine(sound) == null) unawaited(app.lend.get(widget.mate, sound, keep: true));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([app.lend, app.lib]),
        builder: (context, _) {
          final c = context.c, i = widget.book, mine = app.lend.mine(i), sound = i.isAudio ? i : app.lend.shelf(widget.mate)?[i.pair];
          final made = (i.extra['spoken'] as num? ?? 0).toDouble(), copying = app.lend.loanOf(widget.mate, i.id);
          final size = i.size + (sound == null || sound == i ? 0 : sound.size);
          return ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(20, 20, 20, 20), children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Cover(i, width: 84),
              const SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Semantics(header: true, child: Text(i.title, maxLines: 3, overflow: TextOverflow.ellipsis, style: T.titleL.copyWith(color: c.text))),
                  if (i.author.isNotEmpty) Text(i.author, maxLines: 2, overflow: TextOverflow.ellipsis, style: T.bodyM.copyWith(color: c.text2)),
                  const SizedBox(height: 8),
                  Text([i.badge, bytes(size), if (i.progress > 0) percent(i.progress)].join(' · '), style: T.bodyS.copyWith(color: c.text3)),
                ]),
              ),
            ]),
            if (made > 0) Padding(padding: const EdgeInsets.only(top: 14), child: Text(t('far.voice', {'percent': percent(made)}), style: T.bodyS.copyWith(color: c.listenText))),
            const SizedBox(height: 18),
            if (mine != null)
              A4Button(t('common.open'), () {
                Navigator.pop(context);
                goToItem(mine);
              }, expand: true)
            else if (_busy || (copying?.keep ?? false)) ...[
              Bar(_loan?.part ?? copying?.part ?? 0, label: i.title),
              const SizedBox(height: 10),
              Text(t('far.coming', {'percent': percent(_loan?.part ?? copying?.part ?? 0)}), style: T.bodyM.copyWith(color: c.text2)),
              if (copying != null) Align(alignment: Alignment.centerRight, child: A4Button(t('far.stop'), () => app.lend.drop(copying), look: Look.text)),
            ] else ...[
              if (!i.isAudio) A4Button(t('far.read'), () => _now(i), icon: A4Icons.bookOpen, expand: true),
              if (sound != null) ...[if (!i.isAudio) const SizedBox(height: 10), A4Button(t('far.listen'), () => _now(sound), icon: A4Icons.headphones, look: i.isAudio ? Look.filled : Look.tonal, expand: true)],
              const SizedBox(height: 10),
              A4Button(t('far.copy'), () => _copy(sound == i ? null : sound), icon: A4Icons.arrowDownToLine, look: Look.tonal, expand: true),
              const SizedBox(height: 12),
              Text(t('far.now'), textAlign: TextAlign.center, style: T.bodyS.copyWith(color: c.text3)),
            ],
          ]);
        },
      );
}

import 'dart:async';
import 'dart:io';

import '../audio/conversions.dart';
import '../audio/packs.dart';
import '../audio/voices.dart' show Engine;
import '../data/fmt.dart';
import '../data/lang.dart';
import '../data/lend.dart';
import '../data/importer.dart';
import '../data/models.dart';
import '../motion/control.dart' show Leaving;
import '../motion/data.dart' show ProgressData;
import '../motion/style.dart';
import '../platform/work.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'convert_screen.dart';
import 'devices.dart';
import 'listening_settings.dart';
import 'open.dart';
import 'pack_sheet.dart';
import 'player_screen.dart';
import 'shell.dart';
import 'widgets.dart';

/// Something that goes on right now, as it is shown to the reader.
typedef Running = ({String what, String how, double? part, VoidCallback stop, Object? about});

/// Everything that goes on, the newest last.
List<Running> running() {
  final books = app.importer.state.value, jobs = Work.jobs.where((j) => !j.stopped).toList();
  return [
    if (books != null && !jobs.any((j) => j.about is Importer))
      (what: t('library.work.adding', {'file': books.name}), how: books.total > 1 ? t('import.bookOf', {'n': books.done + 1, 'all': books.total}) : '', part: (books.done + .5) / books.total, stop: app.importer.stop, about: app.importer),
    for (final j in jobs)
      (
        what: j.label,
        how: [if (j.text.isNotEmpty) j.text, if (j.part != null && j.about is! Pack && j.about is! Importer) percent(j.part!)].join(' · '),
        part: j.part,
        // The second half of a double tap on "Download" stops nothing.
        stop: switch (j.about) { final Pack k => () => app.packs.young(k) ? null : j.stop(), _ => j.stop },
        about: j.about,
      ),
  ];
}

/// Takes the reader to where [r] belongs.
void showRunning(Running r) {
  final context = shellNav.currentContext, about = r.about;
  if (context == null) return;
  switch (about) {
    case Pack() || Engine():
      if (!isAt(ListeningSettings)) goTo(const ListeningSettings());
    case Item() when about.isAudio:
      openAlong(about);
    case Item():
      app.narrator.item?.id == about.id ? openSound(context, app.narrator) : openBook(context, about);
    case Importer():
      goToTab(0);
    case Conversions() || (String(), 'join'):
      if (!isAt(ConvertScreen)) goTo(const ConvertScreen());
    case Loan():
      showDevice(about.mate);
  }
}

/// Opens Read along of [audio], unless that would take another book away that plays.
void openAlong(Item audio) {
  final now = app.sound.value;
  if (now?.item != null && now!.item!.id != audio.id) return goToItem(audio);
  app.use(app.player);
  unawaited(app.player.open(audio, play: false));
  unawaited(openSound(shellNav.currentContext!, app.player, along: true));
}

/// What a job is, how far it is, and Stop.
class RunningLine extends StatelessWidget {
  const RunningLine(this.run, {super.key, this.onTap, this.pad = const EdgeInsets.fromLTRB(16, 8, 4, 8)});
  final Running run;
  final VoidCallback? onTap;
  final EdgeInsets pad;

  @override
  Widget build(BuildContext context) {
    final c = context.c, r = run;
    final words = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
      Text(r.what, maxLines: 2, overflow: TextOverflow.ellipsis, style: T.titleS.copyWith(color: c.text)),
      if (r.how.isNotEmpty) Text(r.how, style: T.bodyS.copyWith(color: c.text2)),
    ]);
    return Row(children: [
      Expanded(
        child: Semantics(
          liveRegion: true,
          container: true,
          // Every new number would be read out loud. The bar has them.
          label: [r.what, ...r.how.split(' · ').where((s) => s.isNotEmpty && !s.contains(RegExp(r'\d')))].join('. '),
          button: onTap != null,
          onTap: onTap,
          excludeSemantics: true,
          child: Tap(onTap: onTap, child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 48), child: Padding(padding: pad, child: words))),
        ),
      ),
      r.about is Conversions
          ? A4Button(t('common.pause'), r.stop, look: Look.text, say: '${t('common.pause')}: ${r.what}')
          : A4Button(t('common.stop'), r.stop, look: Look.text, say: t('library.work.stop', {'what': r.what})),
      const SizedBox(width: 4),
    ]);
  }
}

/// How much room the strip takes, for what floats above it.
final stripHeight = ValueNotifier<double>(0);

/// One slim strip on every main screen for all that goes on. Work of a moment never shows.
class WorkStrip extends StatefulWidget {
  const WorkStrip({super.key, this.safe = false, this.roomy = false});

  /// Whether there is room for the heroes who drink while many books come in.
  final bool roomy;

  /// Whether nothing lies under it that keeps clear of the edge of the screen.
  final bool safe;
  @override
  State<WorkStrip> createState() => _WorkStripState();
}

class _WorkStripState extends State<WorkStrip> {
  late final _all = Listenable.merge([Work.steps, app.importer.state]);
  List<Running> _shown = const [];
  Timer? _turn;
  String _spoken = Lang.code;

  @override
  void initState() {
    super.initState();
    _shown = running();
    _all.addListener(_look);
  }

  @override
  void dispose() {
    _all.removeListener(_look);
    _turn?.cancel();
    super.dispose();
  }

  void _look() {
    final now = running();
    if (now.isEmpty == _shown.isEmpty) {
      _turn?.cancel();
      _turn = null;
      if (now.isNotEmpty) setState(() => _shown = now);
      return;
    }
    // It comes late, and stays a moment for the next chapter that follows at once.
    _turn ??= Timer(Duration(milliseconds: now.isEmpty ? 300 : 500), () {
      _turn = null;
      setState(() => _shown = running());
    });
  }

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [if (widget.roomy) const _Many(), _strip(context)]);

  Widget _strip(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Under a page that covers it, it has no new size yet.
      final box = context.findRenderObject();
      stripHeight.value = _shown.isEmpty || box is! RenderBox || !box.hasSize ? 0 : box.size.height - (widget.safe ? MediaQuery.paddingOf(context).bottom : 0);
    });
    if (_spoken != Lang.code) {
      _spoken = Lang.code;
      _shown = running();
    }
    if (_shown.isEmpty) return const SizedBox(width: double.infinity);
    final c = context.c, one = _shown.length == 1 ? _shown.single : null;
    final part = _shown.map((r) => r.part ?? 0).reduce((a, b) => a + b) / _shown.length;
    void open() => openSheet<void>(context, (_) => const _All());
    return Container(
      color: c.surface2,
      padding: EdgeInsets.only(bottom: widget.safe ? MediaQuery.paddingOf(context).bottom : 0),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Bar(0, listen: part, height: 3, label: one?.what ?? t('library.work.together')),
        one != null
            ? RunningLine(one, onTap: () => showRunning(one))
            : Row(children: [
                Expanded(
                  child: Tap(
                    onTap: open,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(t('library.work.many', {'n': _shown.length}), style: T.titleS.copyWith(color: c.text)),
                        Text(_shown.last.what, style: T.bodyS.copyWith(color: c.text2)),
                      ]),
                    ),
                  ),
                ),
                A4Button(t('common.show'), open, look: Look.text, say: t('library.work.showAll')),
                const SizedBox(width: 4),
              ]),
      ]),
    );
  }
}

/// Ten books or more: a tavern fills up with them.
class _Many extends StatelessWidget {
  const _Many();
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: app.importer.state,
        builder: (context, now, _) {
          final look = Motion.of(context), skin = look.at(Place.import);
          return Leaving(
            // They still raise their cups on it.
            seconds: skin == null || look.reduced ? 0 : skin.leave,
            here: skin != null && (now?.total ?? 0) >= 10,
            builder: (context, leaving) => Container(
              color: context.c.surface2,
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Placed(Place.import, ProgressData(leaving.value ? 1 : now!.done / now.total, label: t('import.adding'), done: t('import.allHere'), height: 142), plain: (_, _) => const SizedBox()),
                ),
              ),
            ),
          );
        },
      );
}

/// All of it, each with its own Stop.
class _All extends StatelessWidget {
  const _All();
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([Work.steps, app.importer.state]),
        builder: (context, _) {
          final all = running();
          return ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [
            SheetTitle(t(all.isEmpty ? 'library.work.done' : 'library.work.title'), sub: all.isEmpty ? null : t(Platform.isAndroid ? 'library.work.goesOn.phone' : 'library.work.goesOn.computer')),
            for (final r in all) ...[
              RunningLine(r, pad: const EdgeInsets.fromLTRB(20, 8, 4, 8), onTap: () {
                Navigator.pop(context);
                showRunning(r);
              }),
              Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 8), child: Bar(0, listen: r.part ?? 0, height: 8, label: r.what, place: Place.progress)),
            ],
            if (all.isEmpty) A4Button(t('common.close'), () => Navigator.pop(context), look: Look.text, expand: true),
          ]);
        },
      );
}

/// What goes on for the audiobook in the player: the words it listens for, or what has to come first.
Running? runningFor(Item audio) {
  final m = app.matcher, p = app.packs;
  if (m.now(audio) case final b?) return (what: b.what, how: t('library.work.chapter', {'n': b.chapter + 1, 'percent': percent(b.part)}), part: b.part, stop: () => m.rest(audio), about: audio);
  for (final k in [if (m.wishes(audio)) Pack.ears, if (m.wants(audio)) Pack.points]) {
    if (p.progress(k) case final s?) return (what: t('library.pack.getting', {'what': k.what}), how: packLine(p.offer(k), s), part: s.whole, stop: () => stopPack(k), about: k);
  }
  return null;
}

/// The same on the pages of that book.
class BookWork extends StatelessWidget {
  const BookWork(this.audio, {super.key, this.pad = EdgeInsets.zero});
  final Item audio;
  final EdgeInsets pad;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([app.matcher, app.packs]),
        builder: (context, _) {
          final r = runningFor(audio);
          if (r == null) return const SizedBox(width: double.infinity);
          return Padding(
            padding: pad,
            child: Container(
              decoration: BoxDecoration(color: context.c.surface2, borderRadius: BorderRadius.circular(12)),
              clipBehavior: Clip.antiAlias,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                RunningLine(r),
                Bar(0, listen: r.part ?? 0, height: 4, label: r.what),
              ]),
            ),
          );
        },
      );
}

/// Tells once how a download ended. Its own sheet does that by itself.
void packEnded(Pack k, bool ok) {
  if (openPacks.contains(k.id)) return;
  final seen = isAt(ListeningSettings) && const {null, AppLifecycleState.resumed}.contains(WidgetsBinding.instance.lifecycleState);
  if (ok) {
    // The strip goes on with what was waiting for it.
    if (const [Pack.ears, Pack.points].contains(k) && app.matcher.wanted) return;
    return tell(t('library.pack.ready', {'what': k.brief}), action: seen ? null : t('common.show'), onAction: () => showRunning((what: '', how: '', part: null, stop: () {}, about: k)));
  }
  // That page says why, with the button for another try.
  if (seen) return;
  app.packs.worthRetry(k)
      ? tell(t('library.pack.failed', {'what': k.brief}), action: t('common.tryAgain'), onAction: () => getPack(k))
      : tell(t('library.pack.failed', {'what': k.brief}), action: t('library.pack.seeWhy'), onAction: () => showRunning((what: '', how: '', part: null, stop: () {}, about: k)));
}

/// Tells how the words of a chapter turned out, unless the reader looks at them.
void wordsEnded(Item audio, int chapter, bool ok) {
  if (alongShows(audio)) return;
  final title = app.lib.titleOf(audio).title, n = chapter + 1;
  tell(t(ok ? 'library.words.ready' : audio.pair == null ? 'library.words.none' : 'library.words.differ', {'n': n}), text: title, action: ok ? t('library.readAlong') : null, onAction: () => openAlong(audio));
}

/// A short note in the app, or a notification while the reader is somewhere else.
void tell(String what, {String text = '', String? action, VoidCallback? onAction}) {
  final here = WidgetsBinding.instance.lifecycleState;
  if (app.live.canTell && here != null && here != AppLifecycleState.resumed) {
    unawaited(app.live.tell(what, text));
  } else {
    showNote(what, action: action, onAction: () {
      app.navigator.currentState!.popUntil((r) => r.isFirst);
      onAction?.call();
    });
  }
}

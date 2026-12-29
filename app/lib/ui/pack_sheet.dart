import 'dart:async';
import 'dart:math';

import '../audio/packs.dart';
import '../data/fmt.dart';
import '../data/lang.dart';
import '../motion/stage.dart' show Calm;
import '../theme/icon.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'widgets.dart';

/// The packs whose sheet is open. It says by itself how they end.
final openPacks = <String>{};

/// Downloads because the reader asked for it, so this is the time to ask for the notification that shows it.
Future<bool> getPack(Pack k) {
  unawaited(app.live.ask());
  return app.packs.download(k);
}

/// The second half of a double tap on "Download" stops nothing.
void stopPack(Pack k) => app.packs.young(k) ? null : app.packs.cancel(k);

/// Makes sure a pack is on the device. Shows what it is and how big it is, and
/// downloads it, together with what else is of use then, only when asked to.
Future<bool> needPack(BuildContext context, Pack pack, {List<Pack> also = const [], required String title, required String body}) async {
  if (app.packs.ready(pack)) return true;
  final all = [pack, ...also.where((k) => !app.packs.ready(k))], ids = {for (final k in all) k.id};
  openPacks.addAll(ids);
  try {
    return await openSheet<bool>(context, (_) => _PackSheet(all, title, body)) ?? false;
  } finally {
    openPacks.removeAll(ids);
  }
}

/// A size that stays on one line.
String tight(int n) => bytes(n).replaceAll(' ', '\u00a0');

/// Shown where a size alone is told: what a download would get, or how much of it is here.
String packSize(Pack k) {
  final of = app.packs.offer(k), kept = app.packs.kept(k);
  if (app.packs.unsure(k)) return '…';
  return kept == 0 ? tight(of.bytes) : kept >= of.bytes ? t('library.pack.allHere') : t('library.pack.partHere', {'size': tight(kept), 'all': tight(of.bytes)});
}

/// The top of a card: what it is, and its button. With large text on a narrow screen the button goes below, so that
/// no word has to break.
class PackHead extends StatelessWidget {
  const PackHead(this.icon, this.name, this.sub, {super.key, this.button});
  final IconPaths icon;
  final String name, sub;
  final Widget? button;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final c = context.c, under = box.maxWidth < 330 * grow(context) - 60;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            A4Icon2(icon, c.listenText),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, style: T.titleM.copyWith(color: c.text)),
                Text(sub, style: T.bodyS.copyWith(color: c.text2)),
              ]),
            ),
            if (button != null && !under) ...[const SizedBox(width: 8), button!],
          ]),
          if (button != null && under) Padding(padding: const EdgeInsets.only(top: 12), child: button),
        ]);
      });
}

/// What the one button of a pack does now.
class PackButton extends StatelessWidget {
  const PackButton(this.pack, {super.key, this.onGet, this.onRemove});
  final Pack pack;
  final VoidCallback? onGet, onRemove;

  @override
  Widget build(BuildContext context) {
    final p = app.packs, k = pack;
    if (p.ready(k)) return A4Button(t('library.pack.remove'), onRemove, look: Look.outline, say: t('library.pack.say.remove', {'what': k.what}));
    if (p.progress(k) != null) return A4Button(t('common.stop'), () => stopPack(k), look: Look.outline, say: t('library.pack.say.stop', {'what': k.what}));
    if (p.error(k) != null) return A4Button(t('common.tryAgain'), () => getPack(k), look: Look.outline, say: t('library.pack.say.tryAgain', {'what': k.what}));
    if (p.kept(k) >= p.offer(k).bytes) return A4Button(t('library.pack.finish'), () => getPack(k), look: Look.outline, say: t('library.pack.say.finish', {'what': k.what}));
    if (p.kept(k) > 0) return A4Button(t('library.pack.goOn'), () => getPack(k), look: Look.outline, say: t('library.pack.say.goOn', {'what': k.what}));
    return A4Button(t('library.pack.get'), onGet ?? () => getPack(k), look: Look.outline, say: t('library.pack.say.get', {'what': k.what}));
  }
}

/// Says out loud what a job is doing, once for every step and not for every number.
class Said extends StatelessWidget {
  const Said(this.words, {super.key, this.child});
  final String words;
  final Widget? child;
  @override
  Widget build(BuildContext context) => Semantics(liveRegion: true, container: true, label: words, child: child == null ? null : ExcludeSemantics(child: child));
}

String _step(Pack k, PackState s) => switch (s.step) {
      PackStep.starting => s.again ? t('library.pack.again') : t('library.pack.getting', {'what': k.what}),
      PackStep.waiting => holdLines[s.hold]!,
      PackStep.downloading => t('library.pack.getting', {'what': k.what}),
      PackStep.checking => t('library.pack.checking'),
      PackStep.unpacking => t('library.pack.unpacking'),
    };

class PackBar extends StatelessWidget {
  const PackBar(this.pack, {super.key});
  final Pack pack;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app.packs,
        builder: (context, _) {
          final v = app.packs.progress(pack);
          if (v == null) return const SizedBox();
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Bar(0, listen: v.whole, place: Place.packs, label: t('library.pack.getting', {'what': pack.what})),
            const SizedBox(height: 8),
            Said(_step(pack, v), child: Text(packLine(app.packs.offer(pack), v), style: T.bodyS.copyWith(color: context.c.text2))),
          ]);
        },
      );
}

/// A line that keeps the room of the longest one, so nothing under it moves away from the finger.
class _Steady extends StatelessWidget {
  const _Steady(this.text, this.said, this.style);
  final String text, said;
  final TextStyle style;
  @override
  Widget build(BuildContext context) => Stack(children: [
        for (final l in ['${holdLines[Hold.busy]} · ${gotOf(100 << 20, 100 << 20)}', holdLines[Hold.signIn]!]) Visibility(visible: false, maintainSize: true, maintainAnimation: true, maintainState: true, child: Text(l, style: style)),
        Said(said, child: Text(text, style: style)),
      ]);
}

/// The size of a download by itself, or a hint that it is being looked up.
String offerSize(Pack k) => app.packs.unsure(k) ? '…' : bytes(app.packs.offer(k).bytes);

class _PackSheet extends StatefulWidget {
  const _PackSheet(this.all, this.title, this.body);

  /// The first is the one that is needed.
  final List<Pack> all;
  final String title, body;
  @override
  State<_PackSheet> createState() => _PackSheetState();
}

class _PackSheetState extends State<_PackSheet> {
  Pack get pack => widget.all.first;

  @override
  void initState() {
    super.initState();
    app.packs.addListener(_look);
    unawaited(app.packs.look(pack));
  }

  @override
  void dispose() {
    app.packs.removeListener(_look);
    super.dispose();
  }

  /// Why nothing was started.
  String? _no;

  // The download may have been started before this sheet was opened.
  void _look() {
    if (!mounted || app.packs.progress(pack) != null) return;
    if (app.packs.ready(pack)) {
      app.packs.removeListener(_look);
      return Navigator.pop(context, true);
    }
    // Without the first the others are of no use.
    if (app.packs.error(pack) != null) widget.all.forEach(app.packs.cancel);
  }

  void _get() {
    setState(() => _no = app.packs.refuse(widget.all));
    if (_no != null) return;
    for (final k in widget.all) {
      unawaited(getPack(k));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app.packs,
        builder: (context, _) {
          final c = context.c, p = app.packs, runs = [for (final k in [pack, ...widget.all]) if (p.progress(k) != null) k], busy = runs.isNotEmpty, error = _no ?? (busy ? null : p.error(pack));
          var all = 0, here = 0, bar = 0.0;
          for (final k in widget.all) {
            final n = p.offer(k).bytes, s = p.progress(k), kept = p.ready(k) ? n : s == null ? p.kept(k) : (n * (s.step.index > PackStep.downloading.index ? 1 : s.part)).round();
            all += n;
            here += kept;
            bar += p.ready(k) ? n : s == null ? kept * .96 : n * s.whole;
          }
          // Of several, one that waits is worth saying, and otherwise the one that is needed.
          final unsure = widget.all.any(p.unsure), now = [for (final k in runs) if (p.progress(k)!.step == PackStep.waiting) k, ...runs, pack].first, state = p.progress(now);
          final soft = T.bodyS.copyWith(color: c.text2);
          final line = unsure
              ? t('library.pack.asking')
              : state == null
              ? here >= all ? t('library.pack.onlyPlace') : here > 0 ? t('library.pack.hereAlready', {'size': bytes(here), 'all': bytes(all)}) : t('library.pack.toGet', {'size': bytes(all), 'room': bytes(p.needs(widget.all))})
              : widget.all.length > 1 && state.step == PackStep.downloading ? gotOf(here, all) : packLine(p.offer(now), state);
          return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Flexible(
              child: ListView(shrinkWrap: true, padding: const EdgeInsets.symmetric(horizontal: 20), children: [
                Text(widget.title, style: T.titleL.copyWith(color: c.text)),
                const SizedBox(height: 12),
                Text(t('library.pack.closeMeanwhile', {'body': widget.body}), style: T.bodyM.copyWith(color: c.text2)),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                // Out of sight it gets its pictures already, so that it is there at the tap.
                Offstage(offstage: !busy, child: Bar(0, listen: min(1, bar / all), place: Place.packs, label: t('library.pack.getting', {'what': pack.what}))),
                if (!busy) Bar(0, listen: min(1, bar / all)),
                const SizedBox(height: 8),
                error != null ? Said(error, child: Text(error, style: T.bodyM.copyWith(color: c.error))) : _Steady(line, state == null ? line : _step(now, state), soft),
                const SizedBox(height: 12),
                // No word of the button may lie over the line above.
                Calm(
                  child: busy
                      ? A4Button(t('library.pack.stopDownload'), () => widget.all.forEach(stopPack), look: Look.outline, expand: true)
                      : A4Button(error != null ? t('common.tryAgain') : here >= all ? t('library.pack.finish') : here > 0 ? t('library.pack.left', {'size': bytes(all - here)}) : unsure ? t('library.pack.get') : t('library.pack.download', {'size': bytes(all)}), _get, expand: true),
                ),
                const SizedBox(height: 8),
                A4Button(t(busy ? 'common.close' : 'library.pack.notNow'), () => Navigator.pop(context, false), look: Look.text, expand: true),
              ]),
            ),
          ]);
        },
      );
}

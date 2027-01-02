import 'dart:async';
import 'dart:io';
import 'dart:math';

import '../audio/conversions.dart';
import '../audio/speech.dart';
import '../audio/tally.dart';
import '../audio/voices.dart';
import '../data/fmt.dart';
import '../data/lang.dart';
import '../data/models.dart';
import '../platform/battery.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'covers.dart';
import 'keep.dart';
import 'settings_screen.dart';
import 'shell.dart';
import 'voice_sheet.dart';
import 'widgets.dart';

bool canConvert(Item i) => i.kind == Kind.ebook || i.kind == Kind.pdf;

/// The voice that reads a book, and its language, when there is room for all of it. What is missing is offered first.
Future<(Voice, String)?> voiceFor(BuildContext context, Item item) async {
  final n = app.narrator, s = (await Script.open(app.lib, item))..hold();
  try {
    if (!context.mounted || !await readyVoice(context, item, s.doc)) return null;
    final c = await n.choiceFor(item, s.doc), v = c.voice;
    if (v == null) return null;
    final need = Conversions.bytesFor(item, v.engine), free = app.packs.free(app.dir);
    if (free != null && need > free - (200 << 20)) {
      showNote(t('convert.full', {'need': bytes(need), 'free': bytes(free)}));
      return null;
    }
    return (v, c.lang);
  } finally {
    await s.drop();
  }
}

/// Puts a book on the list, with the voice that reads it.
Future<void> convertBook(BuildContext context, Item item) async {
  final pick = await voiceFor(context, item);
  if (pick == null) return;
  app.conversions.add(item, pick.$1, pick.$2);
  if (Platform.isAndroid) unawaited(app.live.ask());
}

/// "3 h 10 of about 13 h · 210 MB"
String _sizes(Count c) => [
      if (c.about case final about?) c.whole ? span(c.ms ~/ 1000) : t('convert.time', {'time': span(c.ms ~/ 1000), 'all': span(about ~/ 1000)}),
      if (c.bytes > 0) bytes(c.bytes),
    ].join(' · ');

Future<void> _erase(BuildContext context, Item i, Count c) async {
  if (!await confirm(context, title: t('convert.erase'), body: t('convert.eraseAsk', {'voice': voiceName(c.voice), 'size': bytes(c.bytes)}), yes: t('common.delete'), danger: true)) return;
  await app.conversions.erase(i, c);
}

/// A book on the list, or a voice of a book: how far it is, and what can be done with it.
class ConversionCard extends StatelessWidget {
  const ConversionCard(this.item, {super.key, this.job, this.count, this.titled = true});
  final Item item;
  final Conversion? job;
  final Count? count;
  final bool titled;

  @override
  Widget build(BuildContext context) {
    final c = context.c, j = job, n = count, list = app.conversions, voice = j?.voice.name ?? voiceName(n?.voice);
    final state = j?.trouble?.call() ?? (j == null ? null : j.paused ? t('convert.paused') : null);
    final line = [
      ?state,
      if (n != null && n.whole) t('convert.done') else if (j != null && j.waits) list.line(j) else if (n != null) t('convert.sentences', {'done': whole(n.ready), 'all': whole(n.all)}),
    ].join(' · ');
    final mate = app.mates[j?.mate]?.name;
    final sizes = n == null ? '' : _sizes(n), at = j == null ? -1 : list.list.indexOf(j);
    List<MenuItem> menu() => [
          if (at > 0) MenuItem(t('convert.sooner'), A4Icons.arrowUpDown, () => list.move(at, at - 1)),
          if (j != null) MenuItem(t('convert.takeOff'), A4Icons.x, () => list.remove(j)),
          if (n != null && n.whole) MenuItem(t('join.make'), A4Icons.arrowDownToLine, () => keepSpoken(item, n)),
          if (n != null && n.ready > 0) MenuItem(t('convert.erase'), A4Icons.trash2, () => _erase(context, item, n), danger: true),
        ];
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 10),
      padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
      decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (titled) ...[Cover(item, width: 36, radius: 3), const SizedBox(width: 12)],
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(titled ? item.title : voice, maxLines: 2, overflow: TextOverflow.ellipsis, style: T.titleS.copyWith(color: c.text)),
              if (mate != null) Text(t('mates.make.with', {'name': mate}), style: T.bodyS.copyWith(color: c.accent)),
              if (titled) Text(voice, style: T.bodyS.copyWith(color: c.listenText)),
              const SizedBox(height: 2),
              Text(line, style: T.bodyS.copyWith(color: j?.trouble != null ? c.error : c.text2)),
              if (j != null && j == list.now && list.rest == null) Text(speedLine(j.voice.engine), style: T.bodyS.copyWith(color: c.text3)),
              if (sizes.isNotEmpty) Text(sizes, style: T.bodyS.copyWith(color: c.text3)),
            ]),
          ),
          if (menu().isNotEmpty) MoreBtn(menu),
        ]),
        Padding(padding: const EdgeInsets.fromLTRB(0, 10, 12, 0), child: Bar(0, listen: n?.part ?? 0, label: '${item.title}, $voice')),
        if (j == null ? !(n?.whole ?? true) : !j.done)
          Align(
            alignment: Alignment.centerRight,
            child: j != null && j.waits
                ? A4Button(t('common.pause'), () => list.pause(j, true), look: Look.text, say: '${t('common.pause')}: ${item.title}, $voice')
                : A4Button(t('convert.goOn'), () => j != null ? list.pause(j, false) : _goOn(), look: Look.text, say: '${t('convert.goOn')}: ${item.title}, $voice'),
          ),
      ]),
    );
  }

  Future<void> _goOn() async {
    final v = await app.narrator.choice.byId(count!.voice);
    if (v == null) return showNote(t('convert.noVoice'));
    app.conversions.add(item, v, count!.lang);
  }
}

/// What each voice has made of a book, and the button that makes all of it.
class MadeHere extends StatefulWidget {
  const MadeHere(this.item, {super.key});
  final Item item;
  @override
  State<MadeHere> createState() => _MadeHereState();
}

class _MadeHereState extends State<MadeHere> {
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    if (app.tally.any(widget.item)) unawaited(app.tally.count(widget.item));
  }

  Future<void> _all() async {
    setState(() => _asking = true);
    try {
      await convertBook(context, widget.item);
    } on Object {
      showNote(t('convert.wontOpen'));
    } finally {
      if (mounted) setState(() => _asking = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app.conversions,
        builder: (context, _) {
          final i = widget.item, jobs = app.conversions.list.where((c) => c.item.id == i.id).toList();
          final counts = [for (final c in app.tally.of(i)) if (c.ready > 0 && !jobs.any((j) => j.voice.id == c.voice)) c];
          final busy = app.tally.counting(i) && counts.isEmpty && jobs.isEmpty;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (jobs.isNotEmpty || counts.isNotEmpty || busy) Heading(t('convert.heading')),
            if (busy) Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 12), child: Text(t('convert.counting'), style: T.bodyS.copyWith(color: context.c.text2))),
            for (final j in jobs) ConversionCard(i, key: ValueKey('job ${j.voice.id}'), job: j, count: app.conversions.countOf(j), titled: false),
            for (final c in counts) ConversionCard(i, key: ValueKey('${c.voice} ${c.lang}'), count: c, titled: false),
            if (jobs.isEmpty)
              A4Row(
                t('convert.all'),
                icon: A4Icons.headphones,
                listen: true,
                sub: t('convert.allSub', {'size': bytes(Conversions.bytesFor(i, app.narrator.choice.first))}),
                onTap: _asking ? null : _all,
              ),
          ]);
        },
      );
}

/// What stands beside chapter [n] of [all] about its sound: nothing, a part, or all of it.
String? madeChapter(Item i, int n, int all) {
  final counts = app.tally.of(i);
  if (counts.isEmpty || counts.first.ready == 0) return null;
  // A PDF whose first pages have no title has a chapter more here than in its contents.
  final parts = counts.first.parts, k = n + max<int>(0, parts.length - all);
  if (k >= parts.length || parts[k].$2 == 0) return null;
  return t(parts[k].$2 >= parts[k].$1 ? 'convert.chapter.all' : 'convert.chapter.some');
}

class ConvertScreen extends StatelessWidget {
  const ConvertScreen({super.key});

  @override
  Widget build(BuildContext context) => SettingsPage(t('convert.title'), (context, s) {
        final phone = Platform.isAndroid;
        return [
          ListenableBuilder(
            listenable: app.conversions,
            builder: (context, _) {
              final list = app.conversions.list;
              if (list.isEmpty) return Padding(padding: const EdgeInsets.only(top: 24), child: Empty(A4Icons.headphones, t('convert.empty'), t('convert.emptySub')));
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const SizedBox(height: 8),
                for (final c in list) Tap(key: ValueKey('${c.item.id} ${c.voice.id}'), onTap: () => goToItem(c.item), child: ConversionCard(c.item, job: c, count: app.conversions.countOf(c))),
              ]);
            },
          ),
          Heading(t('convert.rules')),
          A4Row(t('convert.rule.charging'), icon: A4Icons.sparkles, listen: true, on: s.convertCharging, onTap: () => s.set('convertCharging', !s.convertCharging)),
          A4Row(t('convert.rule.night'), icon: A4Icons.moon, listen: true, sub: t('convert.rule.nightSub'), on: s.convertNight, onTap: () => s.set('convertNight', !s.convertNight)),
          if (phone) ...[
            A4Row(t('convert.rule.cool'), icon: A4Icons.flame, listen: true, on: s.convertCool, onTap: () => s.set('convertCool', !s.convertCool)),
            A4Row(t('convert.battery'), icon: A4Icons.settings, sub: t('convert.batterySub'), onTap: Battery.open),
          ],
          foot(context, tHere('convert.foot')),
        ];
      });
}

import 'dart:async';
import 'dart:io';

import 'package:url_launcher/url_launcher.dart';

import '../audio/language.dart';
import '../audio/packs.dart';
import '../audio/speech.dart';
import '../audio/voices.dart';
import '../data/fmt.dart' as f;
import '../data/lang.dart';
import '../data/models.dart';
import '../motion/data.dart' show StepsData, Work, WorkData;
import '../motion/fx.dart' show FxRole;
import '../motion/style.dart' show Motion;
import '../reader/document.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'convert_screen.dart';
import 'pack_sheet.dart';
import 'samples.dart';
import 'shell.dart';
import 'widgets.dart';

String voiceName(String? id) => madeVoices.where((v) => v.id == id).firstOrNull?.name ?? '';

/// "about a minute", "a minute" or "1 min".
enum Say { about, bare, short }

bool soon(Duration d) => d.inMilliseconds < 4000;

/// "about 40 s", "about a minute", "about 1½ min", "about 12 min". Never more than a fifth off.
String about(Duration d, [Say say = Say.about]) {
  final s = d.inMilliseconds / 1000;
  String of(String unit, Object n) => t('voice.time.${say == Say.about ? 'about' : 'bare'}.$unit', {'n': n});
  if (soon(d)) return t(say == Say.short ? 'voice.time.soon' : 'voice.time.few');
  if (s < 6.5) return of('seconds', 5);
  if (s < 9) return of('seconds', 8);
  if (s < 52.5) return of('seconds', (s / 5).round() * 5);
  if (s < 75) return say == Say.short ? of('minutes', 1) : of('minute', 1);
  if (s < 165) return of('minutes', const ['1½', 2, '2½'][(s / 30).round() - 3]);
  if (s < 3600 * 1.5) return of('minutes', (s / 60).round());
  final h = (s / 3600).toStringAsFixed(s < 36000 ? 1 : 0);
  return of('hours', h.endsWith('.0') || !h.contains('.') ? int.parse(h.split('.').first) : h);
}

String _what(Engine e) => t('voice.what.${e.name}');

/// The truth about a voice on this device, once it was tried here.
String speedLine(Engine e) {
  final r = app.narrator.speech.rateOf(e);
  if (r == null) return t('voice.guess.${e.name}');
  final time = about(Duration(milliseconds: 600000 ~/ r));
  return tHere(r < 1 ? 'voice.slower' : 'voice.rate', {'time': time});
}

/// Downloads the voices of [e] when the reader wants to. True once they are here.
Future<bool> getVoices(BuildContext context, Engine e) async {
  if (app.packs.ready(e.pack!)) return true;
  if (e == Engine.world && app.settings.raw('worldTerms') != true) {
    if (!await _terms(context) || !context.mounted) return false;
  }
  return needPack(context, e.pack!, title: e.pack!.name, body: '${_what(e)} ${speedLine(e)} ${t('voice.once')}');
}

/// Supertonic's rules come before its download.
Future<bool> _terms(BuildContext context) async {
  final ok = await openSheet<bool>(
    context,
    (context) => ListView(shrinkWrap: true, padding: const EdgeInsets.symmetric(horizontal: 20), children: [
      Text(t('voice.terms.title'), style: T.titleL.copyWith(color: context.c.text)),
      const SizedBox(height: 12),
      Text(
        t('voice.terms.body'),
        style: T.bodyM.copyWith(color: context.c.text2),
      ),
      const SizedBox(height: 16),
      A4Button(t('voice.terms.agree'), () => Navigator.pop(context, true), expand: true),
      const SizedBox(height: 8),
      A4Button(t('voice.terms.read'), () => launchUrl(Uri.parse('https://huggingface.co/Supertone/supertonic-3/blob/main/LICENSE'), mode: LaunchMode.externalApplication), look: Look.outline, expand: true),
      const SizedBox(height: 8),
      A4Button(t('common.notNow'), () => Navigator.pop(context, false), look: Look.text, expand: true),
    ]),
  );
  if (ok == true) app.settings.set('worldTerms', true);
  return ok ?? false;
}

/// Gets Quick if it isn't here, and lets it read from now on.
Future<bool> useQuick(BuildContext context) async {
  if (!await getVoices(context, Engine.quick)) return false;
  await app.narrator.setVoice(voicesOf(Engine.quick).first);
  return true;
}

/// Downloads a voice again whose files are damaged, and goes on reading.
Future<void> mendVoice(BuildContext context) async {
  final e = Engine.values.where((e) => e.pack != null && e.pack == app.narrator.speech.broken).firstOrNull;
  if (e != null && !await getVoices(context, e)) return;
  await app.narrator.play();
}

/// Sees to it that somebody can read [book] out, and asks once where there is
/// something to choose. False when nothing can speak.
Future<bool> readyVoice(BuildContext context, Item book, Document doc) async {
  final s = app.settings, n = app.narrator, pick = await n.choiceFor(book, doc), has = pick.voice;
  if (!context.mounted) return false;
  if (pick.offerWorld && book.extra['worldAsked'] != true) {
    final get = await _askWorld(context, pick.lang, has);
    if (!context.mounted || get == null) return false;
    if (get && await getVoices(context, Engine.world)) return true;
    if (!context.mounted) return false;
    if (!get) book.extra['worldAsked'] = true;
    if (has == null) return false;
  }
  if (has != null && (has.made || s.raw('voiceAsked') == true)) {
    final rate = n.speech.rateOf(Engine.natural), speed = (book.extra['speed'] as num?)?.toDouble() ?? s.speed;
    if (has.engine == Engine.natural && rate != null && rate < speed && !n.choice.ready(Engine.quick) && s.raw('quickOffered') != true) {
      s.set('quickOffered', true);
      await _offerQuick(context);
    }
    return true;
  }
  final first = n.choice.first;
  for (final e in const [Engine.quick, Engine.natural]) {
    unawaited(app.packs.look(e.pack!));
  }
  final got = await openSheet<Object>(
    context,
    (context) => ListenableBuilder(
      listenable: app.packs,
      builder: (context, _) => ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [
      SheetTitle(t('voice.first.title'), sub: t('voice.first.sub')),
      for (final e in {first, Engine.quick, Engine.natural})
        A4Row(e.pack!.name, icon: A4Icons.audioLines, listen: true, sub: '${_what(e)} ${app.packs.unsure(e.pack!) ? t('voice.offline') : t('voice.sizeOffline', {'size': offerSize(e.pack!)})}', onTap: () => Navigator.pop(context, e)),
      if (has != null) A4Row(tHere('voice.own'), icon: Platform.isAndroid ? A4Icons.smartphone : A4Icons.monitor, listen: true, sub: t('voice.ownNow', {'voice': has.name}), onTap: () => Navigator.pop(context, has)),
    ])),
  );
  if (got == null || !context.mounted) return false;
  if (got is Engine) {
    if (!await firstVoice(context, got)) return false;
    s.set('voice', voicesOf(got).first.id);
  } else if (got is Voice) {
    s.set('voice', got.id);
  }
  s.set('voiceAsked', true);
  return true;
}

Future<bool?> _askWorld(BuildContext context, String lang, Voice? has) => openSheet<bool>(
      context,
      (context) => ListView(shrinkWrap: true, padding: const EdgeInsets.symmetric(horizontal: 20), children: [
        Text(t('voice.world.title', {'language': languageName(lang)}), style: T.titleL.copyWith(color: context.c.text)),
        const SizedBox(height: 12),
        Text(t(has == null ? 'voice.world.body' : 'voice.world.bodyOther', {'language': languageName(lang), 'voice': has?.name ?? ''}), style: T.bodyM.copyWith(color: context.c.text2)),
        const SizedBox(height: 16),
        A4Button(t('voice.world.get', {'size': offerSize(Engine.world.pack!)}), () => Navigator.pop(context, true), look: Look.listen, expand: true),
        const SizedBox(height: 8),
        A4Button(has == null ? t('common.notNow') : t('voice.world.let', {'voice': has.name}), () => Navigator.pop(context, false), look: Look.text, expand: true),
      ]),
    );

Future<void> _offerQuick(BuildContext context) {
  unawaited(app.packs.look(Engine.quick.pack!));
  return openSheet<void>(
      context,
      (sheet) => ListenableBuilder(listenable: app.packs, builder: (_, _) => ListView(shrinkWrap: true, padding: const EdgeInsets.symmetric(horizontal: 20), children: [
        Text(tHere('voice.quick.title'), style: T.titleL.copyWith(color: sheet.c.text)),
        const SizedBox(height: 12),
        Text(t('voice.quick.body'), style: T.bodyM.copyWith(color: sheet.c.text2)),
        const SizedBox(height: 16),
        A4Button(t('voice.quick.get', {'size': offerSize(Engine.quick.pack!)}), () async {
          if (await useQuick(sheet) && sheet.mounted) Navigator.pop(sheet);
        }, look: Look.listen, expand: true),
        const SizedBox(height: 8),
        A4Button(t('voice.quick.keep'), () => Navigator.pop(sheet), look: Look.text, expand: true),
      ])),
    );
}

/// Gets the first voice step by step, until it can read. False when the reader closed it before that.
Future<bool> firstVoice(BuildContext context, Engine e) async {
  if (app.packs.ready(e.pack!)) return true;
  if (Motion.read(context).at(Place.setUp) == null) return getVoices(context, e);
  if (e == Engine.world && app.settings.raw('worldTerms') != true && (!await _terms(context) || !context.mounted)) return false;
  openPacks.add(e.pack!.id);
  try {
    return await openSheet<bool>(context, (_) => _FirstVoice(e)) ?? false;
  } finally {
    openPacks.remove(e.pack!.id);
  }
}

class _FirstVoice extends StatefulWidget {
  const _FirstVoice(this.engine);
  final Engine engine;
  @override
  State<_FirstVoice> createState() => _FirstVoiceState();
}

class _FirstVoiceState extends State<_FirstVoice> {
  late final _all = Listenable.merge([app.packs, app.narrator.speech])..addListener(_look);
  Engine get e => widget.engine;
  String? _no;
  bool _over = false;

  @override
  void initState() {
    super.initState();
    _all;
    _get();
  }

  @override
  void dispose() {
    _all.removeListener(_look);
    super.dispose();
  }

  void _get() {
    _no = app.packs.refuse([e.pack!]);
    if (_no == null && app.packs.progress(e.pack!) == null) unawaited(getPack(e.pack!));
    if (mounted) setState(() {});
  }

  bool get _fitted => app.settings.raw('voiceSpeed.${e.pack!.id}.threads') != null;
  int get _done => !app.packs.ready(e.pack!) ? ((app.packs.progress(e.pack!)?.step.index ?? 0) > PackStep.downloading.index ? 1 : 0) : _fitted ? 4 : 2;

  void _look() {
    if (!mounted) return;
    setState(() {});
    if (_done < 4 || _over) return;
    _over = true;
    // The last switch is still on its way.
    Timer(Duration(milliseconds: Motion.read(context).reduced ? 0 : 2400), () => mounted ? Navigator.pop(context, true) : null);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, k = e.pack!, now = app.packs.progress(k), error = _no ?? (now == null && _done == 0 ? app.packs.error(k) : null);
    final line = error ?? (now != null ? packLine(app.packs.offer(k), now) : _done == 2 ? tHere('voice.fitting') : t('setUp.ready'));
    return ListView(shrinkWrap: true, padding: const EdgeInsets.symmetric(horizontal: 20), children: [
      Text(t('setUp.title', {'voice': voicesOf(e).first.name}), style: T.titleL.copyWith(color: c.text)),
      const SizedBox(height: 4),
      Text(t('voice.once'), style: T.bodyM.copyWith(color: c.text2)),
      const SizedBox(height: 16),
      Center(child: Placed(Place.setUp, StepsData([t('setUp.download'), t('setUp.place'), t('setUp.fit'), t('setUp.read')], _done, failed: error != null, role: FxRole.listen), plain: (_, _) => PackBar(k))),
      const SizedBox(height: 12),
      Said(error ?? '', child: Text(line, textAlign: TextAlign.center, style: T.bodyS.copyWith(color: error == null ? c.text2 : c.error))),
      const SizedBox(height: 12),
      if (error != null) ...[A4Button(t('common.tryAgain'), _get, look: Look.listen, expand: true), const SizedBox(height: 4)],
      A4Button(t(now == null ? 'common.close' : 'library.pack.stopDownload'), () {
        if (now != null) stopPack(k);
        Navigator.pop(context, false);
      }, look: Look.text, expand: true),
    ]);
  }
}

/// What the narrator is at, in a few words.
WorkData _narratorNow(BuildContext context) {
  final n = app.narrator, s = n.speech, name = n.voice?.name ?? '';
  if (n.problem case final p?) return WorkData(Work.failed, p, onTap: () => s.broken == null ? unawaited(n.play()) : unawaited(mendVoice(context)));
  if (s.fitting != null) return WorkData(Work.searching, tHere('voice.fitting'), part: s.fitted);
  if (s.waiting || s.telling) return WorkData(Work.writing, t('voice.now.getting', {'voice': name}), part: s.part);
  if (n.playing) return WorkData(Work.reading, t('voice.now.reading', {'voice': name}));
  if (s.toTheEnd) return WorkData(Work.done, t('voice.here.all'));
  return WorkData(Work.idle, t('voice.now.resting', {'voice': name}));
}

/// One kind of voices: what it is, how fast it is here, and a taste of it.
class VoiceCard extends StatefulWidget {
  const VoiceCard(this.engine, {super.key, this.onRemove});
  final Engine engine;
  final VoidCallback? onRemove;
  @override
  State<VoiceCard> createState() => _VoiceCardState();
}

class _VoiceCardState extends State<VoiceCard> {
  @override
  void initState() {
    super.initState();
    unawaited(app.packs.look(widget.engine.pack!));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([app.packs, app.narrator.speech, Samples.now]),
        builder: (context, _) {
          final c = context.c, e = widget.engine, pack = e.pack!, packs = app.packs, speech = app.narrator.speech;
          final ready = packs.ready(pack), busy = packs.progress(pack) != null, error = packs.error(pack), fitting = speech.fitting == e;
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(12)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                PackHead(A4Icons.audioLines, e.title, ready ? t('voice.here.pack') : packSize(pack), button: ready && widget.onRemove == null ? null : PackButton(pack, onRemove: widget.onRemove, onGet: () => getVoices(context, e))),
                if (busy) Padding(padding: const EdgeInsets.only(top: 12), child: PackBar(pack)),
                if (fitting) Padding(padding: const EdgeInsets.only(top: 12), child: Bar(0, listen: speech.fitted, label: t('voice.fittingShort'))),
                const SizedBox(height: 10),
                if (error != null) Said(error, child: Text(error, style: T.bodyS.copyWith(color: c.error))) else Text(fitting ? tHere('voice.fitting') : '${_what(e)} ${speedLine(e)}', style: T.bodyS.copyWith(color: c.text2)),
                if (!ready) ...[
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final v in voicesOf(e)) _Hear(v),
                  ]),
                ],
              ]),
            ),
          );
        },
      );
}

/// A name that speaks when it is tapped.
class _Hear extends StatelessWidget {
  const _Hear(this.voice);
  final Voice voice;
  @override
  Widget build(BuildContext context) {
    final c = context.c, on = Samples.now.value == voice.id, ink = on ? c.onListenBox : c.text;
    return Tap(
      radius: 16,
      label: on ? t('voice.stop', {'voice': voice.name}) : t('voice.hear', {'voice': voice.name, 'accent': voice.accent}),
      onTap: () => Samples.toggle(voice),
      child: Ink(
        height: 32,
        padding: const EdgeInsets.only(left: 10, right: 14),
        decoration: BoxDecoration(color: on ? c.listenBox : c.surface3, borderRadius: BorderRadius.circular(16)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          A4Icon2(on ? A4Icons.pause : A4Icons.play, on ? c.onListenBox : c.listenText, size: 14),
          const SizedBox(width: 6),
          Text(voice.name, style: T.labelL.copyWith(color: ink)),
        ]),
      ),
    );
  }
}

class VoiceSheet extends StatefulWidget {
  const VoiceSheet({super.key, this.onStop});
  final VoidCallback? onStop;
  @override
  State<VoiceSheet> createState() => _VoiceSheetState();
}

class _VoiceSheetState extends State<VoiceSheet> {
  late final _system = SystemVoices.all();

  @override
  void dispose() {
    unawaited(Samples.stop());
    super.dispose();
  }

  Widget _list(BuildContext context) => A4Row(t('convert.title'), icon: A4Icons.libraryBig, listen: true, sub: t('convert.sub'), chevron: true, onTap: () {
        // It may have been opened from a book, over the page that holds the list.
        Navigator.of(context, rootNavigator: true).popUntil((r) => r.isFirst);
        goTo(const ConvertScreen());
      });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([app.settings, app.packs, app.narrator, Samples.now]),
        builder: (context, _) => FutureBuilder(
          future: Future.wait([_system, app.narrator.choice.english().then((v) => [?v])]),
          builder: (context, snap) {
            final c = context.c, n = app.narrator, now = (n.item != null ? n.voice : snap.data?[1].firstOrNull)?.id, system = snap.data?[0] ?? const [];
            Widget row(Voice v) => A4Row(
                  v.name,
                  sub: v.accent,
                  onTap: () async {
                    await n.setVoice(v);
                    if (n.item == null && v.made && Samples.now.value != v.id) await Samples.toggle(v);
                  },
                  trailing: now == v.id ? A4Icon2(A4Icons.check, c.listenText) : null,
                );
            final all = [n.choice.first, ...const [Engine.quick, Engine.natural, Engine.world].where((e) => e != n.choice.first)];
            final here = all.where(n.choice.ready).toList();
            return ListView(shrinkWrap: true, padding: const EdgeInsets.only(bottom: 12), children: [
              SheetTitle(t('voice.title')),
              if (n.item != null && Motion.of(context).at(Place.narrator) != null)
                ListenableBuilder(
                  listenable: n.speech,
                  builder: (context, _) {
                    // The whole stage where there is room for it, and its foot elsewhere.
                    final w = Placed(Place.narrator, _narratorNow(context), plain: (_, _) => const SizedBox());
                    return Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 8), child: MediaQuery.sizeOf(context).height < 700 ? w : SizedBox(height: 236, child: Center(child: w)));
                  },
                ),
              if (n.item != null) const MoreRow(),
              if (n.item != null) ...[
                MadeHere(n.item!, key: ValueKey('made ${n.item!.id}')),
                if (app.conversions.list.isNotEmpty) _list(context),
              ],
              if (n.item != null && n.voice != null && snap.data != null && n.voice!.id != snap.data![1].firstOrNull?.id && n.voice!.speaks('en'))
                A4Row(t('voice.everyBook', {'voice': n.voice!.name}), icon: A4Icons.libraryBig, listen: true, sub: t('voice.onlyHere', {'title': n.item!.title}), onTap: () => n.setVoice(n.voice!, everywhere: true)),
              for (final e in here) ...[
                Heading(e.title),
                Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 4), child: Text(speedLine(e), style: T.bodyS.copyWith(color: c.text2))),
                for (final v in voicesOf(e)) row(v),
              ],
              if (here.length < all.length) ...[
                Heading(t(here.isEmpty ? 'voice.toDownload' : 'voice.moreVoices')),
                Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 10), child: Text(t('voice.tapName'), style: T.bodyS.copyWith(color: c.text2))),
                for (final e in all)
                  if (!here.contains(e)) VoiceCard(e, key: ValueKey(e)),
              ],
              if (system.isNotEmpty) ...[
                Heading(t('voice.builtIn')),
                for (final v in system) row(v),
              ],
              if (widget.onStop != null) ...[
                const Rule(),
                A4Row(t('voice.stopReading'), icon: A4Icons.x, onTap: () {
                  Navigator.pop(context);
                  widget.onStop!();
                }),
              ],
            ]);
          },
        ),
      );
}

/// "Get more ready", or how far that is.
class MoreRow extends StatelessWidget {
  const MoreRow({super.key});

  static String _here(Speech s) {
    if (s.toTheEnd) return t('voice.here.all');
    final n = s.readyMs ~/ 1000;
    if (n < 60) return n == 0 ? t('voice.here.none') : t('voice.here.seconds', {'n': n});
    return t('voice.here.minutes', {'n': s.minutes});
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app.narrator.speech,
        builder: (context, _) {
          final s = app.narrator.speech, m = s.more;
          return A4Row(
            t(m == null ? 'voice.more.title' : 'voice.more.going'),
            icon: A4Icons.arrowDownToLine,
            listen: true,
            sub: m == null ? _here(s) : m.waits ? tHere('voice.more.waits') : tHere('voice.more.how', {'percent': (m.part * 100).floor()}),
            onTap: m == null ? () => openSheet<void>(context, (_) => const MoreSheet()) : null,
            trailing: m == null ? null : A4Button(t('common.stop'), s.stopMore, look: Look.outline),
          );
        },
      );
}

String roomName(int mb) => mb < 1000 ? t('voice.size.mb', {'n': mb}) : t('voice.size.gb', {'n': mb ~/ 1000});

class MoreSheet extends StatelessWidget {
  const MoreSheet({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([app.narrator.speech, app.settings]),
        builder: (context, _) {
          final s = app.narrator.speech;
          return ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [
            SheetTitle(t('voice.more.title'), sub: t('voice.more.sub')),
            // The whole book has a list of its own, which also outlives a restart.
            for (final x in s.costs().where((x) => x.what != More.book))
              () {
                final room = s.roomFor(x), grows = room != null && room > app.settings.speechRoom;
                return A4Row(
                  t('voice.more.${x.what.name}'),
                  icon: x.what == More.chapter ? A4Icons.bookmark : A4Icons.timer,
                  listen: true,
                  dim: room == null,
                  sub: t(room == null ? 'voice.more.tooMuch' : 'voice.more.cost${x.time == null ? '' : 'Time'}${grows ? 'Grows' : ''}', {
                    'size': f.bytes(x.bytes),
                    'most': roomName(2000),
                    'speech': f.span(x.ms ~/ 1000),
                    if (x.time != null) 'time': about(x.time!),
                    if (room != null) 'space': roomName(room),
                  }),
                  onTap: room == null
                      ? null
                      : () {
                          Navigator.pop(context);
                          unawaited(s.getMore(x.what));
                        },
                );
              }(),
          ]);
        },
      );
}

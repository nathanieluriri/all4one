import 'dart:async';
import 'dart:io';

import 'package:url_launcher/url_launcher.dart';

import '../audio/language.dart';
import '../audio/speech.dart';
import '../audio/voice_choice.dart';
import '../audio/voices.dart';
import '../data/fmt.dart' as f;
import '../data/models.dart';
import '../reader/document.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'pack_sheet.dart';
import 'samples.dart';
import 'widgets.dart';

String voiceName(String? id) => madeVoices.where((v) => v.id == id).firstOrNull?.name ?? '';

/// What people call the thing they hold.
final device = Platform.isAndroid ? 'phone' : 'computer';

/// What becomes of a job when the reader does something else. A computer ends it with the app.
final goesOn = Platform.isAndroid ? 'goes on when you leave the app' : 'goes on while the app is open';

/// "about 40 s", "about a minute", "about 1½ min", "about 12 min". Never more than a fifth off.
String about(Duration d) {
  final s = d.inMilliseconds / 1000;
  if (s < 4) return 'a few seconds';
  if (s < 6.5) return 'about 5 s';
  if (s < 9) return 'about 8 s';
  if (s < 52.5) return 'about ${(s / 5).round() * 5} s';
  if (s < 75) return 'about a minute';
  if (s < 165) return 'about ${const ['1½', '2', '2½'][(s / 30).round() - 3]} min';
  if (s < 3600 * 1.5) return 'about ${(s / 60).round()} min';
  return 'about ${(s / 3600).toStringAsFixed(s < 36000 ? 1 : 0).replaceAll('.0', '')} h';
}

const _what = {
  Engine.quick: 'Eight clear English voices. Small, and ready soonest.',
  Engine.natural: 'Twelve English voices, the most like people.',
  Engine.world: 'Ten voices that speak 31 languages.',
};

/// The truth about a voice on this device, once it was tried here.
String speedLine(Engine e) {
  final r = app.narrator.speech.rateOf(e);
  if (r == null) return const {Engine.quick: 'About 5 times faster than Natural.', Engine.natural: 'Likes a computer or a strong phone.', Engine.world: 'About 3 times faster than Natural.'}[e]!;
  final time = about(Duration(milliseconds: 600000 ~/ r));
  return r < 1 ? 'Slower than it reads: 10 minutes gets ready in $time on this $device.' : '10 minutes gets ready in $time on this $device.';
}

/// Downloads the voices of [e] when the reader wants to. True once they are here.
Future<bool> getVoices(BuildContext context, Engine e) async {
  if (app.packs.ready(e.pack!)) return true;
  if (e == Engine.world && app.settings.raw('worldTerms') != true) {
    if (!await _terms(context) || !context.mounted) return false;
  }
  return needPack(context, e.pack!, title: '${e.title} voices', body: '${_what[e]} ${speedLine(e)} You download them once, then they work offline and cost nothing per book.');
}

/// Supertonic's rules come before its download.
Future<bool> _terms(BuildContext context) async {
  final ok = await openSheet<bool>(
    context,
    (context) => ListView(shrinkWrap: true, padding: const EdgeInsets.symmetric(horizontal: 20), children: [
      Text('Rules for Worldwide', style: T.titleL.copyWith(color: context.c.text)),
      const SizedBox(height: 12),
      Text(
        'These voices are Supertonic 3 by Supertone. They are free to use, with a few rules (the OpenRAIL-M licence). In short: don\'t use them to break the law, to hurt or trick people, to pretend to be somebody, to harass or discriminate, or to give medical advice.\n\nListening to your books is fine. The full text is what counts.',
        style: T.bodyM.copyWith(color: context.c.text2),
      ),
      const SizedBox(height: 16),
      A4Button('Agree and go on', () => Navigator.pop(context, true), expand: true),
      const SizedBox(height: 8),
      A4Button('Read the full rules', () => launchUrl(Uri.parse('https://huggingface.co/Supertone/supertonic-3/blob/main/LICENSE'), mode: LaunchMode.externalApplication), look: Look.outline, expand: true),
      const SizedBox(height: 8),
      A4Button('Not now', () => Navigator.pop(context, false), look: Look.text, expand: true),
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
  final s = app.settings, n = app.narrator, pick = await n.choice.forLanguage(await languageOf(book, doc)), has = pick.voice;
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
  final got = await openSheet<Object>(
    context,
    (context) => ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [
      const SheetTitle('Who should read to you?', sub: 'You can change this at any time.'),
      for (final e in {first, Engine.quick, Engine.natural})
        A4Row('${e.title} voices', icon: A4Icons.audioLines, listen: true, sub: '${_what[e]} ${f.bytes(app.packs.offer(e.pack!).bytes)}, works offline', onTap: () => Navigator.pop(context, e)),
      if (has != null) A4Row('This $device\'s own voice', icon: Platform.isAndroid ? A4Icons.smartphone : A4Icons.monitor, listen: true, sub: '${has.name}. Ready now', onTap: () => Navigator.pop(context, has)),
    ]),
  );
  if (got == null || !context.mounted) return false;
  if (got is Engine) {
    if (!await getVoices(context, got)) return false;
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
        Text('This book is in ${languageName(lang)}', style: T.titleL.copyWith(color: context.c.text)),
        const SizedBox(height: 12),
        Text('The Worldwide voices speak ${languageName(lang)}. ${has == null ? '' : '${has.name} would read it as if it were English.'}'.trim(), style: T.bodyM.copyWith(color: context.c.text2)),
        const SizedBox(height: 16),
        A4Button('Get Worldwide · ${f.bytes(app.packs.offer(Engine.world.pack!).bytes)}', () => Navigator.pop(context, true), look: Look.listen, expand: true),
        const SizedBox(height: 8),
        A4Button(has == null ? 'Not now' : 'Let ${has.name} read it', () => Navigator.pop(context, false), look: Look.text, expand: true),
      ]),
    );

Future<void> _offerQuick(BuildContext context) => openSheet<void>(
      context,
      (sheet) => ListView(shrinkWrap: true, padding: const EdgeInsets.symmetric(horizontal: 20), children: [
        Text('Natural is slow on this $device', style: T.titleL.copyWith(color: sheet.c.text)),
        const SizedBox(height: 12),
        Text('It makes speech slower than it reads, so it has to stop and catch up. Quick is about 5 times faster, and just as clear. You can always come back.', style: T.bodyM.copyWith(color: sheet.c.text2)),
        const SizedBox(height: 16),
        A4Button('Try Quick · ${f.bytes(app.packs.offer(Engine.quick.pack!).bytes)}', () async {
          if (await useQuick(sheet) && sheet.mounted) Navigator.pop(sheet);
        }, look: Look.listen, expand: true),
        const SizedBox(height: 8),
        A4Button('Keep Natural', () => Navigator.pop(sheet), look: Look.text, expand: true),
      ]),
    );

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
                PackHead(A4Icons.audioLines, e.title, ready ? 'Downloaded · works offline' : packSize(pack), button: ready && widget.onRemove == null ? null : PackButton(pack, onRemove: widget.onRemove, onGet: () => getVoices(context, e))),
                if (busy) Padding(padding: const EdgeInsets.only(top: 12), child: PackBar(pack)),
                if (fitting) Padding(padding: const EdgeInsets.only(top: 12), child: Bar(0, listen: speech.fitted, label: 'Fitting the voice')),
                const SizedBox(height: 10),
                if (error != null) Said(error, child: Text(error, style: T.bodyS.copyWith(color: c.error))) else Text(fitting ? 'Fitting the voice to this $device' : '${_what[e]} ${speedLine(e)}', style: T.bodyS.copyWith(color: c.text2)),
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
      label: on ? 'Stop ${voice.name}' : 'Hear ${voice.name}, ${voice.accent}',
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
              const SheetTitle('Voice'),
              if (n.item != null) const MoreRow(),
              for (final e in here) ...[
                Heading(e.title),
                Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 4), child: Text(speedLine(e), style: T.bodyS.copyWith(color: c.text2))),
                for (final v in voicesOf(e)) row(v),
              ],
              if (here.length < all.length) ...[
                Heading(here.isEmpty ? 'Voices to download' : 'More voices'),
                Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 10), child: Text('Tap a name to hear it.', style: T.bodyS.copyWith(color: c.text2))),
                for (final e in all)
                  if (!here.contains(e)) VoiceCard(e, key: ValueKey(e)),
              ],
              if (system.isNotEmpty) ...[
                const Heading('Built into this device'),
                for (final v in system) row(v),
              ],
              if (widget.onStop != null) ...[
                const Rule(),
                A4Row('Stop reading aloud', icon: A4Icons.x, onTap: () {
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
    if (s.toTheEnd) return 'The rest of the book is ready from here';
    final n = s.readyMs ~/ 1000;
    if (n < 60) return n == 0 ? 'Nothing is ready from here yet' : '${f.many(n, 'second')} ${n == 1 ? 'is' : 'are'} ready from here';
    return '${s.minutes} min ${s.minutes == 1 ? 'is' : 'are'} ready from here';
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app.narrator.speech,
        builder: (context, _) {
          final s = app.narrator.speech, m = s.more;
          return A4Row(
            m == null ? 'Get more ready' : 'Getting more ready',
            icon: A4Icons.arrowDownToLine,
            listen: true,
            sub: m == null ? _here(s) : m.waits ? 'Waits until the $device is charging' : '${(m.part * 100).floor()} % · $goesOn',
            onTap: m == null ? () => openSheet<void>(context, (_) => const MoreSheet()) : null,
            trailing: m == null ? null : A4Button('Stop', s.stopMore, look: Look.outline),
          );
        },
      );
}

const _more = {More.chapter: 'This chapter', More.hours: 'The next 3 hours', More.book: 'The whole book'};
String roomName(int mb) => mb < 1000 ? '$mb MB' : '${mb ~/ 1000} GB';

class MoreSheet extends StatelessWidget {
  const MoreSheet({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([app.narrator.speech, app.settings]),
        builder: (context, _) {
          final s = app.narrator.speech;
          return ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [
            const SheetTitle('Get more ready', sub: 'For a flight, a night or a walk without your charger.'),
            for (final x in s.costs())
              () {
                final room = s.roomFor(x), grows = room != null && room > app.settings.speechRoom;
                final size = 'about ${f.bytes(x.bytes)}', time = x.time == null ? '' : ', ${about(x.time!)}';
                return A4Row(
                  _more[x.what]!,
                  icon: x.what == More.book ? A4Icons.bookOpen : x.what == More.chapter ? A4Icons.bookmark : A4Icons.timer,
                  listen: true,
                  dim: room == null,
                  sub: room == null ? '$size. That is more than the 2 GB that can be kept' : '${f.span(x.ms ~/ 1000)} of speech, $size$time${grows ? '. This raises the space for speech to ${roomName(room)}' : ''}',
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

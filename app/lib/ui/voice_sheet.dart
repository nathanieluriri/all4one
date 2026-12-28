import '../audio/packs.dart';
import '../audio/voices.dart';
import '../data/fmt.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'pack_sheet.dart';
import 'widgets.dart';

String voiceName(String id) => naturalVoices.where((v) => v.id == id).firstOrNull?.name ?? '';

Future<bool> getNaturalVoices(BuildContext context) => needPack(context, Pack.voices,
    title: 'Natural voices',
    body: 'Twelve English voices that sound like people. They are downloaded once and then work offline, so narration costs nothing per book. Slower phones may do better with their built-in voices.');

/// Asks once how books should be read out. False when nothing can speak.
Future<bool> readyVoice(BuildContext context) async {
  final has = await app.narrator.pickVoice();
  if (has != null && (has.natural || app.settings.raw('voiceAsked') == true)) return true;
  if (!context.mounted) return false;
  if (has == null) return getNaturalVoices(context);
  final pick = await openSheet<String>(
    context,
    (context) => ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [
      const SheetTitle('Who should read to you?'),
      A4Row('Natural voices', icon: A4Icons.audioLines, listen: true, sub: app.packs.ready(Pack.voices) ? 'Twelve English voices. Ready now' : 'Download once, ${bytes(Pack.voices.bytes)}. Works offline, English only', onTap: () => Navigator.pop(context, 'natural')),
      A4Row('This device\'s voice', icon: A4Icons.smartphone, listen: true, sub: '${has.name}. Ready now', onTap: () => Navigator.pop(context, 'system')),
    ]),
  );
  if (pick == null || !context.mounted) return false;
  if (pick == 'natural') {
    if (!await getNaturalVoices(context)) return false;
    app.settings.set('naturalAnyway', true);
  } else {
    app.settings.set('voice', has.id);
  }
  app.settings.set('voiceAsked', true);
  return true;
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
  Widget build(BuildContext context) => FutureBuilder(
        future: _system,
        builder: (context, snap) => ListenableBuilder(
          listenable: Listenable.merge([app.settings, app.packs]),
          builder: (context, _) {
            final c = context.c, ready = app.packs.ready(Pack.voices), now = app.settings.voice;
            Widget row(Voice v) => A4Row(
                  v.name,
                  sub: v.accent,
                  onTap: () => app.narrator.setVoice(v),
                  trailing: now == v.id ? A4Icon2(A4Icons.check, c.listenText) : null,
                );
            return ListView(shrinkWrap: true, padding: const EdgeInsets.only(bottom: 12), children: [
              const SheetTitle('Voice'),
              if (ready)
                for (final v in naturalVoices) row(v)
              else
                A4Row('Get natural voices', icon: A4Icons.audioLines, listen: true, sub: 'Download once, ${bytes(Pack.voices.bytes)}', onTap: () => getNaturalVoices(context)),
              if (snap.data?.isNotEmpty ?? false) ...[
                const Heading('Built into this device'),
                for (final v in snap.data!) row(v),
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

import 'dart:io';

import '../audio/packs.dart';
import '../audio/voices.dart';
import '../data/fmt.dart';
import '../data/settings.dart';
import '../theme/icon.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'buddies.dart';
import 'pack_sheet.dart';
import 'player_screen.dart' show SoundSheet;
import 'settings_screen.dart';
import 'voice_sheet.dart';
import 'widgets.dart';

const _sleeps = {'off': 'Off', 'chapter': 'End of chapter', '15': '15 minutes', '30': '30 minutes', '45': '45 minutes', '60': '60 minutes'};
const _sizes = {'small': 'Small', 'medium': 'Medium', 'large': 'Large'};

class ListeningSettings extends StatelessWidget {
  const ListeningSettings({super.key});

  Future<void> _remove(BuildContext context, Pack p, String what) async {
    if (await confirm(context, title: 'Remove $what?', body: 'This frees ${bytes(p.bytes)}. You can download it again.', yes: 'Remove')) {
      if (p == Pack.voices) {
        await app.narrator.close();
        await app.narrator.speaker.free();
      } else if (p == Pack.ears) {
        app.matcher.stopAll();
        await app.matcher.ears.free();
      }
      await app.packs.remove(p);
    }
  }

  @override
  Widget build(BuildContext context) => SettingsPage('Listening', (context, s) {
        final c = context.c, android = Platform.isAndroid;
        Widget pack(Pack p, IconPaths icon, String kind, String body) => Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(12)),
                child: ListenableBuilder(
                  listenable: app.packs,
                  builder: (context, _) {
                    final ready = app.packs.ready(p), busy = app.packs.progress(p) != null, error = app.packs.error(p);
                    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        A4Icon2(icon, c.listenText, size: 24),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(p.name, style: T.titleM.copyWith(color: c.text)),
                            Text('$kind · ${ready ? 'downloaded · ' : ''}${bytes(p.bytes)}', style: T.bodyS.copyWith(color: c.text2)),
                          ]),
                        ),
                        const SizedBox(width: 8),
                        A4Button(ready ? 'Remove' : busy ? 'Stop' : error != null ? 'Try again' : 'Get', () => ready ? _remove(context, p, p.name.toLowerCase()) : busy ? app.packs.cancel(p) : app.packs.download(p), look: Look.outline),
                      ]),
                      if (busy) Padding(padding: const EdgeInsets.only(top: 12), child: PackBar(p)),
                      const SizedBox(height: 10),
                      Text(error ?? body, style: T.bodyS.copyWith(color: error != null ? c.error : c.text2)),
                    ]);
                  },
                ),
              ),
            );
        final voice = naturalVoices.where((v) => v.id == s.voice).firstOrNull;
        return [
          const Heading('Narration · on this device'),
          pack(Pack.voices, A4Icons.audioLines, 'Kokoro model',
              'Speech is made on your ${android ? 'phone' : 'computer'}, so narration costs nothing per book and works offline. ${android ? 'Slower phones use the built-in voices.' : 'Slower computers can use the built-in voices.'}'),
          FutureBuilder(
            future: SystemVoices.all(),
            builder: (context, all) {
              final system = all.data?.where((v) => v.id == s.voice).firstOrNull;
              return A4Row('Voice', icon: A4Icons.audioLines, listen: true, sub: (system ?? voice)?.accent ?? 'US English', value: (system ?? voice)?.name ?? 'Heart', onTap: () => openSheet<void>(context, (_) => const VoiceSheet(), tall: true));
            },
          ),
          A4Row(android ? 'Use phone voices on slower devices' : 'Use built-in voices when it\'s slow', icon: android ? A4Icons.smartphone : A4Icons.monitor,
              sub: android ? 'Keeps narration smooth on older phones' : 'Keeps narration smooth on older computers', on: s.systemVoiceOnSlow, onTap: () => s.set('systemVoiceOnSlow', !s.systemVoiceOnSlow)),
          A4Row('Default speed', icon: A4Icons.gauge, value: speed(s.speed), onTap: () async {
            final v = await pickOne(context, 'Default speed', {for (final x in const [.8, .9, 1.0, 1.1, 1.2, 1.3, 1.5, 1.75, 2.0, 2.5, 3.0]) x: speed(x)}, s.speed, sub: 'For books you haven\'t changed yourself');
            if (v != null) s.set('speed', v);
          }),
          A4Row('Sleep timer', icon: A4Icons.timer, value: _sleeps[s.sleep], onTap: () async {
            final v = await pickOne(context, 'Sleep timer', _sleeps, s.sleep, sub: 'Set each time you start listening');
            if (v != null) s.set('sleep', v);
          }),
          A4Row('Skip back', icon: A4Icons.rotateCcw, value: '${s.skipBack} seconds', onTap: () async {
            final v = await pickOne(context, 'Skip back', const {5: '5 seconds', 10: '10 seconds', 15: '15 seconds', 30: '30 seconds'}, s.skipBack);
            if (v != null) s.set('skipBack', v);
          }),
          A4Row('Skip forward', icon: A4Icons.rotateCw, value: '${s.skipForward} seconds', onTap: () async {
            final v = await pickOne(context, 'Skip forward', const {10: '10 seconds', 15: '15 seconds', 30: '30 seconds', 45: '45 seconds', 60: '60 seconds'}, s.skipForward);
            if (v != null) s.set('skipForward', v);
          }),
          A4Row('Skip silence', icon: A4Icons.volume2, sub: 'Runs through long pauses in audiobooks', on: s.skipSilence, onTap: () => app.player.item != null ? openSheet<void>(context, (_) => const SoundSheet()) : s.set('skipSilence', !s.skipSilence)),
          const Heading('Reading buddy'),
          ...buddyRows(context, s),
          const Heading('Read along'),
          pack(Pack.ears, A4Icons.bookOpenText, 'Speech model', 'Listens to an audiobook to time each word for Read along, or to write the words down when there is no ebook. English only.'),
          pack(Pack.points, A4Icons.type, 'Text model', 'Puts capital letters, commas and full stops into the text that was written from a recording. English only.'),
        ];
      });
}

List<Widget> buddyRows(BuildContext context, Settings s) => [
          const BuddyPicker(),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
            child: Text('Silk, Inko and Lumen are free. Pip and Tako come with Pro.', style: T.bodyS.copyWith(color: context.c.text2)),
          ),
          A4Row('Show the buddy', on: s.buddyOn, onTap: () => s.set('buddyOn', !s.buddyOn)),
          A4Row('Size', value: _sizes[s.buddySize], onTap: () async {
            final v = await pickOne(context, 'Size', _sizes, s.buddySize);
            if (v != null) s.set('buddySize', v);
          }),
          A4Row('Follow Reduce motion', sub: 'When your device asks for less motion, the buddy stays at the start of the line', on: s.buddyReduceMotion, onTap: () => s.set('buddyReduceMotion', !s.buddyReduceMotion)),
        ];

/// The buddies over the player or a page, so a new one shows there at once.
Future<void> openBuddies(BuildContext context) => openSheet<void>(
      context,
      (_) => ListenableBuilder(
        listenable: app.settings,
        builder: (context, _) => ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [const SheetTitle('Reading buddy'), ...buddyRows(context, app.settings)]),
      ),
      tall: true,
    );

class BuddySettings extends StatelessWidget {
  const BuddySettings({super.key});
  @override
  Widget build(BuildContext context) => SettingsPage('Reading buddy', (context, s) => [const SizedBox(height: 8), ...buddyRows(context, s)]);
}

import 'dart:io';

import '../audio/packs.dart';
import '../audio/voices.dart';
import '../data/fmt.dart';
import '../data/lang.dart';
import '../data/settings.dart';
import '../theme/icon.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'convert_screen.dart';
import 'buddies.dart';
import 'pack_sheet.dart';
import 'player_screen.dart' show SoundSheet;
import 'say_sheet.dart' show SaidWords;
import 'settings_screen.dart';
import 'voice_sheet.dart';
import 'shell.dart';
import 'widgets.dart';

String _minutes(int n) => t('common.minutes', {'n': n});
String _seconds(int n) => t('common.seconds', {'n': n});
Map<String, String> get _sleeps => {'off': t('common.off'), 'chapter': t('settings.listening.sleepChapter'), for (final n in const [15, 30, 45, 60]) '$n': _minutes(n)};
Map<String, String> get _aheads => {'safe': t('settings.listening.aheadSafe'), for (final n in const [2, 5, 10, 20, 30]) '$n': _minutes(n)};
Map<String, String> get _sizes => {for (final s in const ['small', 'medium', 'large']) s: t('settings.size.$s')};

class ListeningSettings extends StatelessWidget {
  const ListeningSettings({super.key});

  Future<void> _remove(BuildContext context, Pack p) async {
    final size = await app.packs.size(p);
    if (!context.mounted) return;
    if (!await confirm(context, title: t(p == Pack.points || p == Pack.ears ? 'settings.listening.remove' : 'settings.listening.removeVoices', {'pack': p.what}), body: t(p == Pack.points ? 'settings.listening.removePoints' : p == Pack.ears ? 'settings.listening.removeEars' : 'settings.listening.removeBody', {'size': bytes(size)}), yes: t('common.remove'))) return;
    if (p == Pack.ears) {
      app.matcher.stopAll();
      await app.matcher.ears.free();
    } else {
      if (app.narrator.voice?.engine.pack == p) await app.narrator.close();
      if (!app.narrator.playing) await app.narrator.speaker.free();
    }
    await app.packs.remove(p);
  }

  @override
  Widget build(BuildContext context) => SettingsPage(t('settings.listening.title'), (context, s) {
        final c = context.c, android = Platform.isAndroid;
        Widget pack(Pack p, IconPaths icon, String body) => Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(12)),
                child: ListenableBuilder(
                  listenable: app.packs,
                  builder: (context, _) {
                    final ready = app.packs.ready(p), busy = app.packs.progress(p) != null, error = app.packs.error(p);
                    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      PackHead(icon, p.name, ready ? t('voice.here.pack') : packSize(p), button: PackButton(p, onRemove: () => _remove(context, p))),
                      if (busy) Padding(padding: const EdgeInsets.only(top: 12), child: PackBar(p)),
                      const SizedBox(height: 10),
                      if (error != null) Said(error, child: Text(error, style: T.bodyS.copyWith(color: c.error))) else Text(body, style: T.bodyS.copyWith(color: c.text2)),
                    ]);
                  },
                ),
              ),
            );
        final choice = app.narrator.choice;
        return [
          Heading(t('settings.listening.narration')),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
            child: Text(tHere('settings.listening.about'), style: T.bodyM.copyWith(color: c.text2)),
          ),
          FutureBuilder(
            future: choice.english(),
            builder: (context, now) => A4Row(t('voice.title'), icon: A4Icons.audioLines, listen: true, sub: now.data?.accent, value: now.data?.name ?? t('settings.listening.noVoice'), onTap: () => openSheet<void>(context, (_) => const VoiceSheet(), tall: true)),
          ),
          A4Row(t('settings.listening.ahead'), icon: A4Icons.arrowDownToLine, listen: true, sub: t('settings.listening.aheadSub'), value: _aheads[s.speechAhead], onTap: () async {
            final v = await pickOne(context, t('settings.listening.ahead'), _aheads, s.speechAhead, sub: t('settings.listening.aheadWhy'), subs: {'safe': t('settings.listening.aheadSafeSub')});
            if (v != null) s.set('speechAhead', v);
          }),
          A4Row(t('settings.listening.room'), icon: A4Icons.archiveRestore, listen: true, sub: t('settings.listening.roomSub'), value: roomName(s.speechRoom), onTap: () async {
            final v = await pickOne(context, t('settings.listening.room'), {for (final m in const [250, 500, 1000, 2000]) m: roomName(m)}, s.speechRoom, sub: t('settings.listening.roomWhy'));
            if (v == null) return;
            s.set('speechRoom', v);
            await app.narrator.speech.tidy();
          }),
          A4Row(t('convert.title'), icon: A4Icons.headphones, listen: true, sub: t('convert.sub'), chevron: true, onTap: () => goTo(const ConvertScreen())),
          A4Row(t('say.list'), icon: A4Icons.audioLines, listen: true, sub: t('say.rowSub'), value: SaidWords.all.isEmpty ? null : '${SaidWords.all.length}', onTap: () => openSheet<void>(context, (_) => const SaidWords(), tall: true)),
          if (choice.tooSlow || s.systemVoiceOnSlow)
            A4Row(tHere('settings.listening.ownVoice'), icon: android ? A4Icons.smartphone : A4Icons.monitor, sub: t('settings.listening.ownVoiceSub'), on: s.systemVoiceOnSlow, onTap: () => s.set('systemVoiceOnSlow', !s.systemVoiceOnSlow)),
          for (final e in [choice.first, ...const [Engine.quick, Engine.natural, Engine.world].where((e) => e != choice.first)]) VoiceCard(e, key: ValueKey(e), onRemove: () => _remove(context, e.pack!)),
          A4Row(t('settings.listening.speed'), icon: A4Icons.gauge, value: speed(s.speed), onTap: () async {
            final v = await pickOne(context, t('settings.listening.speed'), {for (final x in const [.8, .9, 1.0, 1.1, 1.2, 1.3, 1.5, 1.75, 2.0, 2.5, 3.0]) x: speed(x)}, s.speed, sub: t('settings.listening.speedWhy'));
            if (v != null) s.set('speed', v);
          }),
          A4Row(t('narration.sleep.title'), icon: A4Icons.timer, value: _sleeps[s.sleep], onTap: () async {
            final v = await pickOne(context, t('narration.sleep.title'), _sleeps, s.sleep, sub: t('settings.listening.sleepWhy'));
            if (v != null) s.set('sleep', v);
          }),
          A4Row(t('settings.listening.skipBack'), icon: A4Icons.rotateCcw, value: _seconds(s.skipBack), onTap: () async {
            final v = await pickOne(context, t('settings.listening.skipBack'), {for (final n in const [5, 10, 15, 30]) n: _seconds(n)}, s.skipBack);
            if (v != null) s.set('skipBack', v);
          }),
          A4Row(t('settings.listening.skipForward'), icon: A4Icons.rotateCw, value: _seconds(s.skipForward), onTap: () async {
            final v = await pickOne(context, t('settings.listening.skipForward'), {for (final n in const [10, 15, 30, 45, 60]) n: _seconds(n)}, s.skipForward);
            if (v != null) s.set('skipForward', v);
          }),
          A4Row(t('settings.listening.silence'), icon: A4Icons.volume2, sub: t('settings.listening.silenceSub'), on: s.skipSilence, onTap: () => app.player.item != null ? openSheet<void>(context, (_) => const SoundSheet()) : s.set('skipSilence', !s.skipSilence)),
          Heading(t('buddy.title')),
          ...buddyRows(context, s),
          Heading(t('settings.listening.along')),
          pack(Pack.ears, A4Icons.bookOpenText, t('settings.listening.ears')),
          pack(Pack.points, A4Icons.type, t('settings.listening.points')),
        ];
      });
}

List<Widget> buddyRows(BuildContext context, Settings s) => [
          const BuddyPicker(),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
            child: Text(t('buddy.free'), style: T.bodyS.copyWith(color: context.c.text2)),
          ),
          A4Row(t('buddy.show'), on: s.buddyOn, onTap: () => s.set('buddyOn', !s.buddyOn)),
          A4Row(t('buddy.size'), value: _sizes[s.buddySize], onTap: () async {
            final v = await pickOne(context, t('buddy.size'), _sizes, s.buddySize);
            if (v != null) s.set('buddySize', v);
          }),
          A4Row(t('settings.followReduce'), sub: t('buddy.reduceSub'), on: s.buddyReduceMotion, onTap: () => s.set('buddyReduceMotion', !s.buddyReduceMotion)),
        ];

/// The buddies over the player or a page, so a new one shows there at once.
Future<void> openBuddies(BuildContext context) => openSheet<void>(
      context,
      (_) => ListenableBuilder(
        listenable: app.settings,
        builder: (context, _) => ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [SheetTitle(t('buddy.title')), ...buddyRows(context, app.settings)]),
      ),
      tall: true,
    );

class BuddySettings extends StatelessWidget {
  const BuddySettings({super.key});
  @override
  Widget build(BuildContext context) => SettingsPage(t('buddy.title'), (context, s) => [const SizedBox(height: 8), ...buddyRows(context, s)]);
}

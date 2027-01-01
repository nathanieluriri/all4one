import 'dart:async';
import 'dart:io';

import '../data/fmt.dart';
import '../data/lang.dart';
import '../data/models.dart';
import '../data/settings.dart';
import '../motion/data.dart';
import '../motion/haptics.dart';
import '../motion/style.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'day_night.dart';
import 'hold_card.dart';
import 'language_page.dart';
import 'pin.dart';
import 'reader_look.dart';
import 'shell.dart';
import 'tabs_screen.dart';
import 'widgets.dart';

export 'listening_settings.dart';
export 'pin.dart' show checkPin, hashPin;
export 'storage_settings.dart' show StorageSettings;

/// Marks pages shown beside the settings list, which need no back button.
class InPane extends InheritedWidget {
  const InPane({super.key, required super.child});
  static bool of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<InPane>() != null;
  @override
  bool updateShouldNotify(InPane old) => false;
}

class SettingsPage extends StatelessWidget {
  const SettingsPage(this.title, this.rows, {super.key, this.menu});
  final String title;
  final List<Widget> Function(BuildContext context, Settings s) rows;
  final List<MenuItem> Function()? menu;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([app.settings, app.lib]),
    builder: (context, _) => A4Page(
      bar: TopBar(title, root: InPane.of(context), actions: [if (menu != null) MoreBtn(menu!)]),
      children: rows(context, app.settings),
    ),
  );
}

Widget foot(BuildContext context, String text) => Padding(
  padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
  child: Text(text, style: T.bodyS.copyWith(color: context.c.text3)),
);

class GeneralSettings extends StatelessWidget {
  const GeneralSettings({super.key});

  Future<void> _reminder(BuildContext context) async {
    final s = app.settings, now = s.nudgeAt;
    if (now != null) {
      final what = await pickOne(context, t('settings.general.reminder'), {'time': t('settings.general.reminderChange'), 'off': t('settings.general.reminderOff')}, '');
      if (what == null || !context.mounted) return;
      if (what == 'off') {
        s.set('nudgeAt', null);
        return app.live.nudge();
      }
    }
    final first = TimeOfDay(hour: (now ?? 1200) ~/ 60, minute: (now ?? 1200) % 60);
    final at = await pickTime(context, first);
    if (at == null) return;
    if (!await app.live.ask(again: true)) {
      Haptic.beat();
      return showNote(t('settings.general.notesOff'));
    }
    s.set('nudgeAt', at.hour * 60 + at.minute);
    await app.live.nudge();
  }
  @override
  Widget build(BuildContext context) => SettingsPage(
    t('settings.general.title'),
    (context, s) => [
      A4Row(t('language.title'), icon: A4Icons.globe, value: Lang.names[s.lang], chevron: true, onTap: () => goTo(const LanguagePage())),
      if (Platform.isAndroid) ...[
        A4Row(t('settings.general.player'), icon: A4Icons.bell, sub: t('settings.general.playerSub'), onTap: () async {
          if (!await app.live.ask(again: true)) showNote(t('settings.general.notesOff'));
        }),
        FutureBuilder(
          future: app.live.able,
          builder: (context, able) => able.data != true
              ? const SizedBox()
              : A4Row(t('live.channel.walk'), icon: A4Icons.audioLines, sub: t('settings.general.liveSub'), on: s.liveProgress, onTap: () {
                  s.set('liveProgress', !s.liveProgress);
                  unawaited(app.live.follow(app.sound.value));
                }),
        ),
        A4Row(t('settings.general.reminder'), icon: A4Icons.timer, sub: t('settings.general.reminderSub'), value: s.nudgeAt == null ? t('common.off') : TimeOfDay(hour: s.nudgeAt! ~/ 60, minute: s.nudgeAt! % 60).format(context), onTap: () => _reminder(context)),
      ],
      A4Row(
        t('settings.general.finished'),
        icon: A4Icons.trophy,
        sub: t('settings.general.finishedSub'),
        on: s.finishedNotice,
        onTap: () => s.set('finishedNotice', !s.finishedNotice),
      ),
      A4Row(t('settings.incognito'), icon: A4Icons.glasses, sub: t('settings.incognitoSub'), on: s.incognito, place: Place.focus, onTap: () => s.set('incognito', !s.incognito)),
    ],
  );
}

Future<TimeOfDay?> pickTime(BuildContext context, TimeOfDay first) => Motion.read(context).at(Place.step) == null
    ? showTimePicker(context: context, initialTime: first, helpText: t('settings.general.reminderWhen'))
    : openSheet<TimeOfDay>(context, (_) => _When(first), tall: true);

/// The time of the reminder, set by steps of an hour and of five minutes.
class _When extends StatefulWidget {
  const _When(this.first);
  final TimeOfDay first;
  @override
  State<_When> createState() => _WhenState();
}

class _WhenState extends State<_When> {
  late int _hour = widget.first.hour, _minute = widget.first.minute ~/ 5 * 5;

  @override
  Widget build(BuildContext context) {
    final c = context.c, at = TimeOfDay(hour: _hour, minute: _minute), day = _hour >= 5 && _hour < 18;
    final hours24 = hourFormat(of: MaterialLocalizations.of(context).timeOfDayFormat(alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context))) != HourFormat.h;
    Widget step(String label, double value, double most, int steps, String Function(double) say, ValueChanged<double> to) => Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: Column(children: [
            Text(label, style: T.labelL.copyWith(color: c.text2)),
            const SizedBox(height: 10),
            Center(child: Placed(Place.step, AmountData(value, min: 0, max: most, steps: steps, loop: true, label: label, say: say, onChanged: to), plain: (_, _) => const SizedBox())),
          ]),
        );
    return ListView(shrinkWrap: true, padding: const EdgeInsets.symmetric(horizontal: 20), children: [
      Semantics(header: true, child: Text(t('settings.general.reminderWhen'), textAlign: TextAlign.center, style: T.titleL.copyWith(color: c.text))),
      const SizedBox(height: 14),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        A4Icon2(day ? A4Icons.sun : A4Icons.moon, day ? c.listenText : c.accent, size: 28),
        const SizedBox(width: 12),
        Semantics(liveRegion: true, child: Text(at.format(context), style: T.display.copyWith(color: c.text, fontFeatures: const [FontFeature.tabularFigures()]))),
      ]),
      const SizedBox(height: 22),
      step(t('settings.general.hour'), _hour.toDouble(), 23, 23, (v) => '${hours24 ? v.round() : (v.round() + 11) % 12 + 1}', (v) => setState(() => _hour = v.round())),
      step(t('settings.general.minute'), _minute.toDouble(), 55, 11, (v) => '${v.round()}'.padLeft(2, '0'), (v) => setState(() => _minute = v.round())),
      A4Button(t('settings.general.reminderSet'), () => Navigator.pop(context, at), expand: true),
    ]);
  }
}

Map<ThemePick, String> get themeNames => {for (final p in const [ThemePick.dark, ThemePick.light, ThemePick.black, ThemePick.system]) p: t('settings.theme.${p.name}')};
Map<String, String> get dateFormats => {for (final p in const ['d MMM y', 'MMM d, y', 'dd/MM/y', 'y-MM-dd']) p: date(DateTime(2026, 10, 16), p)};
Map<int, String> get _covers => {for (final (i, s) in const ['small', 'medium', 'large'].indexed) i: t('settings.size.$s')};

class AppearanceSettings extends StatelessWidget {
  const AppearanceSettings({super.key});
  @override
  Widget build(BuildContext context) => SettingsPage(
    t('settings.appearance.title'),
    (context, s) => [
      const DayNight(),
      A4Row(
        t('settings.appearance.theme'),
        icon: A4Icons.moon,
        value: themeNames[s.theme],
        onTap: () async {
          final v = await pickOne(context, t('settings.appearance.theme'), themeNames, s.theme);
          if (v != null && context.mounted) wearTheme(context, v);
        },
      ),
      A4Row(
        t('settings.appearance.covers'),
        icon: A4Icons.libraryBig,
        value: _covers[s.coverSize],
        onTap: () async {
          final v = await pickOne(context, t('settings.appearance.covers'), _covers, s.coverSize);
          if (v != null) s.set('coverSize', v);
        },
      ),
      A4Row(
        t('settings.appearance.dates'),
        icon: A4Icons.calendarDays,
        value: date(clock(), s.dateFormat),
        onTap: () async {
          final v = await pickOne(context, t('settings.appearance.dates'), dateFormats, s.dateFormat);
          if (v != null) s.set('dateFormat', v);
        },
      ),
      foot(context, t('settings.appearance.foot')),
    ],
  );
}

class LibrarySettings extends StatelessWidget {
  const LibrarySettings({super.key});
  @override
  Widget build(BuildContext context) => SettingsPage(
    t('settings.library.title'),
    (context, s) => [
      A4Row(t('settings.library.tabs'), icon: A4Icons.tag, sub: t('common.tabs', {'n': app.lib.tabs.length}), chevron: true, onTap: () => goTo(const TabsScreen())),
      A4Row(
        t('settings.library.sort'),
        icon: A4Icons.folderInput,
        sub: t('settings.library.sortSub'),
        on: s.sortImports,
        onTap: () => s.set('sortImports', !s.sortImports),
      ),
      Heading(t('settings.library.addHeading')),
      A4Row(t('settings.library.addFiles'), icon: A4Icons.plus, onTap: addBooks),
      A4Row(t('settings.library.addFolder'), icon: A4Icons.folderPlus, sub: t('settings.library.addFolderSub'), onTap: () => addBooks(folder: true)),
      Heading(t('settings.library.typesHeading')),
      A4Row(t('settings.library.ebooks'), sub: 'EPUB, MOBI, AZW3, FB2, TXT, Markdown, DOCX'),
      A4Row(t('settings.library.papers'), sub: 'PDF'),
      A4Row(t('settings.library.comics'), sub: t('settings.library.comicFiles', {'types': 'CBZ, CBR, CB7, CBT'})),
      A4Row(t('settings.library.audio'), sub: t('settings.library.audioFiles', {'types': 'M4B, M4A, MP3, OGG, Opus, FLAC, AAC, WAV'})),
      foot(context, t('settings.library.foot')),
    ],
  );
}

class ReaderSettings extends StatelessWidget {
  const ReaderSettings({super.key});
  @override
  Widget build(BuildContext context) => SettingsPage(
    t('settings.reader.title'),
    (context, s) => [
      Heading(t('settings.reader.ebooksHeading')),
      const LookPreview(),
      const LookControls(),
      Heading(t('settings.reader.navigationHeading')),
      A4Row(
        t('settings.reader.tapZones'),
        icon: A4Icons.smartphone,
        value: tapZoneNames[s.tapZones],
        onTap: () async {
          final v = await pickOne(
            context,
            t('settings.reader.tapZones'),
            tapZoneNames,
            s.tapZones,
            subs: {for (final z in const ['sides', 'forward', 'off']) z: t('settings.tapZones.${z}Sub')},
          );
          if (v != null) s.set('tapZones', v);
        },
      ),
      if (Platform.isAndroid)
        A4Row(t('settings.reader.volumeKeys'), icon: A4Icons.volume2, on: s.volumeKeys, onTap: () => s.set('volumeKeys', !s.volumeKeys)),
      A4Row(t('settings.reader.awake'), icon: A4Icons.sun, on: s.readerAwake, onTap: () => s.set('readerAwake', !s.readerAwake)),
      Heading(t('settings.reader.comicsHeading')),
      A4Row(
        t('settings.reader.mode'),
        icon: A4Icons.arrowLeftRight,
        value: comicModes[s.comicMode],
        onTap: () async {
          final v = await pickOne(context, t('settings.reader.mode'), comicModes, s.comicMode, sub: t('settings.reader.modeSub'));
          if (v != null) s.set('comicMode', v);
        },
      ),
      A4Row(
        t('settings.reader.layout'),
        icon: A4Icons.columns2,
        value: comicLayouts[s.comicLayout],
        onTap: () async {
          final v = await pickOne(context, t('settings.reader.layout'), comicLayouts, s.comicLayout);
          if (v != null) s.set('comicLayout', v);
        },
      ),
      A4Row(
        t('settings.reader.scale'),
        icon: A4Icons.maximize,
        value: comicScales[s.comicScale],
        onTap: () async {
          final v = await pickOne(context, t('settings.reader.scale'), comicScales, s.comicScale);
          if (v != null) s.set('comicScale', v);
        },
      ),
      A4Row(t('settings.reader.crop'), icon: A4Icons.crop, sub: t('settings.reader.cropSub'), on: s.comicCrop, onTap: () => s.set('comicCrop', !s.comicCrop)),
      A4Row(t('settings.reader.comicAwake'), icon: A4Icons.sun, on: s.comicAwake, onTap: () => s.set('comicAwake', !s.comicAwake)),
    ],
  );
}

Map<String, String> _names(String of, List<String> keys) => {for (final k in keys) k: t('settings.$of.$k')};
Map<String, String> get tapZoneNames => _names('tapZones', const ['sides', 'forward', 'off']);
Map<String, String> get comicModes => _names('comicMode', const ['ltr', 'rtl', 'webtoon']);
Map<String, String> get comicLayouts => _names('comicLayout', const ['single', 'double', 'auto']);
Map<String, String> get comicScales => _names('comicScale', const ['width', 'height', 'page', 'original']);

/// Whether this build asks Shorebird for fixes.
const patched = bool.fromEnvironment('PATCHES');

class PrivacySettings extends StatelessWidget {
  const PrivacySettings({super.key});

  @override
  Widget build(BuildContext context) => SettingsPage(
    t('settings.privacy.title'),
    (context, s) => [
      A4Row(t('settings.privacy.lock'), icon: A4Icons.lock, sub: t('settings.privacy.lockSub'), on: s.pinHash != null, onTap: () => s.pinHash == null ? choosePin(context) : dropPin(context)),
      foot(context, t('settings.privacy.lockFoot')),
      A4Row(t('settings.incognito'), icon: A4Icons.glasses, sub: t('settings.incognitoSub'), on: s.incognito, place: Place.focus, onTap: () => s.set('incognito', !s.incognito)),
      A4Row(
        t('settings.privacy.clear'),
        icon: A4Icons.history,
        sub: t('settings.privacy.clearSub'),
        onTap: () => holdTo(
          context,
          Place.holdReset,
          title: t('settings.privacy.clearAsk'),
          body: t('settings.privacy.clearBody'),
          label: t('settings.privacy.clearHold'),
          yes: t('common.clear'),
          done: t('settings.privacy.cleared'),
          run: app.lib.clearSessions,
        ),
      ),
      Heading(t('settings.privacy.leavesHeading')),
      for (final (icon, what) in const [(A4Icons.libraryBig, 'books'), (A4Icons.globe, 'lookUp'), (A4Icons.search, 'dictionary'), (A4Icons.download, 'voices'), (A4Icons.refreshCw, 'sync'), (A4Icons.heart, 'mates'), if (patched) (A4Icons.sparkles, 'fixes')])
        A4Row(t('settings.leaves.$what'), icon: icon, sub: t('settings.leaves.${what}Sub')),
    ],
  );
}

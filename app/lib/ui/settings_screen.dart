import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import '../data/fmt.dart';
import '../data/lang.dart';
import '../data/library.dart';
import '../data/models.dart';
import '../data/settings.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'language_page.dart';
import 'reader_look.dart';
import 'shell.dart';
import 'tabs_screen.dart';
import 'voice_sheet.dart' show roomName;
import 'widgets.dart';

export 'listening_settings.dart';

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
    final at = await showTimePicker(context: context, initialTime: TimeOfDay(hour: (now ?? 1200) ~/ 60, minute: (now ?? 1200) % 60), helpText: t('settings.general.reminderWhen'));
    if (at == null) return;
    if (!await app.live.ask(again: true)) {
      showNote(t('settings.general.notesOff'));
      return;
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
      A4Row(t('settings.incognito'), icon: A4Icons.glasses, sub: t('settings.incognitoSub'), on: s.incognito, onTap: () => s.set('incognito', !s.incognito)),
    ],
  );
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
      A4Row(
        t('settings.appearance.theme'),
        icon: A4Icons.moon,
        value: themeNames[s.theme],
        onTap: () async {
          final v = await pickOne(context, t('settings.appearance.theme'), themeNames, s.theme);
          if (v != null) s.set('theme', v.name);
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

class StorageSettings extends StatefulWidget {
  const StorageSettings({super.key});
  @override
  State<StorageSettings> createState() => _StorageSettingsState();
}

class _StorageSettingsState extends State<StorageSettings> {
  late Future<int> _speech = _size('speech');

  Future<int> _size(String name) async {
    final d = Directory('${app.dir}${Platform.pathSeparator}$name');
    if (!d.existsSync()) return 0;
    var n = 0;
    await for (final f in d.list(recursive: true)) {
      if (f is File) n += await f.length();
    }
    return n;
  }

  Future<void> _clear(BuildContext context, int size) async {
    if (!await confirm(context, title: t('settings.storage.clearAsk'), body: t('settings.storage.clearBody', {'size': bytes(size)}), yes: t('common.clear'))) return;
    await app.narrator.clearCache();
    if (!mounted) return;
    setState(() {
      _speech = _size('speech');
    });
    showNote(t('settings.storage.cleared'));
  }

  @override
  Widget build(BuildContext context) => SettingsPage(t('settings.storage.title'), (context, s) {
    final all = app.lib.everything.toList()..sort((a, b) => b.size - a.size);
    return [
      A4Row(t('settings.storage.books'), icon: A4Icons.download, sub: t('common.files', {'n': all.length}), value: bytes(app.lib.bytes)),
      FutureBuilder(
        future: _speech,
        builder: (context, f) => A4Row(
          t('settings.storage.speechTitle'),
          icon: A4Icons.audioLines,
          sub: t('settings.storage.speech${f.data == null ? '' : f.data == 0 ? 'None' : 'Size'}', {'size': bytes(f.data ?? 0), 'most': roomName(s.speechRoom)}),
          trailing: (f.data ?? 0) == 0 ? null : A4Button(t('common.clear'), () => _clear(context, f.data!), look: Look.outline, say: t('settings.storage.clearSay')),
        ),
      ),
      foot(context, t('settings.storage.foot')),
      if (all.isNotEmpty) Heading(t('settings.storage.biggestHeading')),
      for (final i in all.take(12))
        A4Row(i.title, sub: '${i.badge}${i.author.isEmpty ? '' : ' · ${i.author}'}', value: bytes(i.size), onTap: () => goToItem(i)),
    ];
  });
}

String hashPin(String pin, String salt) {
  List<int> h = utf8.encode('$salt:$pin');
  for (var i = 0; i < 20000; i++) {
    h = sha256.convert(h).bytes;
  }
  return '$salt:${base64Url.encode(h)}';
}

bool checkPin(String pin, String stored) => hashPin(pin, stored.split(':').first) == stored;

class PrivacySettings extends StatelessWidget {
  const PrivacySettings({super.key});

  Future<void> _lock(BuildContext context, Settings s) async {
    if (s.pinHash != null) {
      final old = await askText(context, t('settings.privacy.pin'), yes: t('common.turnOff'), secret: true);
      if (old == null) return;
      checkPin(old, s.pinHash!) ? s.set('pinHash', null) : showNote(t('settings.privacy.pinWrong'));
      return;
    }
    final one = await askText(context, t('settings.privacy.pinChoose'), hint: t('settings.privacy.pinHint'), yes: t('common.next'), secret: true);
    if (one == null || !context.mounted) return;
    if (one.length < 4) return showNote(t('settings.privacy.pinShort'));
    final two = await askText(context, t('settings.privacy.pinAgain'), yes: t('common.turnOn'), secret: true);
    if (two == null) return;
    if (one != two) return showNote(t('settings.privacy.pinDiffers'));
    s.set('pinHash', hashPin(one, newId()));
    showNote(t('settings.privacy.pinSet'));
  }

  @override
  Widget build(BuildContext context) => SettingsPage(
    t('settings.privacy.title'),
    (context, s) => [
      A4Row(t('settings.privacy.lock'), icon: A4Icons.lock, sub: t('settings.privacy.lockSub'), on: s.pinHash != null, onTap: () => _lock(context, s)),
      foot(context, t('settings.privacy.lockFoot')),
      A4Row(t('settings.incognito'), icon: A4Icons.glasses, sub: t('settings.incognitoSub'), on: s.incognito, onTap: () => s.set('incognito', !s.incognito)),
      A4Row(
        t('settings.privacy.clear'),
        icon: A4Icons.history,
        sub: t('settings.privacy.clearSub'),
        onTap: () async {
          if (await confirm(
            context,
            title: t('settings.privacy.clearAsk'),
            body: t('settings.privacy.clearBody'),
            yes: t('common.clear'),
            danger: true,
          )) {
            app.lib.clearSessions();
            showNote(t('settings.privacy.cleared'));
          }
        },
      ),
      Heading(t('settings.privacy.leavesHeading')),
      for (final (icon, what) in const [(A4Icons.libraryBig, 'books'), (A4Icons.globe, 'lookUp'), (A4Icons.search, 'dictionary'), (A4Icons.download, 'voices'), (A4Icons.refreshCw, 'sync')])
        A4Row(t('settings.leaves.$what'), icon: icon, sub: t('settings.leaves.${what}Sub')),
    ],
  );
}

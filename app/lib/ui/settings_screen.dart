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
      final what = await pickOne(context, 'Daily reminder', const {'time': 'Change the time', 'off': 'Turn it off'}, '');
      if (what == null || !context.mounted) return;
      if (what == 'off') {
        s.set('nudgeAt', null);
        return app.live.nudge();
      }
    }
    final at = await showTimePicker(context: context, initialTime: TimeOfDay(hour: (now ?? 1200) ~/ 60, minute: (now ?? 1200) % 60), helpText: 'When should your buddy remind you?');
    if (at == null) return;
    if (!await app.live.ask(again: true)) {
      showNote('Notifications for all4one are off. You can turn them on in your phone\'s settings');
      return;
    }
    s.set('nudgeAt', at.hour * 60 + at.minute);
    await app.live.nudge();
  }
  @override
  Widget build(BuildContext context) => SettingsPage(
    'General',
    (context, s) => [
      A4Row(t('language.title'), icon: A4Icons.globe, value: Lang.names[s.lang], chevron: true, onTap: () => goTo(const LanguagePage())),
      if (Platform.isAndroid) ...[
        A4Row('Player notification', icon: A4Icons.bell, sub: 'Cover, buddy and controls on the lock screen while something plays', onTap: () async {
          if (!await app.live.ask(again: true)) showNote('Notifications for all4one are off. You can turn them on in your phone\'s settings');
        }),
        FutureBuilder(
          future: app.live.able,
          builder: (context, able) => able.data != true
              ? const SizedBox()
              : A4Row('Live progress', icon: A4Icons.audioLines, sub: 'The buddy walks through the book in the status bar and on the lock screen', on: s.liveProgress, onTap: () {
                  s.set('liveProgress', !s.liveProgress);
                  unawaited(app.live.follow(app.sound.value));
                }),
        ),
        A4Row('Daily reminder', icon: A4Icons.timer, sub: 'Only on days you haven\'t read yet', value: s.nudgeAt == null ? 'Off' : TimeOfDay(hour: s.nudgeAt! ~/ 60, minute: s.nudgeAt! % 60).format(context), onTap: () => _reminder(context)),
      ],
      A4Row(
        'Say when a book is finished',
        icon: A4Icons.trophy,
        sub: 'A short message in the app',
        on: s.finishedNotice,
        onTap: () => s.set('finishedNotice', !s.finishedNotice),
      ),
      A4Row('Incognito mode', icon: A4Icons.glasses, sub: 'Pauses reading history and stats', on: s.incognito, onTap: () => s.set('incognito', !s.incognito)),
    ],
  );
}

const themeNames = {ThemePick.dark: 'Dark', ThemePick.light: 'Light', ThemePick.black: 'True black', ThemePick.system: 'Same as the device'};
const dateFormats = {'d MMM y': '16 Oct 2026', 'MMM d, y': 'Oct 16, 2026', 'dd/MM/y': '16/10/2026', 'y-MM-dd': '2026-10-16'};

class AppearanceSettings extends StatelessWidget {
  const AppearanceSettings({super.key});
  @override
  Widget build(BuildContext context) => SettingsPage(
    'Appearance',
    (context, s) => [
      A4Row(
        'Theme',
        icon: A4Icons.moon,
        value: themeNames[s.theme],
        onTap: () async {
          final v = await pickOne(context, 'Theme', themeNames, s.theme);
          if (v != null) s.set('theme', v.name);
        },
      ),
      A4Row(
        'Cover size',
        icon: A4Icons.libraryBig,
        value: const ['Small', 'Medium', 'Large'][s.coverSize],
        onTap: () async {
          final v = await pickOne(context, 'Cover size', const {0: 'Small', 1: 'Medium', 2: 'Large'}, s.coverSize);
          if (v != null) s.set('coverSize', v);
        },
      ),
      A4Row(
        'Date format',
        icon: A4Icons.calendarDays,
        value: date(clock(), s.dateFormat),
        onTap: () async {
          final v = await pickOne(context, 'Date format', dateFormats, s.dateFormat);
          if (v != null) s.set('dateFormat', v);
        },
      ),
      foot(context, 'Reading pages have themes of their own, under Reader.'),
    ],
  );
}

class LibrarySettings extends StatelessWidget {
  const LibrarySettings({super.key});
  @override
  Widget build(BuildContext context) => SettingsPage(
    'Library',
    (context, s) => [
      A4Row('Tabs', icon: A4Icons.tag, sub: many(app.lib.tabs.length, 'tab'), chevron: true, onTap: () => goTo(const TabsScreen())),
      A4Row(
        'Sort new books for me',
        icon: A4Icons.folderInput,
        sub: 'Audiobooks go to Listening, and other books to Reading once you open them',
        on: s.sortImports,
        onTap: () => s.set('sortImports', !s.sortImports),
      ),
      const Heading('ADD BOOKS'),
      const A4Row('Add files', icon: A4Icons.plus, onTap: addBooks),
      A4Row('Add a folder', icon: A4Icons.folderPlus, sub: 'Finds every book in it, and in the folders inside it', onTap: () => addBooks(folder: true)),
      const Heading('FILE TYPES'),
      for (final (name, list) in const [
        ('Ebooks', 'EPUB, MOBI, AZW3, FB2, TXT, Markdown, DOCX'),
        ('Papers', 'PDF'),
        ('Comics and manga', 'CBZ, CBR, CB7, CBT, folders of pictures'),
        ('Audiobooks', 'M4B, M4A, MP3, OGG, Opus, FLAC, AAC, WAV, folders of them'),
      ])
        A4Row(name, sub: list),
      foot(context, 'DRM-free files only. Kindle, Audible and Adobe store downloads are locked and won\'t open here.'),
    ],
  );
}

class ReaderSettings extends StatelessWidget {
  const ReaderSettings({super.key});
  @override
  Widget build(BuildContext context) => SettingsPage(
    'Reader',
    (context, s) => [
      const Heading('EBOOKS'),
      const LookPreview(),
      const LookControls(),
      const Heading('NAVIGATION'),
      A4Row(
        'Tap zones',
        icon: A4Icons.smartphone,
        value: tapZoneNames[s.tapZones],
        onTap: () async {
          final v = await pickOne(
            context,
            'Tap zones',
            tapZoneNames,
            s.tapZones,
            subs: const {'sides': 'Right goes on, left goes back', 'forward': 'Both sides go on, the top left goes back', 'off': 'Only swiping turns pages'},
          );
          if (v != null) s.set('tapZones', v);
        },
      ),
      if (Platform.isAndroid)
        A4Row('Turn pages with the volume keys', icon: A4Icons.volume2, on: s.volumeKeys, onTap: () => s.set('volumeKeys', !s.volumeKeys)),
      A4Row('Keep the screen on while reading', icon: A4Icons.sun, on: s.readerAwake, onTap: () => s.set('readerAwake', !s.readerAwake)),
      const Heading('COMICS'),
      A4Row(
        'Reading mode',
        icon: A4Icons.arrowLeftRight,
        value: comicModes[s.comicMode],
        onTap: () async {
          final v = await pickOne(context, 'Reading mode', comicModes, s.comicMode, sub: 'For comics that don\'t say which way they go');
          if (v != null) s.set('comicMode', v);
        },
      ),
      A4Row(
        'Page layout',
        icon: A4Icons.columns2,
        value: comicLayouts[s.comicLayout],
        onTap: () async {
          final v = await pickOne(context, 'Page layout', comicLayouts, s.comicLayout);
          if (v != null) s.set('comicLayout', v);
        },
      ),
      A4Row(
        'Scale',
        icon: A4Icons.maximize,
        value: comicScales[s.comicScale],
        onTap: () async {
          final v = await pickOne(context, 'Scale', comicScales, s.comicScale);
          if (v != null) s.set('comicScale', v);
        },
      ),
      A4Row('Crop borders', icon: A4Icons.crop, sub: 'Trims blank edges off each page', on: s.comicCrop, onTap: () => s.set('comicCrop', !s.comicCrop)),
      A4Row('Keep the screen on for comics', icon: A4Icons.sun, on: s.comicAwake, onTap: () => s.set('comicAwake', !s.comicAwake)),
    ],
  );
}

const tapZoneNames = {'sides': 'Left and right', 'forward': 'Mostly forward', 'off': 'Off'};
const comicModes = {'ltr': 'Left to right', 'rtl': 'Right to left', 'webtoon': 'Webtoon'};
const comicLayouts = {'single': 'Single page', 'double': 'Two pages', 'auto': 'Two pages when wide'};
const comicScales = {'width': 'Fit width', 'height': 'Fit height', 'page': 'Fit page', 'original': 'Original size'};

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
    if (!await confirm(context, title: 'Clear cached narration?', body: 'This frees about ${bytes(size)}. Speech is made again when you listen.', yes: 'Clear')) return;
    await app.narrator.clearCache();
    if (!mounted) return;
    setState(() {
      _speech = _size('speech');
    });
    showNote('Cached narration is cleared');
  }

  @override
  Widget build(BuildContext context) => SettingsPage('Storage', (context, s) {
    final all = app.lib.everything.toList()..sort((a, b) => b.size - a.size);
    return [
      A4Row('Books on this device', icon: A4Icons.download, sub: many(all.length, 'file'), value: bytes(app.lib.bytes)),
      FutureBuilder(
        future: _speech,
        builder: (context, f) => A4Row(
          'Cached narration',
          icon: A4Icons.audioLines,
          sub: '${f.data == null ? '' : f.data == 0 ? 'Nothing yet. ' : '${bytes(f.data!)}. '}Speech made on this device, kept so it can play again. Up to ${s.speechRoom < 1000 ? '${s.speechRoom} MB' : '${s.speechRoom ~/ 1000} GB'}',
          trailing: (f.data ?? 0) == 0 ? null : A4Button('Clear', () => _clear(context, f.data!), look: Look.outline, say: 'Clear cached narration'),
        ),
      ),
      foot(context, 'Voices, word matching and punctuation are under Listening.'),
      if (all.isNotEmpty) const Heading('BIGGEST FILES'),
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
      final old = await askText(context, 'Your PIN', yes: 'Turn off', secret: true);
      if (old == null) return;
      checkPin(old, s.pinHash!) ? s.set('pinHash', null) : showNote('That PIN isn\'t right');
      return;
    }
    final one = await askText(context, 'Choose a PIN', hint: '4 digits or more', yes: 'Next', secret: true);
    if (one == null || !context.mounted) return;
    if (one.length < 4) return showNote('Use at least 4 digits');
    final two = await askText(context, 'Type it once more', yes: 'Turn on', secret: true);
    if (two == null) return;
    if (one != two) return showNote('Those two PINs aren\'t the same');
    s.set('pinHash', hashPin(one, newId()));
    showNote('The app now asks for your PIN when it opens');
  }

  @override
  Widget build(BuildContext context) => SettingsPage(
    'Privacy',
    (context, s) => [
      A4Row('App lock', icon: A4Icons.lock, sub: 'Asks for a PIN when the app opens', on: s.pinHash != null, onTap: () => _lock(context, s)),
      foot(context, 'There is no way to get a forgotten PIN back. The lock keeps other people out of the app. It doesn\'t encrypt your files.'),
      A4Row('Incognito mode', icon: A4Icons.glasses, sub: 'Pauses reading history and stats', on: s.incognito, onTap: () => s.set('incognito', !s.incognito)),
      A4Row(
        'Clear history and stats',
        icon: A4Icons.history,
        sub: 'Your places, highlights and bookmarks stay',
        onTap: () async {
          if (await confirm(
            context,
            title: 'Clear history and stats?',
            body: 'Every session goes, on this device. This can\'t be undone.',
            yes: 'Clear',
            danger: true,
          )) {
            app.lib.clearSessions();
            showNote('History and stats are cleared');
          }
        },
      ),
      const Heading('WHAT LEAVES THIS DEVICE'),
      for (final (icon, t, sub) in const [
        (A4Icons.libraryBig, 'Your books', 'Never. There is no server and no account.'),
        (A4Icons.globe, 'Look up', 'The title and author go to Open Library when you tap Look up.'),
        (A4Icons.search, 'Dictionary', 'The one word you look up goes to Wiktionary.'),
        (A4Icons.download, 'Voices and speech', 'Downloaded once from GitHub when you ask for them. Speech is then made here.'),
        (A4Icons.refreshCw, 'Sync', 'Only if you pick a folder. Places, notes, tabs and sessions go into it, never the books.'),
      ])
        A4Row(t, icon: icon, sub: sub),
    ],
  );
}

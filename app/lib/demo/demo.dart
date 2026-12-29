import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' show ImageByteFormat;

import 'package:flutter/rendering.dart';

import '../audio/packs.dart';
import '../audio/player.dart';
import '../buddy/buddy.dart' show Species;
import '../data/importer.dart' show ImportState;
import '../data/lang.dart';
import '../data/library.dart';
import '../data/models.dart';
import '../data/sync.dart';
import '../formats/unpack.dart' show freeSpace;
import '../motion/controls.dart';
import '../motion/film.dart';
import '../motion/fx.dart' show FxRole;
import '../motion/gallery.dart';
import '../motion/style.dart';
import '../ui/app.dart';
import '../ui/book_stats_screen.dart';
import '../ui/buddies.dart';
import '../ui/about_screen.dart';
import '../ui/pin.dart';
import '../ui/item_actions.dart';
import '../ui/keys_sheet.dart';
import '../ui/library_screen.dart';
import '../ui/nook.dart' show nookSees;
import '../ui/party.dart';
import '../ui/language_page.dart';
import '../data/open_library.dart';
import '../ui/more_screen.dart';
import '../ui/motion_settings.dart';
import '../ui/open.dart';
import '../ui/pack_sheet.dart';
import '../ui/settings_screen.dart';
import '../ui/shell.dart';
import '../ui/splash.dart' show Opening;
import '../ui/sync_screen.dart';
import '../ui/tabs_screen.dart';
import '../ui/voice_sheet.dart';
import '../ui/widgets.dart' show BuildContext, Note, TimeOfDay, openCard, openSheet, showNotes;
import 'read.dart';
import 'wait.dart';

/// `--dart-define=DEMO=true` fills the app with the sample library from
/// design/demo-library.md, so each screen can be laid next to its Figma frame.
const demo = bool.fromEnvironment('DEMO');

final _now = DateTime(2026, 10, 16, 9, 41);

/// Set when A4_GO asks for the wait before a book is read out.
DemoWait? demoWait;

Future<void> seedDemo(App app) async {
  if (Platform.environment['A4_CLOCK'] != 'runs') clock = () => _now;
  final lib = app.lib;
  if (lib.everything.isNotEmpty) return;
  final names = File('${app.dir}/chapters.txt');
  final loomings = names.existsSync() ? names.readAsLinesSync() : const <String>[];

  Item book(
    String id,
    String title,
    String author,
    Kind kind,
    String fmt,
    int units,
    double progress,
    String art, {
    int unit = 0,
    int minutes = 0,
    List<String> tags = const [],
    String? short,
    String? by,
    DateTime? started,
    DateTime? opened,
  }) {
    final i = Item(id: id, kind: kind, fmt: fmt, title: title, author: author, addedAt: DateTime(2026, 9, 1, 12, 59 - lib.everything.length))
      ..units = units
      ..unit = unit
      ..durationMs = minutes * 60000
      ..progress = progress
      ..status = progress >= 1
          ? Status.finished
          : progress > 0
          ? Status.reading
          : Status.want
      ..startedAt = started
      ..openedAt = opened ?? DateTime(2026, 9, 1, 12, 59 - lib.everything.length)
      ..tags = tags
      ..hash = id
      ..size = 1 << 20
      ..extra = {'art': art, 'short': ?short, 'by': ?by};
    if (progress >= 1) i.finishedAt = DateTime(2026, 9, 20);
    lib.add(
      i,
      chapters: [
        if (kind == Kind.ebook)
          for (var n = 0; n < units; n++) Chapter(id == 'moby' && n < loomings.length ? loomings[n] : 'Chapter ${n + 1}', n, 0),
      ],
    );
    if (kind == Kind.ebook) i.extra['lens'] = List.filled(units, 10000);
    return i;
  }

  final moby = book(
    'moby',
    'Moby-Dick; or, The Whale',
    'Herman Melville',
    Kind.ebook,
    'epub',
    135,
    .01,
    'waves',
    tags: ['Classic', 'Sea', 'Adventure'],
    short: 'Moby-\nDick',
  );
  moby.place = {'s': 0, 'o': 500};
  final frank = book(
    'frank',
    'Frankenstein',
    'Mary Shelley',
    Kind.ebook,
    'epub',
    24,
    .321,
    'peak',
    unit: 7,
    short: 'Franken\nstein',
    started: DateTime(2026, 9, 28),
  );
  final pride = book('pride', 'Pride and Prejudice', 'Jane Austen', Kind.audio, 'm4b', 61, .45, 'pair', unit: 27, minutes: 695, started: DateTime(2026, 10, 9));
  book('nemo', 'Little Nemo in Slumberland', 'Winsor McCay', Kind.comic, 'cbz', 190, .62, 'panels', unit: 117, short: 'Little Nemo');
  book('time', 'The Time Machine', 'H. G. Wells', Kind.pdf, 'pdf', 240, .49, 'dial', unit: 117, started: DateTime(2026, 10, 2));
  book('dracula', 'Dracula', 'Bram Stoker', Kind.audio, 'mp3', 27, 0, 'moon', minutes: 928);
  book('alice', 'Alice\'s Adventures in Wonderland', 'Lewis Carroll', Kind.ebook, 'epub', 12, 1, 'board');
  book('equiano', 'The Interesting Narrative', 'Olaudah Equiano', Kind.ebook, 'epub', 12, .08, 'lines');
  book('hound', 'The Hound of the Baskervilles', 'Arthur Conan Doyle', Kind.audio, 'm4b', 15, 0, 'eyes', minutes: 392, by: 'A. Conan Doyle');
  book('orb', 'Orb-weaver silk mechanics', 'Field notes', Kind.pdf, 'pdf', 24, .5, 'paper', unit: 11, by: 'Field notes · 24 pp.');
  book('thimble', 'Thimble Theatre', 'E. C. Segar', Kind.comic, 'cbr', 1200, 0, 'strip').extra['issues'] = 40;
  book('pooh', 'Winnie-the-Pooh', 'A. A. Milne', Kind.ebook, 'epub', 10, 1, 'bear');
  final voice = book('frankm4b', 'Frankenstein', 'Mary Shelley', Kind.audio, 'm4b', 24, .321, 'peak', unit: 7, minutes: 515, short: 'Franken\nstein');

  void chapters(Item i, int n, int start, int length, int at) {
    final total = i.durationMs ~/ 1000;
    lib.store.setChapters(i.id, [
      for (var k = 0; k < i.units; k++)
        if (k < n)
          Chapter('Chapter ${k + 1}', start * 1000 * k ~/ n, start * 1000 * (k + 1) ~/ n)
        else if (k == n)
          Chapter('Chapter ${k + 1}', start * 1000, (start + length) * 1000)
        else
          Chapter(
            'Chapter ${k + 1}',
            (start + length + (total - start - length) * (k - n - 1) ~/ (i.units - n - 1)) * 1000,
            (start + length + (total - start - length) * (k - n) ~/ (i.units - n - 1)) * 1000,
          ),
    ]);
    i.place = {'ms': (start + at) * 1000};
  }

  chapters(pride, 27, 18332, 760, 448);
  chapters(voice, 7, 9633, 1237, 286);
  lib.link(frank, voice);

  lib.restoreTabs();
  void put(String tab, List<String> ids) => lib.tabs.firstWhere((t) => t.id == tab).items.addAll(ids);
  put('reading', ['moby', 'frank', 'nemo', 'time', 'equiano', 'orb']);
  put('listening', ['frank', 'pride', 'dracula', 'hound']);
  lib.saveTabs();

  var n = 0;
  void sat(String id, int day, int minutes, {bool heard = false, int hour = 7, double from = 0, double to = 0}) {
    final i = lib[id]!;
    lib.addSession(
      Session(
        id: 'd${n++}',
        item: id,
        fmt: i.fmt,
        act: heard ? Act.listen : Act.read,
        start: DateTime(2026, 10, day, hour),
        seconds: minutes * 60,
        from: from,
        to: to,
      ),
    );
  }

  for (final (d, m) in const [(16, 35), (15, 20), (14, 20), (13, 15), (12, 10), (11, 10), (10, 12), (7, 10), (6, 8), (5, 8), (4, 8), (3, 7), (2, 7), (2, 7)]) {
    sat('time', d, m, hour: 6);
  }
  for (final (id, d, m) in const [
    ('moby', 15, 25), ('equiano', 15, 15), ('nemo', 13, 30), ('nemo', 12, 20), ('orb', 11, 10), ('equiano', 10, 30), //
    ('nemo', 7, 9), ('orb', 6, 26), ('equiano', 5, 3), ('alice', -20, 130), ('pooh', -15, 85), //
  ]) {
    sat(id, d, m, hour: 5);
  }
  sat('frank', -2, 100, from: 0, to: .195);
  sat('frankm4b', 14, 35, heard: true, from: .195, to: .26);
  sat('frankm4b', 15, 30, heard: true, from: .26, to: .321);
  for (final (d, m, h) in const [(9, 13, 8), (10, 30, 8), (10, 30, 9), (11, 50, 8), (12, 50, 8), (13, 40, 8), (14, 30, 8), (16, 45, 8), (16, 25, 9)]) {
    sat('pride', d, m, heard: true, hour: h);
  }

  void mark(String id, int highlights, int notes, int bookmarks) {
    for (var k = 0; k < highlights + bookmarks; k++) {
      lib.putSaved(
        Saved(
          id: '$id$k',
          item: id,
          kind: k < highlights ? MarkKind.highlight : MarkKind.bookmark,
          place: const {},
          at: k / 100,
          text: 'A line worth keeping',
          note: k < notes ? 'Look at this again' : '',
          color: k % 4,
          createdAt: DateTime(2026, 10, 5 + k % 9),
        ),
      );
    }
  }

  mark('time', 9, 2, 0);
  mark('alice', 14, 3, 0);
  mark('pooh', 6, 1, 0);
  mark('frank', 11, 4, 0);
  mark('equiano', 3, 0, 0);
  mark('orb', 5, 2, 0);
  mark('pride', 0, 0, 4);
  mark('nemo', 0, 0, 3);
  for (final i in lib.everything) {
    lib.store.putItem(i);
  }
  lib.fresh.clear();
}

/// Shows a frame without playing any sound.
void _show(Library lib, String id) {
  final p = app.player, i = lib[id]!;
  p
    ..item = i
    ..chapters = lib.store.chapters(id)
    ..ms = i.place!['ms'] as int
    ..playing = true
    ..sleep = const Sleep.chapterEnd()
    ..reloadPairing();
  app.sound.value = p;
}

const _song = 'It is a truth universally acknowledged, that a single man in possession of a good fortune, must be in want of a wife. '
    'However little known the feelings or views of such a man may be on his first entering a neighbourhood, this truth is so well fixed in the minds of the surrounding families, '
    'that he is considered as the rightful property of some one or other of their daughters. "My dear Mr. Bennet," said his lady to him one day, "have you heard that Netherfield Park is let at last?" '
    'Mr. Bennet replied that he had not. "But it is," returned she; "for Mrs. Long has just been here, and she told me all about it." Mr. Bennet made no answer. '
    '"Do not you want to know who has taken it?" cried his wife impatiently. "You want to tell me, and I have no objection to hearing it." This was invitation enough.';

/// Runs the read-along page over a silent clock.
void _sing(Library lib, {bool slow = false}) {
  _show(lib, 'pride');
  final p = app.player, n = p.chapterIndex, from = p.chapters[n].a;
  final row = <Object>[];
  var at = from + 600;
  for (final w in _song.split(' ')) {
    final long = 110 + w.length * 42;
    row.addAll([w, at, at + long]);
    at += long + (RegExp(r'[.?!]"?$').hasMatch(w) ? 620 : w.endsWith(',') ? 260 : 25);
  }
  lib.store.setWords('pride', n, 'told', row);
  p.item!.pair = null;
  p
    ..reloadPairing()
    ..ms = from + 300;
  if (slow) p.speed = .25;
  final clock = Stopwatch()..start();
  Timer.periodic(const Duration(milliseconds: 200), (_) => p
    ..ms = from + 300 + clock.elapsedMilliseconds ~/ (slow ? 4 : 1)
    ..reloadPairing());
}

/// A4_GO=welcome:2 shows the third of the first pages.
bool demoWelcome() => (Platform.environment['A4_GO'] ?? '').startsWith('welcome');

/// A buddy named in A4_GO is used, A4_LANG is the language, and A4_SET=theme=light,motionStrength=wild changes settings, before anything is seen.
void dressDemo(App app) {
  final named = (Platform.environment['A4_GO'] ?? '').split(':');
  if (named.first != 'news') app.settings.note('newsSeen', appVersion);
  if (demoWelcome()) app.settings.note('welcomePage', int.tryParse(named.elementAtOrNull(1) ?? ''));
  app.settings.set('lang', Platform.environment['A4_LANG']);
  // A4_GO=lock is the app behind the PIN 4711.
  if (named.first == 'lock') keepPin(app.settings, '4711');
  for (final s in Species.values) {
    if (named.contains(s.name)) {
      app.settings
        ..set('proPreview', true)
        ..set('buddy', s.name);
    }
  }
  for (final e in (Platform.environment['A4_SET'] ?? '').split(',').where((e) => e.contains('='))) {
    final [key, value] = e.split('=');
    app.settings.set(key, bool.tryParse(value) ?? value);
  }
}

/// A4_GO=splash:full plays an opening film, and splash:short:0.35 stops it at that moment. With several moments, like
/// 0.1,0.2, a picture of each goes to the folder A4_SHOTS.
(Opening, List<double>) demoOpening() {
  final go = (Platform.environment['A4_GO'] ?? '').split(':');
  if (go.first != 'splash') return (Opening.none, const []);
  return (Opening.values.asNameMap()[go.elementAtOrNull(1)] ?? Opening.full, [for (final t in (go.elementAtOrNull(2) ?? '').split(',')) ?double.tryParse(t)]);
}

Future<void> demoShot(double at) async {
  final dir = Platform.environment['A4_SHOTS'], view = RendererBinding.instance.renderViews.first;
  if (dir == null) return;
  // Covers and letters may need another frame.
  await Future<void>.delayed(const Duration(milliseconds: 60));
  // ignore: invalid_use_of_protected_member
  final image = await (view.layer! as OffsetLayer).toImage(Offset.zero & view.size);
  final png = await image.toByteData(format: ImageByteFormat.png);
  File('$dir/${at.toStringAsFixed(3)}.png').writeAsBytesSync(png!.buffer.asUint8List());
  if (demoOpening().$2.last == at) exit(0);
}

/// A device that has been read on for a while. The files are holes, so they take no room.
void _fill(Library lib) {
  void hole(String name, int mb) {
    final f = File('${app.dir}/$name')..createSync(recursive: true);
    f.openSync(mode: FileMode.append)
      ..truncateSync(mb << 20)
      ..closeSync();
  }

  hole('speech/demo/a.flac', 212);
  hole('models/kokoro/model.onnx', 126);
  for (final i in lib.everything) {
    i.size = switch (i.kind) { Kind.audio => 210 + i.units, Kind.comic => 160, Kind.pdf => 48, _ => 3 } << 20;
  }
}

/// A sync folder with a tablet in it that went on in three books, or one that is gone.
Future<void> _shared(Library lib, {required bool lost}) async {
  final d = Directory('${app.dir}/shared')..createSync(recursive: true);
  app.settings
    ..set('proPreview', true)
    ..set('syncFolder', lost ? '${app.dir}/gone/shared' : d.path);
  for (final id in const ['time', 'frank']) {
    lib[id]!.place ??= {'page': 7, 's': 7, 'o': 0};
  }
  final all = app.sync.export(), when = DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch;
  all['device'] = {'id': 'tab', 'name': 'tablet'};
  all['tabs'] = <Object>[];
  all['sessions'] = <Object>[];
  all['saved'] = <Object>[];
  all['items'] = [
    for (final r in (all['items'] as List).cast<Map<String, dynamic>>())
      if (const {'time': 209, 'frank': 11, 'pride': 32}[r['id']] case final unit?) {...r, 'unit': unit, 'progress': .8, 'moved': when, 'place': r['id'] == 'pride' ? {'ms': 22000000} : {'page': unit, 's': unit, 'o': 0}},
  ];
  File('${d.path}/tab.all4one.json').writeAsStringSync(jsonEncode(all));
  await app.sync.run();
}

/// The moments of the library: search:moby, filter, next, surprise, party:frank, delete, undo, drop, land, pull, notes,
/// alarm, full, keys, coming:4:23.
Future<bool> _goHome(BuildContext context, String name, List<String> rest) async {
  final lib = app.lib, all = lib.titles.toList();
  Future<void> wait(int ms) => Future<void>.delayed(Duration(milliseconds: ms));
  switch (name) {
    case 'search':
      librarySearch.value = true;
      await wait(300);
      libraryQuery.text = rest.join(':');
      lib.changed();
    case 'filter':
      await openSheet<void>(context, (_) => const FilterSheet());
    case 'next':
      await openNext(context);
    case 'surprise':
      await openSurprise(context);
    case 'party':
      final i = lib[rest.first]!;
      if (rest.contains('series')) {
        i
          ..series = 'Gothic nights'
          ..seriesNo = 1;
        lib['dracula']!
          ..series = 'Gothic nights'
          ..seriesNo = 2;
      }
      lib.setStatus([i], Status.finished);
      bookFinished(i);
    case 'delete':
      await deleteBooks(context, all.take(int.tryParse(rest.firstOrNull ?? '') ?? 7).toList());
    case 'undo':
      await deleteBooks(context, [lib['time']!]);
    case 'drop' || 'land':
      dropDemo!(true, const []);
      for (var k = 0; k < 20; k++) {
        nookSees.value = Offset(700.0 - k * 22, 300 + 20.0 * k);
        await wait(40);
      }
      if (name == 'land') dropDemo!(false, ['Dracula.epub', 'Emma.pdf', 'Little Nemo.cbz']);
    case 'pull':
      await libraryPull.currentState!.go();
    case 'notes':
      showNotes([
        Note(t('import.added', {'n': 12})),
        Note(t('import.paired', {'title': 'Frankenstein'}), action: t('common.open'), onAction: () {}),
        Note(t('import.failed', {'n': 2}), action: t('import.why'), onAction: () {}),
      ]);
    case 'alarm':
      await showAlarm(context, 'Treasure Island.epub', t('import.damaged'));
    case 'full':
      await showAlarm(context, 'Treasure Island.epub', t('import.noSpace'));
    case 'keys':
      await showKeys(context);
    case 'coming':
      final n = int.tryParse(rest.elementAtOrNull(1) ?? '') ?? 23;
      for (var k = int.parse(rest.first); k < n; k++) {
        app.importer.state.value = ImportState(k, n, const ['Dune.epub', 'Emma.epub', 'Persuasion.m4b', 'Middlemarch.epub'][k % 4]);
        await wait(rest.contains('stay') ? 1 << 30 : 700);
        lib.add(Item(id: 'new$k', kind: Kind.ebook, fmt: 'epub', title: const ['Dune', 'Emma', 'Persuasion', 'Middlemarch'][k % 4], author: 'New', addedAt: clock().add(Duration(minutes: k)))..units = 12);
      }
      app.importer.state.value = null;
    default:
      return false;
  }
  return true;
}

/// Opens the frame named in A4_GO, for taking pictures of it.
Future<void> goDemo() async {
  final go = Platform.environment['A4_GO'] ?? '';
  final lib = app.lib;
  final context = shellNav.currentContext!;
  final [name, ...rest] = go.split(':');
  if (name.startsWith('empty')) return lib.remove([for (final i in lib.everything) i.id]);
  if (await _goHome(context, name, rest)) return;
  if (rest.contains('p')) _show(lib, 'pride');
  switch (name) {
    case 'item':
      goToItem(lib[rest.first]!);
    case 'stats':
      shellTab.value = 2;
    case 'history':
      shellTab.value = 1;
    case 'more':
      shellTab.value = 3;
    case 'book':
      goTo(BookStatsScreen(id: rest.first));
    case 'settings':
      goTo(const SettingsScreen());
    case 'language':
      goTo(const LanguagePage());
    case 'listening':
      goTo(const ListeningSettings());
    case 'storage':
      if (rest.contains('full')) _fill(lib);
      goTo(const StorageSettings());
    case 'general':
      goTo(const GeneralSettings());
    case 'appearance':
      goTo(const AppearanceSettings());
    case 'privacy':
      goTo(const PrivacySettings());
    case 'help':
      goTo(const HelpScreen());
    case 'about':
      goTo(const AboutScreen());
    case 'licences':
      goTo(const LicencesScreen());
    case 'buddies':
      goTo(const BuddySettings());
    case 'family':
      goTo(FamilyPage(Style.values.byName(rest.first)));
    case 'reminder':
      await pickTime(context, const TimeOfDay(hour: 20, minute: 0));
    case 'pin':
      unawaited(choosePin(context));
    case 'voice':
      await openSheet<void>(context, (_) => const VoiceSheet(), tall: true);
    case 'pack':
      final k = Pack.all.firstWhere((k) => k.id == rest.first);
      unawaited(needPack(context, k, title: 'Add punctuation', body: 'Puts capital letters, commas and full stops into the text, so each line reads as one thought. It is downloaded once and works offline.'));
      if (rest.contains('go')) await app.packs.download(k);
    case 'tabs':
      goTo(const TabsScreen());
    case 'animations':
      goTo(const MotionSettings());
    case 'places':
      goTo(const PlacesPage());
    case 'gallery':
      final c = controls['${rest.elementAtOrNull(0)}.${rest.elementAtOrNull(1)}'], at = double.tryParse(rest.elementAtOrNull(2) ?? '');
      if (c == null || at == null) return goTo(Gallery(family: Style.values.asNameMap()[rest.firstOrNull] ?? Style.manga));
      await openFilm(app.rootContext, c, at, FxRole.values.asNameMap()[rest.elementAtOrNull(3)] ?? FxRole.read);
    case 'edit':
      goToItem(lib['moby']!);
      await Future<void>.delayed(const Duration(milliseconds: 600));
      if (!context.mounted) return;
      await openSheet<void>(
        context,
        (_) => EditDetails(
          lib['moby']!,
          found: Found(
            year: 1851,
            language: 'English',
            description: 'Ishmael signs on to the whaler Pequod and finds its captain, Ahab, set on hunting the white whale that took his leg.',
          ),
        ),
        tall: true, share: .7,
      );
    case 'wait':
      final book = await DemoWait.book(app);
      unawaited(demoWait!.act(app));
      if (context.mounted) await openBook(context, book, narrate: true);
    case 'open' || 'narrate':
      final i = lib.everything.reduce((a, b) => a.addedAt.isAfter(b.addedAt) || a.id.length > 11 && b.id.length < 11 ? a : b);
      final at = rest.elementAtOrNull(0)?.split(',').map(int.parse).toList();
      await openBook(context, i, place: at == null ? null : {'s': at[0], 'o': at[1], 'page': at[0], 'ms': at[0]}, narrate: name == 'narrate');
    case 'along':
      final a = lib.everything.where((i) => i.isAudio).reduce((a, b) => a.addedAt.isAfter(b.addedAt) ? a : b);
      if (rest.contains('hear')) {
        a
          ..extra['hear'] = true
          ..pair = null;
      }
      app.use(app.player);
      await app.player.open(a, at: int.tryParse(rest.elementAtOrNull(0) ?? ''));
      if (rest.contains('points')) Timer(const Duration(seconds: 25), () => app.packs.download(Pack.points));
      if (context.mounted) await openSound(context, app.player, along: true);
    case 'sync':
      if (rest.isNotEmpty) await _shared(lib, lost: rest.contains('lost'));
      goTo(const SyncScreen());
    case 'ahead':
      final t = lib['time']!;
      await openCard<bool>(context, (_) => SyncPrompt(Ahead(t, 'tablet', clock().subtract(const Duration(minutes: 8)), const {'page': 209}, .88, 209)));
    case 'pro':
      await openPro(context);
    case 'needs':
      _show(lib, 'pride');
      unawaited(openSound(context, app.player));
    case 'sing':
      _sing(lib, slow: rest.contains('slow'));
      openSound(context, app.player, along: true);
    case 'art':
      for (final id in ['pride', 'hound', 'dracula']) {
        app.settings.set('buddy', const {'pride': 'silk', 'hound': 'inko', 'dracula': 'lumen'}[id]);
        debugPrint(await app.live.artwork(lib[id]!));
        debugPrint(await app.live.banner(lib[id]!));
      }
    case 'player':
      _show(lib, rest.first);
      openSound(context, app.player);
    default:
      await goRead(name, rest, lib.everything.reduce((a, b) => a.addedAt.isAfter(b.addedAt) || a.id.length > 11 && b.id.length < 11 ? a : b), (id) => _show(lib, id));
  }
}

/// A4_FROM is a folder on some server to take the downloads from, and A4_FREE
/// the bytes this device pretends to have left.
Uri demoFrom(Pack k) {
  final from = Platform.environment['A4_FROM'];
  return from == null ? Uri.parse(k.url) : Uri.parse('$from/${Uri.parse(k.url).pathSegments.last}');
}

int? demoFree(String dir) => int.tryParse(Platform.environment['A4_FREE'] ?? '') ?? freeSpace(dir);

double demoTop() => max(0, double.tryParse(Platform.environment['A4_TOP'] ?? '') ?? 0);

double demoText() => double.tryParse(Platform.environment['A4_TEXT'] ?? '') ?? 1;

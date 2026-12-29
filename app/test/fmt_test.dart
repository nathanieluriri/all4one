import 'dart:convert';
import 'dart:io';

import 'package:all4one/data/fmt.dart';
import 'package:all4one/data/lang.dart';
import 'package:all4one/data/models.dart';
import 'package:all4one/data/open_library.dart';
import 'package:all4one/data/sync.dart';
import 'package:all4one/platform/work.dart';
import 'package:all4one/theme/tokens.dart';
import 'package:all4one/ui/app.dart';
import 'package:all4one/ui/book_stats_screen.dart';
import 'package:all4one/ui/item_actions.dart';
import 'package:all4one/ui/item_screen.dart';
import 'package:all4one/ui/library_screen.dart';
import 'package:all4one/ui/shell.dart';
import 'package:all4one/ui/sync_screen.dart';
import 'package:all4one/ui/tabs_screen.dart';
import 'package:all4one/ui/widgets.dart' show NoteLayer, askText, openCard, openSheet;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

/// Every text of the app 40 % longer, as other languages can be.
String _long() {
  final books = jsonDecode(File('assets/lang/en.json').readAsStringSync()) as Map<String, dynamic>;
  String more(String s) {
    if (s.trim().length < 3) return s;
    final words = s.replaceAll(RegExp(r'\{\w+\}'), '').trimLeft();
    return s + words.substring(0, (words.length * .4).round());
  }

  return jsonEncode({for (final e in books.entries) e.key: e.key.startsWith('fmt.comma') ? e.value : e.value is String ? more(e.value as String) : {for (final v in (e.value as Map).entries) v.key: more(v.value as String)}});
}

void main() {
  tearDown(() {
    Lang.code = 'en';
    clock = DateTime.now;
  });

  void speak(String code, Map<String, Object> words) {
    Lang.put(code, jsonEncode(words));
    Lang.code = code;
  }

  test('dates, times and sizes follow the language', () {
    final d = DateTime(2026, 12, 29, 9, 5);
    clock = () => d;
    expect([date(d), date(d, 'MMM d, y'), date(d, 'dd/MM/y'), date(d, 'y-MM-dd'), dayName(d), clockTime(d)], ['29 Dec 2026', 'Dec 29, 2026', '29/12/2026', '2026-12-29', 'Tue 29 Dec', '09:05']);
    expect([when(d), when(DateTime(2026, 12, 28, 23)), when(DateTime(2026, 3)), ago(DateTime(2026, 12, 29, 9, 4)), ago(DateTime(2026, 12, 28, 1)), ago(DateTime(2026, 3))], ['Today', 'Yesterday', '1 Mar 2026', '1 min ago', 'yesterday', '1 Mar 2026']);
    expect([span(0), span(20), span(720), span(11100), percent(.004), percent(.5), speed(1.5), speed(1.25), bytes(5 << 20), bytes(3 << 29)], ['0m', '20s', '12m', '3h 05m', '1%', '50%', '1.5x', '1.25x', '5.0 MB', '1.5 GB']);

    speak('de', {'fmt.date': '{d}. {month} {y}', 'fmt.month.12': 'Dez.', 'fmt.percent': '{n}\u00a0%'});
    expect([date(d), date(d, 'dd/MM/y'), percent(.5), speed(1.5), bytes(5 << 20), decimal(12, 0)], ['29. Dez. 2026', '29/12/2026', '50\u00a0%', '1,5x', '5,0 MB', '12']);
    speak('ja', {'fmt.date': '{y}年{month}{d}日', 'fmt.month.12': '12月'});
    expect([date(d), speed(1.5)], ['2026年12月29日', '1.5x']);
  });

  test('kinds of files are counted in words of their own', () {
    expect([formatName('epub'), formatName('md'), formatName('flac'), formatCount('epub', 1), formatCount('pdf', 2), formatCount('cbz', 1), formatCount('flac', 3)], ['EPUB ebooks', 'Markdown files', 'FLAC audio', '1 book', '2 files', '1 comic', '3 audiobooks']);
  });

  test('the tabs of the app speak the language, and those of the reader do not', () {
    final tab = ShelfTab(id: 'reading', name: 'Reading', kind: TabKind.custom, pos: 0);
    speak('de', {'tabs.reading': 'Am Lesen'});
    expect(tab.title, 'Am Lesen');
    tab.name = 'Bedtime';
    expect(tab.title, 'Bedtime');
  });

  test('the language of a book is shown in the words of the reader and kept as a code', () {
    expect([languageName('fre'), languageName('en-GB'), languageName('German'), languageName('Klingon'), languageName(''), languageName(null)], ['French', 'English', 'German', 'Klingon', null, null]);
    speak('de', {'fmt.language.fr': 'Französisch'});
    expect([languageName('fr'), languageId('französisch'), languageId('French'), languageId('Klingon')], ['Französisch', 'fr', 'fr', 'Klingon']);
  });

  test('a job changes its name with the language', () async {
    await Work.run(() => t('import.adding'), (p) async {
      expect(p.label, 'Adding books');
      speak('de', {'import.adding': 'Bücher kommen dazu'});
      expect(p.label, 'Bücher kommen dazu');
    });
  });

  group('texts that are 40 % longer fit 360 x 640 with large letters:', () {
    late Directory dir;
    setUpAll(() async {
      final font = FontLoader('Reddit Sans');
      for (final f in Directory('assets/fonts').listSync().whereType<File>().where((f) => p.basename(f.path).startsWith('RedditSans-') && f.path.endsWith('.ttf'))) {
        font.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
      }
      await font.load();
    });
    setUp(() {
      dir = Directory.systemTemp.createTempSync('a4long');
      app = App.open(dir.path);
      app.settings.set('motion', false);
      Lang.put('de', _long());
      Lang.code = 'de';
      final now = DateTime.now();
      for (final (n, kind) in Kind.values.indexed) {
        final i = Item(id: 'b$n', kind: kind, fmt: const ['epub', 'cbz', 'pdf', 'm4b'][n], title: 'A book with a name $n', author: 'Someone Wells', addedAt: now)
          ..units = 12
          ..unit = 3
          ..durationMs = 7200000
          ..progress = .3
          ..place = n == 3 ? {'ms': 1000} : n == 0 ? {'s': 0, 'o': 100} : {'page': 3}
          ..extra = {'lens': [1000, 1000]}
          ..status = Status.reading
          ..openedAt = now
          ..startedAt = now
          ..tags = ['Sea stories'];
        app.lib.add(i, chapters: [for (var c = 0; c < 12; c++) n == 3 ? Chapter('Chapter ${c + 1}', c * 600000, (c + 1) * 600000) : Chapter('Chapter ${c + 1}', 0, c * 80)]);
        for (final act in Act.values) {
          app.lib.addSession(Session(id: '$n$act', item: i.id, fmt: i.fmt, act: act, start: now, seconds: 4000 + n * 900, from: 0, to: .3));
        }
      }
      app.lib.setStatus([app.lib['b1']!], Status.finished);
    });
    tearDown(() {
      app.store.close();
      dir.deleteSync(recursive: true);
    });

    Future<BuildContext> show(WidgetTester t, Widget home, {double width = 360}) async {
      t.view
        ..physicalSize = Size(width, 640)
        ..devicePixelRatio = 1;
      addTearDown(t.view.reset);
      t.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await t.pumpWidget(A4Theme(
        colors: A4Colors.night,
        child: MaterialApp(navigatorKey: app.navigator, theme: ThemeData(fontFamily: 'Reddit Sans'), builder: (_, child) => NoteLayer(child: child!), home: Material(child: home)),
      ));
      await t.pump(const Duration(seconds: 1));
      return t.element(find.byWidget(home));
    }

    Future<void> down(WidgetTester t) async {
      for (var i = 0; i < 6; i++) {
        final list = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).hitTestable();
        if (list.evaluate().isEmpty) break;
        await t.drag(list.last, const Offset(0, -350), warnIfMissed: false);
        await t.pump(const Duration(milliseconds: 400));
      }
    }

    Future<void> end(WidgetTester t) async {
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 12));
    }

    for (final width in [360.0, 1000.0]) {
      testWidgets('the four main pages, $width wide', (t) async {
        await show(t, const Shell(), width: width);
        for (final n in [0, 1, 2, 3]) {
          shellTab.value = n;
          await t.pump(const Duration(milliseconds: 600));
          await down(t);
        }
        shellTab.value = 0;
        await end(t);
      });
    }

    final pages = {
      'an empty library': () {
        app.lib.remove([for (final i in app.lib.everything) i.id]);
        return const LibraryScreen();
      },
      'an ebook': () => const ItemScreen(id: 'b0'),
      'an audiobook': () => const ItemScreen(id: 'b3'),
      'its numbers': () => const BookStatsScreen(id: 'b3'),
      'the numbers of a book': () => const BookStatsScreen(id: 'b0'),
      'the tabs': () => const TabsScreen(),
      'sync': () {
        app.settings
          ..set('proPreview', true)
          ..set('syncFolder', '/x');
        return const SyncScreen();
      },
    };
    for (final e in pages.entries) {
      testWidgets(e.key, (t) async {
        await show(t, e.value());
        await down(t);
        await end(t);
      });
    }

    final sheets = <String, void Function(BuildContext)>{
      'the filter': (c) => openSheet<void>(c, (_) => const FilterSheet()),
      'adding to tabs': (c) => addToTabs(c, {'b0', 'b1'}),
      'details': (c) => openSheet<void>(c, (_) => EditDetails(app.lib['b0']!, found: Found(year: 1851, language: 'eng', description: 'A whale'))),
      'deleting': (c) => deleteBooks(c, [app.lib['b0']!]),
      'linking': (c) => linkOther(c, app.lib['b0']!),
      'a name': (c) => askText(c, 'A name'),
      'a place far ahead': (c) => openCard<bool>(c, (_) => SyncPrompt(Ahead(app.lib['b2']!, 'Windows computer', DateTime.now(), const {'page': 9}, .88, 9))),
    };
    for (final e in sheets.entries) {
      testWidgets(e.key, (t) async {
        final c = await show(t, const SizedBox.expand());
        e.value(c);
        await t.pump(const Duration(seconds: 1));
        await down(t);
        await end(t);
      });
    }
  });
}

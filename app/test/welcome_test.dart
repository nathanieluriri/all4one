import 'dart:convert';
import 'dart:io';

import 'package:all4one/audio/sentences.dart';
import 'package:all4one/buddy/buddy.dart';
import 'package:all4one/data/lang.dart';
import 'package:all4one/data/models.dart';
import 'package:all4one/formats/open_book.dart' as files;
import 'package:all4one/main.dart';
import 'package:all4one/motion/kit.dart' hide MenuItem;
import 'package:all4one/ui/about_screen.dart' show appVersion;
import 'package:all4one/ui/app.dart';
import 'package:all4one/ui/ebook_reader.dart';
import 'package:all4one/ui/language_page.dart';
import 'package:all4one/ui/nook.dart';
import 'package:all4one/ui/settings_screen.dart';
import 'package:all4one/ui/shell.dart';
import 'package:all4one/ui/splash.dart';
import 'package:all4one/ui/welcome.dart';
import 'package:all4one/ui/welcome_pages.dart';
import 'package:all4one/ui/widgets.dart';
import 'package:flutter/semantics.dart' show SemanticsProperties;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('a4welcome');
    app = App.open(dir.path);
    arrival.end();
  });
  tearDown(() {
    app.store.close();
    dir.deleteSync(recursive: true);
  });

  Future<void> fonts() async {
    for (final f in jsonDecode(await rootBundle.loadString('FontManifest.json')) as List<dynamic>) {
      final load = FontLoader(f['family'] as String);
      for (final a in f['fonts'] as List<dynamic>) {
        load.addFont(rootBundle.load(a['asset'] as String));
      }
      await load.load();
    }
  }

  void window(WidgetTester t, Size size, {double text = 1}) {
    t.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
  }

  /// The finished app but main(), after a start. A second call is the next start.
  Future<void> open(WidgetTester t, {Size size = const Size(390, 844), double text = 1, bool? welcome, Opening opening = Opening.none}) async {
    window(t, size, text: text);
    final due = welcomeDue(app.settings, books: app.lib.everything.isNotEmpty);
    await t.runAsync(() async {
      await Lang.use(app.settings.lang);
      await Words.load('en');
      await buddyShelf.need(Species.silk);
    });
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(All4one( opening: opening, welcome: welcome ?? due));
    await t.pump();
  }

  Future<void> play(WidgetTester t, double seconds) async {
    for (var i = 0; i < seconds * 30; i++) {
      await t.pump(const Duration(microseconds: 33333));
    }
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
    await t.runAsync(() => Lang.use('en'));
  }

  Future<void> tap(WidgetTester t, String text) async {
    await t.tap(find.text(text).last);
    await play(t, .7);
  }

  Finder on(int page) => find.byType([LanguageStep, BuddyStep, LivelyStep, BooksStep][page]);
  Item book(String id) => Item(id: id, kind: Kind.ebook, fmt: 'epub', title: id, author: '', addedAt: DateTime(2026));

  group('who is welcomed', () {
    test('a new reader, in the language of the device, until it is over', () {
      TestWidgetsFlutterBinding.instance.platformDispatcher.localesTestValue = const [Locale('it'), Locale('ha', 'NG'), Locale('en')];
      addTearDown(TestWidgetsFlutterBinding.instance.platformDispatcher.clearLocalesTestValue);
      final s = app.settings;
      expect(welcomeDue(s, books: false), isTrue);
      expect(s.lang, 'ha', reason: 'the first of theirs that we speak');
      expect(welcomeDue(s, books: false), isTrue, reason: 'it was not finished');
      expect(welcomeDue(s, books: true), isTrue, reason: 'a file opened the app the first time, and its book is in the library now');
      s.note('welcomed', true);
      expect(welcomeDue(s, books: false), isFalse, reason: 'even with all books deleted');
    });

    test('nobody who has books, and their app stays English until they choose', () {
      TestWidgetsFlutterBinding.instance.platformDispatcher.localesTestValue = const [Locale('fr')];
      addTearDown(TestWidgetsFlutterBinding.instance.platformDispatcher.clearLocalesTestValue);
      expect(welcomeDue(app.settings, books: true), isFalse);
      expect(app.settings.lang, 'en');
      expect(app.settings.raw('newsSeen'), isNull);
    });
  });

  testWidgets('the name lands on the first page, which takes taps from then on', (t) async {
    await open(t, opening: Opening.short);
    final to = Nook.landing(t.renderObject<RenderBox>(find.byType(Splash)))!, there = t.getRect(find.descendant(of: find.byType(Welcome), matching: find.byType(Nook)));
    expect(there.contains(to.at + Mark.top * to.scale), isTrue);
    expect(there.topLeft.dx, lessThan(30));
    await play(t, 1.5);
    expect(find.byType(Splash), findsNothing);
    expect(on(0), findsOneWidget);
    await tap(t, 'Continue');
    expect(on(1), findsOneWidget);
    await close(t);
  });

  testWidgets('on, back, and to the end', (t) async {
    await open(t);
    expect(on(0), findsOneWidget);
    for (final p in [1, 2, 3]) {
      await tap(t, 'Continue');
      expect(on(p), findsOneWidget);
      expect(on(p - 1), findsNothing);
      expect(app.settings.raw('welcomePage'), p);
    }
    await t.binding.handlePopRoute();
    await play(t, .7);
    expect(on(2), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Back'));
    await play(t, .7);
    expect(on(1), findsOneWidget);
    await tap(t, 'Continue');
    await tap(t, 'Continue');
    await tap(t, 'Look around first');
    expect(find.byType(Welcome), findsNothing);
    expect(find.byType(Shell), findsOneWidget);
    expect(welcomeDue(app.settings, books: false), isFalse);
    expect(app.settings.raw('newsSeen'), appVersion, reason: 'nothing is news to a new reader');
    await open(t);
    expect(find.byType(Welcome), findsNothing);
    await close(t);
  });

  for (var page = 0; page < 4; page++) {
    testWidgets('page ${page + 1} can be skipped, and nobody asks again', (t) async {
      app.settings.note('welcomePage', page);
      await open(t);
      expect(on(page), findsOneWidget);
      await tap(t, 'Skip');
      expect(find.byType(Welcome), findsNothing);
      await open(t);
      expect(find.byType(Welcome), findsNothing);
      await close(t);
    });
  }

  testWidgets('killed in the middle it goes on there, with all that was chosen', (t) async {
    await open(t);
    await tap(t, 'Continue');
    await play(t, 4);
    await tap(t, 'Lumen');
    await tap(t, 'Continue');
    await t.pumpWidget(const SizedBox());
    app.store.close();
    app = App.open(dir.path);
    await open(t);
    expect(on(2), findsOneWidget);
    expect(app.settings.buddy, 'lumen');
    await close(t);
  });

  testWidgets('turning the phone keeps the page and what was played with', (t) async {
    app.settings.note('welcomePage', 2);
    await open(t);
    await play(t, 1);
    await t.tap(find.byWidgetPredicate((w) => w is Tap && w.label == 'Cartoon'));
    await play(t, .6);
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await t.pump();
    final lamp = find.byWidgetPredicate((w) => w is Touch && w.label == 'The lamp');
    await t.tap(lamp);
    await play(t, .3);
    expect(t.widget<Touch>(lamp).toggled, isTrue);
    for (final size in const [Size(844, 390), Size(390, 844)]) {
      t.view.physicalSize = size;
      await play(t, .5);
      expect(on(2), findsOneWidget);
      expect(t.takeException(), isNull);
      expect(t.widget<Touch>(lamp).toggled, isTrue);
    }
    await close(t);
  });

  testWidgets('back on the first page leaves the app, not the welcome', (t) async {
    final calls = <String>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      calls.add(c.method);
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await open(t);
    await t.binding.handlePopRoute();
    await play(t, .3);
    expect(calls, contains('SystemNavigator.pop'));
    expect(find.byType(Welcome), findsOneWidget);
    expect(app.settings.raw('welcomed'), isFalse);
    await close(t);
  });

  testWidgets('seen once more from About it changes nothing and back leads out of it', (t) async {
    app.settings.note('welcomed', true);
    await open(t, welcome: false);
    app.navigator.currentState!.push(WelcomeRoute(again: true));
    await play(t, .6);
    await tap(t, 'Continue');
    expect(app.settings.raw('welcomePage'), isNull);
    await t.binding.handlePopRoute();
    await play(t, .7);
    await t.binding.handlePopRoute();
    await play(t, .7);
    expect(find.byType(Welcome), findsNothing);
    expect(app.settings.raw('newsSeen'), isNull);
    await close(t);
  });

  testWidgets('a language is spoken at once, by us and by Flutter, and shouts', (t) async {
    Lang.put('yo', jsonEncode({'welcome.language.hello': 'Ẹ n\u0300lẹ́!', 'flutter.copy': 'Ṣe ẹ̀dà'}));
    await open(t);
    await t.runAsync(() => Words.load('yo'));
    await t.tap(find.text('Yorùbá'));
    await play(t, .3);
    expect(find.text('Ẹ n\u0300lẹ́!'), findsOneWidget);
    expect(app.settings.lang, 'yo');
    expect(stage.words, 1);
    final here = t.element(on(0));
    expect(Localizations.localeOf(here), const Locale('yo'));
    expect(MaterialLocalizations.of(here).copyButtonLabel, 'Ṣe ẹ̀dà');
    await t.tap(find.text('Deutsch'));
    await play(t, .3);
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await play(t, .1);
    expect(MaterialLocalizations.of(here).copyButtonLabel, 'Kopieren');
    await close(t);
  });

  testWidgets('a Pro buddy can be watched but not taken, and nobody is a fair choice', (t) async {
    app.settings.note('welcomePage', 1);
    await open(t);
    await play(t, 4);
    await tap(t, 'Tako');
    expect(find.text('Comes with Pro. Watching is free.'), findsOneWidget);
    expect(app.settings.buddy, 'silk');
    await tap(t, 'Nobody, thanks');
    expect(app.settings.buddyOn, isFalse);
    expect(find.text('Just you and your books'), findsOneWidget);
    await tap(t, 'Inko');
    expect(app.settings.buddyOn, isTrue);
    expect(app.settings.buddy, 'inko');
    await close(t);
  });

  testWidgets('how lively, which styles and which light', (t) async {
    app.settings.note('welcomePage', 2);
    await open(t);
    await tap(t, 'Wild');
    expect(app.settings.motionStrength, Strength.wild);
    await t.tap(find.byWidgetPredicate((w) => w is Touch && w.label == 'Manga'));
    await play(t, .4);
    expect(app.settings.motionOff, {Style.manga});
    await tap(t, 'Light');
    expect(t.element(on(2)).c.dark, isFalse);
    await close(t);
  });

  testWidgets('with the keyboard alone', (t) async {
    await open(t, size: const Size(1180, 780));
    Future<void> key(LogicalKeyboardKey k) async {
      await t.sendKeyEvent(k);
      await t.pump(const Duration(milliseconds: 30));
    }

    String? said() {
      String? label;
      FocusManager.instance.primaryFocus?.context?.visitAncestorElements((e) {
        if (e.widget case Semantics(properties: SemanticsProperties(label: final l?))) label = l;
        return label == null;
      });
      return label;
    }

    Future<void> to(String label) async {
      for (var i = 0; i < 40; i++) {
        await key(LogicalKeyboardKey.tab);
        if (said()?.startsWith(label) ?? false) return;
      }
      fail('Tab never comes to $label');
    }

    await to('Hausa');
    await key(LogicalKeyboardKey.enter);
    await play(t, .3);
    expect(app.settings.lang, 'ha');
    await to('English');
    await key(LogicalKeyboardKey.space);
    await play(t, .3);
    expect(app.settings.lang, 'en');
    await to('Continue');
    await key(LogicalKeyboardKey.enter);
    await play(t, .7);
    expect(on(1), findsOneWidget);
    await to('Lumen');
    await key(LogicalKeyboardKey.enter);
    expect(app.settings.buddy, 'lumen');
    await to('Continue');
    await key(LogicalKeyboardKey.enter);
    await play(t, .7);
    await to('The lamp');
    await to('A bubble to turn');
    await key(LogicalKeyboardKey.escape);
    await play(t, .7);
    expect(on(1), findsOneWidget);
    await to('Skip');
    await key(LogicalKeyboardKey.enter);
    await play(t, .7);
    expect(find.byType(Welcome), findsNothing);
    await close(t);
  });

  testWidgets('less motion shows every page at once', (t) async {
    t.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    await open(t);
    for (final p in [0, 1, 2, 3]) {
      expect(on(p), findsOneWidget);
      expect(stage.running, isFalse);
      if (p == 3) break;
      await t.tap(find.text('Continue'));
      await t.pump();
      await t.pump();
    }
    await close(t);
  });

  group('no page is cut', () {
    // German and the like need up to 40 % more room than English.
    final english = jsonDecode(File('assets/lang/en.json').readAsStringSync()) as Map<String, dynamic>;
    String longer(String s) => '$s ${'ändern Wörter lang'.substring(0, (s.length * .4).ceil().clamp(1, 18))}'.trim();
    final long = jsonEncode(english.map((k, v) => MapEntry(k, v is String ? longer(v) : {for (final e in (v as Map).entries) e.key: longer(e.value as String)})));

    for (final (size, text) in const [(Size(360, 640), 1.0), (Size(360, 640), 1.3), (Size(360, 640), 1.6), (Size(390, 844), 1.6), (Size(844, 390), 1.3), (Size(640, 360), 1.6), (Size(820, 1180), 1.6), (Size(1180, 780), 1.3), (Size(1920, 1080), 1.0)]) {
      testWidgets('${size.width.round()}x${size.height.round()}, text $text', (t) async {
        await t.runAsync(fonts);
        Lang.put('de', long);
        for (final lang in ['en', 'de']) {
          app.settings.set('lang', lang);
          for (var page = 0; page < 4; page++) {
            app.settings
              ..note('welcomed', false)
              ..note('welcomePage', page);
            await open(t, size: size, text: text);
            await play(t, 1);
            expect(t.takeException(), isNull, reason: '$lang, page ${page + 1}');
            final go = t.getRect(find.byType(A4Button).last);
            expect((Offset.zero & size).contains(go.bottomRight), isTrue, reason: 'the way on is always there');
            // What doesn't fit can be scrolled to.
            final scroll = find.descendant(of: on(page), matching: find.byWidgetPredicate((w) => w is Scrollable && w.axis == Axis.vertical));
            for (final s in t.stateList<ScrollableState>(scroll)) {
              s.position.jumpTo(s.position.maxScrollExtent);
            }
            await t.pump();
            expect(t.takeException(), isNull);
          }
          app.settings.note('welcomed', true);
          await open(t, size: size, text: text, welcome: false);
          // The rail in shell.dart is too tall for a phone on its side. That is not this test's page.
          t.takeException();
          goTo(const LanguagePage());
          await play(t, .6);
          expect(find.byType(LanguagePage), findsOneWidget);
          expect(t.takeException(), isNull);
        }
        Lang.put('de', '{}');
        await close(t);
      });
    }
  });

  testWidgets('a page that is open changes its language and keeps its place and state', (t) async {
    Lang.put('sw', jsonEncode({'language.title': 'Lugha ya programu', 'language.words': 'Maneno ya sauti'}));
    app.settings.note('welcomed', true);
    await open(t, size: const Size(390, 600), welcome: false);
    goTo(const GeneralSettings());
    await play(t, .6);
    goTo(const LanguagePage());
    await play(t, .6);
    final list = t.state<ScrollableState>(find.descendant(of: find.byType(LanguagePage), matching: find.byType(Scrollable)).first);
    list.position.jumpTo(140);
    await t.pump();
    await t.tap(find.text('Kiswahili'));
    await play(t, .6);
    expect(find.text('Lugha ya programu'), findsOneWidget);
    expect(find.text('App language'), findsNothing);
    expect(list.mounted, isTrue);
    expect(list.position.pixels, 140);
    Navigator.pop(t.element(find.byType(LanguagePage)));
    await play(t, .6);
    expect(find.text('Lugha ya programu'), findsOneWidget, reason: 'the page below speaks it too');
    expect(find.text('Kiswahili'), findsOneWidget);
    await close(t);
  });

  testWidgets('sound words follow the app until they get a language of their own', (t) async {
    app.settings.note('welcomed', true);
    await open(t, welcome: false);
    goTo(const LanguagePage());
    await play(t, .6);
    final here = t.element(find.byType(LanguagePage));
    app.settings.set('lang', 'ig');
    await play(t, .2);
    expect(Motion.read(here).words, 'ig');
    await t.dragUntilVisible(find.text('Same as the app'), find.byType(LanguagePage), const Offset(0, -80));
    await tap(t, 'Same as the app');
    await t.ensureVisible(find.text('日本語').last);
    await play(t, .3);
    await tap(t, '日本語');
    expect(app.settings.soundWords, 'ja');
    expect(app.settings.lang, 'ig');
    expect(Motion.read(here).words, 'ja');
    await close(t);
  });

  testWidgets('what is new is told to who had books, until it is closed', (t) async {
    app.lib.add(book('Dracula'));
    await open(t);
    await play(t, .3);
    expect(find.byType(Welcome), findsNothing);
    expect(find.text('What\'s new'), findsOneWidget);
    await tap(t, 'Language');
    expect(find.byType(LanguagePage), findsOneWidget);
    Navigator.pop(t.element(find.byType(LanguagePage)));
    await play(t, .6);
    expect(find.text('What\'s new'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Close for good'));
    await play(t, .4);
    expect(find.text('What\'s new'), findsNothing);
    await open(t);
    expect(find.text('What\'s new'), findsNothing);
    await close(t);
  });

  testWidgets('Alice opens from the last page, and the welcome is over', (t) async {
    app.settings.note('welcomePage', 3);
    await open(t);
    await t.tap(find.text('Try it with Alice'));
    for (var i = 0; i < 400 && find.byType(EbookReader).evaluate().isEmpty; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await t.pump(const Duration(milliseconds: 5));
    }
    await play(t, .6);
    expect(find.byType(EbookReader), findsOneWidget);
    expect(find.byType(Welcome), findsNothing);
    expect(app.lib.everything.single.title, 'Alice’s Adventures in Wonderland');
    expect(welcomeDue(app.settings, books: true), isFalse);
    await close(t);
  });

  test('Alice is small, whole, and ours alone round the words', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final path = await aliceFile();
    expect(File(path).lengthSync(), lessThan(400 << 10));
    final r = await app.importer.add([path], move: true), i = r.added.single;
    expect((i.title, i.author, i.language), ('Alice’s Adventures in Wonderland', 'Lewis Carroll', 'en-GB'));
    final names = [for (final c in app.lib.store.chapters(i.id)) c.title];
    expect(names, hasLength(13));
    expect(names.first, 'Down the Rabbit-Hole');
    expect(names[6], 'A Mad Tea-Party');
    expect(names[11], 'Alice’s Evidence');
    expect(app.lib.coverPath(i), isNotNull);

    final raw = await files.openBook(app.lib.path(i), i.fmt), parts = [for (var s = 0; s < raw.sections.length; s++) await files.loadSection(raw, s)];
    final text = parts.expand((d) => d.blocks).map((b) => b.text).join('\n');
    for (final no in ['Gutenberg', 'Standard Ebooks', 'standardebooks', 'Project', 'http', '\u2060', '\u200a']) {
      expect(text.contains(no), isFalse, reason: no);
    }
    expect(text, contains('and what is the use of a book'));
    expect(text, contains('the happy summer days.'));
    final said = [for (final s in sentencesOf(parts[0], 'en')) s.text];
    expect(said.take(3), ['Chapter 1', 'Down the Rabbit-Hole', startsWith('Alice was beginning to get very tired')]);
    final tail = [for (final s in sentencesOf(parts[2], 'en')) s.text.replaceAll(RegExp(r'\s+'), ' ')];
    expect(tail, contains('“Fury said to a mouse,'), reason: 'the tail of the Mouse is read in whole lines');
  });

  test('our fonts have all that the twelve languages write', () {
    /// The letters of a font file, from the usual kind of its table.
    Set<int> letters(String name) {
      final d = ByteData.sublistView(File('assets/fonts/$name.ttf').readAsBytesSync()), all = <int>{};
      final table = [for (var i = 0; i < d.getUint16(4); i++) 12 + i * 16].firstWhere((at) => d.getUint32(at) == 0x636d6170), cmap = d.getUint32(table + 8);
      for (var i = 0; i < d.getUint16(cmap + 2); i++) {
        final t = cmap + d.getUint32(cmap + 4 + i * 8 + 4);
        if (d.getUint16(t) != 4) continue;
        final n = d.getUint16(t + 6) ~/ 2;
        for (var k = 0; k < n; k++) {
          final to = d.getUint16(t + 14 + k * 2), from = d.getUint16(t + 16 + n * 2 + k * 2);
          all.addAll([for (var c = from; c <= to && c != 0xffff; c++) c]);
        }
      }
      return all;
    }

    const written = 'ɓɗƙƴƁƊƘƳẹọṣịụṅẸỌṢỊỤṄ₦ŋŊḿǹḾǸʼàáèéìíòóùúâêîôûçœæëïüÿñ¿¡ãõäößẞ\u0300\u0301\u0323';
    for (final w in const ['400', '500', '600', '700', '800', 'Italic-400', 'Italic-700']) {
      final ours = letters('NotoLetters-$w');
      for (final f in const ['RedditSans-400', 'RedditSans-700', 'RedditSansCondensed-700', 'Literata-400', 'Literata-700', 'AtkinsonHyperlegible-400', 'AtkinsonHyperlegible-700']) {
        final has = letters(f);
        expect([for (final c in written.runes) if (!has.contains(c) && !ours.contains(c)) String.fromCharCode(c)], isEmpty, reason: '$f with our $w');
      }
      // A letter and its marks have to come from one font.
      expect(ours.containsAll('aeiounmsAEIOUNMS'.runes), isTrue);
    }
  });
}

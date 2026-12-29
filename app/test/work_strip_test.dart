import 'dart:async';
import 'dart:io';

import 'package:all4one/audio/live.dart';
import 'package:all4one/audio/packs.dart';
import 'package:all4one/data/importer.dart';
import 'package:all4one/data/models.dart';
import 'package:all4one/platform/work.dart';
import 'package:all4one/theme/tokens.dart';
import 'package:all4one/ui/app.dart';
import 'package:all4one/ui/settings_screen.dart';
import 'package:all4one/ui/matching.dart';
import 'package:all4one/ui/pack_sheet.dart';
import 'package:all4one/ui/player_screen.dart';
import 'package:all4one/ui/shell.dart';
import 'package:all4one/ui/widgets.dart' show NoteLayer, showNote;
import 'package:all4one/ui/work_strip.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

/// What the reader sees of the work that goes on, wherever they are.
void main() {
  late Directory dir;
  late _Packs packs;
  setUpAll(() async {
    final font = FontLoader('Reddit Sans');
    for (final f in Directory('assets/fonts').listSync().whereType<File>().where((f) => p.basename(f.path).startsWith('RedditSans') && p.basename(f.path).startsWith('RedditSans-') && f.path.endsWith('.ttf'))) {
      font.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
    }
    await font.load();
  });
  setUp(() {
    dir = Directory.systemTemp.createTempSync('a4strip');
    packs = _Packs(p.join(dir.path, 'models'));
    app = App.open(dir.path, packs: packs);
    app.settings.set('motion', false);
  });
  tearDown(() {
    Work.reset();
    Live.phone = null;
    app.store.close();
    dir.deleteSync(recursive: true);
  });

  Future<void> show(WidgetTester t, Widget home, {Size size = const Size(390, 844), double text = 1, A4Colors? colours}) async {
    t.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.pumpWidget(A4Theme(
      colors: colours ?? A4Colors.night,
      child: MaterialApp(navigatorKey: app.navigator, theme: ThemeData(fontFamily: 'Reddit Sans'), builder: (_, child) => NoteLayer(child: child!), home: home),
    ));
    await t.pump();
  }

  Future<void> end(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 12));
  }

  Item audiobook() {
    final i = Item(id: 'a', kind: Kind.audio, fmt: 'mp3', title: 'The Long Letter', author: 'Someone', addedAt: DateTime(2026))
      ..file = 'a.mp3'
      ..durationMs = 180000;
    app.lib.add(i, chapters: [for (var n = 0; n < 3; n++) Chapter('$n', n * 60000, (n + 1) * 60000)]);
    app.player
      ..item = i
      ..chapters = app.lib.store.chapters('a');
    return i;
  }

  testWidgets('is on every main screen, says what, how far, and stops it', (t) async {
    await show(t, const Shell());
    expect(find.text('Stop'), findsNothing);
    final done = Completer<void>();
    late Progress step;
    final job = Work.run('Getting punctuation', (p) {
      step = p;
      return done.future;
    }, about: Pack.points, onStop: (_) => done.complete());
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('Getting punctuation'), findsNothing, reason: 'what is over in a moment never shows');
    await t.pump(const Duration(milliseconds: 500));
    step(.5, '15 MB of 29 MB');
    await t.pump();
    for (final tab in ['History', 'Stats', 'More', 'Library']) {
      await t.tap(find.text(tab).last);
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('Getting punctuation').hitTestable(), findsOneWidget, reason: tab);
      expect(find.text('15 MB of 29 MB'), findsOneWidget);
    }
    await t.tap(find.text('Getting punctuation'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(ListeningSettings), findsOneWidget, reason: 'a tap opens where it belongs');
    expect(find.text('Getting punctuation').hitTestable(), findsOneWidget);
    await t.tap(find.text('Getting punctuation'));
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(ListeningSettings, skipOffstage: false), findsOneWidget, reason: 'but only once');
    await t.tap(find.text('Stop'));
    await job;
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Getting punctuation'), findsNothing);
    await end(t);
  });

  testWidgets('one strip for several, with a Stop for each', (t) async {
    await show(t, const Shell(), size: const Size(360, 640), text: 1.6);
    final all = [for (var i = 0; i < 3; i++) Completer<void>()], stopped = <int>[];
    for (final (i, c) in all.indexed) {
      unawaited(Work.run('Job $i', (_) => c.future, onStop: (_) => stopped.add(i)));
    }
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    expect(find.text('3 things are getting ready'), findsOneWidget);
    await t.tap(find.text('Show'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Stop'), findsNWidgets(3));
    await t.tap(find.text('Stop').at(1));
    await t.pump();
    expect(stopped, [1]);
    expect(find.text('Stop'), findsNWidgets(2));
    expect(t.takeException(), isNull);
    for (final c in all) {
      c.complete();
    }
    await t.pump();
    expect(find.text('All of it is done'), findsOneWidget);
    await end(t);
  });

  testWidgets('adding books has a Stop too', (t) async {
    await show(t, const Shell());
    app.importer.state.value = const ImportState(1, 4, 'tiny.epub');
    await t.pump(const Duration(milliseconds: 600));
    expect(find.text('Adding tiny.epub'), findsOneWidget);
    expect(find.text('Book 2 of 4'), findsOneWidget);
    expect(find.text('Stop'), findsOneWidget);
    app.importer.state.value = null;
    await t.pump(const Duration(milliseconds: 600));
    await end(t);
  });

  test('a stopped import keeps what is in and leaves the rest', () async {
    Work.phone = false;
    addTearDown(() => Work.phone = null);
    final files = [for (var i = 0; i < 4; i++) (File(p.join(dir.path, '$i.txt'))..writeAsStringSync('Chapter $i\n\n${'Some words. ' * 40}')).path];
    app.importer.state.addListener(() {
      if (app.importer.state.value?.done == 1) app.importer.stop();
    });
    final r = await app.importer.add(files);
    expect((r.added.length, r.left), (2, 2));
    final next = await app.importer.add(files.sublist(3));
    expect(next.added, hasLength(1), reason: 'the next one is not stopped');
  });

  testWidgets('tells once how a download ended, with the button that helps', (t) async {
    await show(t, const Shell());
    app.packs.onEnd!(Pack.quick, true);
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Quick is ready'), findsOneWidget);
    packs.retry = true;
    app.packs.onEnd!(Pack.points, false);
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Punctuation didn\'t arrive'), findsOneWidget);
    await t.tap(find.text('Try again'));
    expect(packs.asked, [Pack.points]);
    packs.retry = false;
    app.packs.onEnd!(Pack.points, false);
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(find.text('See why'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(ListeningSettings), findsOneWidget);
    await t.pump(const Duration(seconds: 8));
    // Its own page and its own sheet show the end by themselves.
    app.packs.onEnd!(Pack.points, false);
    openPacks.add(Pack.ears.id);
    app.packs.onEnd!(Pack.ears, true);
    openPacks.clear();
    await t.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('arrive'), findsNothing);
    expect(find.textContaining('is ready'), findsNothing);
    await end(t);
  });

  testWidgets('asks for notifications at the first download, and never again', (t) async {
    final asked = <String>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('all4one/live'), (c) async {
      asked.add(c.method);
      return true;
    });
    Live.phone = true;
    await getPack(Pack.points);
    await getPack(Pack.ears);
    expect(asked, ['ask']);
    expect(packs.asked, [Pack.points, Pack.ears]);
  });

  testWidgets('a transcription that waits for its download shows in the player, and closing the sheet forgets nothing', (t) async {
    final book = audiobook();
    await show(t, Builder(builder: (context) => Center(child: TextButton(onPressed: () => startTranscribing(context, book), child: const Text('go')))));
    await t.tap(find.text('go'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.tap(find.text('Download 136 MB'));
    packs.at(Pack.ears, const PackState(PackStep.downloading, .5));
    await t.pump();
    await t.tap(find.text('Close'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(app.matcher.wishes(book), isTrue);
    expect(runningFor(book)?.what, 'Getting word matching');
    expect(runningFor(book)?.how, '53.5 MB of 107.0 MB');
    runningFor(book)!.stop();
    expect(packs.stopped, [Pack.ears]);
    packs.at(Pack.ears, null);
    expect(app.matcher.wishes(book), isFalse, reason: 'Stop means that it is not wanted any more');
    await end(t);
  });

  for (final (size, text) in const [(Size(390, 844), 1.0), (Size(360, 640), 1.0), (Size(360, 640), 1.6)]) {
    for (final (name, colours) in [('dark', A4Colors.night), ('light', A4Colors.day), ('black', A4Colors.black)]) {
      testWidgets('nothing is cut in Read along at ${size.width.round()} with text $text, $name', (t) async {
        final book = audiobook();
        app.settings.set('buddyOn', false);
        app.lib.store.setWords('a', 0, 'heard', [for (var i = 0; i < 60; i++) ...['word$i', i * 900, i * 900 + 500]]);
        await show(t, const Material(child: PlayerScreen(along: true)), size: size, text: text, colours: colours);
        await t.pump(const Duration(milliseconds: 300));
        final said = find.text('Written from the audio, may have mistakes');
        expect(said, findsOneWidget);
        expect((t.renderObject(find.descendant(of: said, matching: find.byType(RichText))) as RenderParagraph).didExceedMaxLines, isFalse);
        expect(find.text('Add punctuation').hitTestable(), findsOneWidget);
        book.extra['hear'] = true;
        app.lib.store.putItem(book);
        packs.at(Pack.points, const PackState(PackStep.waiting, .5, hold: Hold.signIn));
        await t.pump();
        expect(find.text('Getting punctuation'), findsOneWidget);
        expect(find.textContaining('may want you to sign in'), findsOneWidget);
        expect(find.text('Stop').hitTestable(), findsOneWidget);
        expect(t.takeException(), isNull);
        await end(t);
      });
    }
  }

  /// Lets files be read, which takes real time.
  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 5; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
      await t.pump(const Duration(milliseconds: 300));
    }
  }

  testWidgets('a removal says what it really frees, and what stays', (t) async {
    final to = Directory(packs.dir(Pack.points))..createSync(recursive: true);
    for (final f in [...Pack.points.files, 'done']) {
      File(p.join(to.path, f)).writeAsBytesSync(List.filled(1 << 20, 1));
    }
    await show(t, const Material(child: ListeningSettings()), size: const Size(700, 4000));
    await t.tap(find.bySemanticsLabel('Remove punctuation'));
    await settle(t);
    expect(find.text('Remove punctuation?'), findsOneWidget);
    expect(find.text('This frees 3.0 MB. Text that has its capitals and full stops keeps them. You can download it again.'), findsOneWidget);
    await end(t);
  });

  testWidgets('cached narration has a button to clear it, and says when that is done', (t) async {
    final clip = File(p.join(dir.path, 'speech', 'x', 'a.flac'))
      ..createSync(recursive: true)
      ..writeAsBytesSync(List.filled(3 << 20, 1));
    await show(t, const Material(child: StorageSettings()));
    await settle(t);
    await t.tap(find.text('Clear'));
    await settle(t);
    await t.tap(find.text('Clear').last);
    await settle(t);
    expect(clip.existsSync(), isFalse);
    expect(find.text('Cached narration is cleared'), findsOneWidget);
    await settle(t);
    expect(find.text('Clear'), findsNothing);
    expect(t.takeException(), isNull);
    await end(t);
  });

  testWidgets('a short note stays above the strip', (t) async {
    await show(t, const Shell());
    final over = Completer<void>();
    unawaited(Work.run('Getting punctuation', (_) => over.future, about: Pack.points));
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    await t.pump();
    await t.pump();
    showNote('Hello');
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(t.getBottomLeft(find.text('Hello')).dy, lessThan(t.getTopLeft(find.byType(WorkStrip)).dy));
    over.complete();
    await end(t);
  });
}

class _Packs extends PackStore {
  _Packs(super.root) : super(free: _lots);
  static int _lots(String _) => 1 << 40;
  final asked = <Pack>[], stopped = <Pack>[], now = <String, PackState>{};
  bool retry = true;
  void at(Pack k, PackState? s) {
    s == null ? now.remove(k.id) : now[k.id] = s;
    notifyListeners();
  }

  @override
  bool worthRetry(Pack k) => retry;
  @override
  PackState? progress(Pack k) => now[k.id];
  @override
  void cancel(Pack k) => stopped.add(k);
  @override
  Future<bool> download(Pack k) async {
    asked.add(k);
    return false;
  }

  @override
  Future<void> look(Pack k) async {}
}

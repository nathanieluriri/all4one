import 'dart:convert';
import 'dart:io';

import 'package:all4one/motion/art.dart';
import 'package:all4one/motion/controls.dart';
import 'package:all4one/motion/kit.dart';
import 'package:all4one/motion/pixel/hoard.dart';
import 'package:all4one/motion/pixel/paint_b.dart';
import 'package:all4one/motion/pixel/raven.dart';
import 'package:all4one/motion/pixel/sage.dart';
import 'package:all4one/ui/app.dart';
import 'package:all4one/ui/widgets.dart' hide MenuItem, Look;
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Hoard, sage and raven of the Pixel family.
void main() {
  late Directory dir;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('a4pixelB');
    app = App.open(dir.path);
  });
  tearDown(() {
    app.store.close();
    dir.deleteSync(recursive: true);
  });

  // How wide the words are decides how high these are, so they need their real letters.
  Future<void> letters(WidgetTester t) => t.runAsync(() async {
        for (final f in jsonDecode(await rootBundle.loadString('FontManifest.json')) as List<dynamic>) {
          final load = FontLoader(f['family'] as String);
          for (final a in f['fonts'] as List<dynamic>) {
            load.addFont(rootBundle.load(a['asset'] as String));
          }
          await load.load();
        }
      });

  final paper = GlobalKey();
  Widget frame(Widget child, {bool less = false, double text = 1, A4Colors colors = A4Colors.night}) => A4Theme(
        colors: colors,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          navigatorKey: app.navigator,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: less, textScaler: TextScaler.linear(text)),
            child: MotionScope(settings: app.settings, child: FxOverlay(child: NoteLayer(child: child!))),
          ),
          home: Material(child: Center(child: RepaintBoundary(key: paper, child: child))),
        ),
      );

  Future<void> rest(WidgetTester t) async {
    for (var i = 0; i < 1600 && (stage.running || i == 0); i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(stage.running, isFalse);
    expect(stage.pieces, 0);
    expect(SchedulerBinding.instance.transientCallbackCount, 0);
  }

  Future<void> run(WidgetTester t, double seconds) async {
    for (var i = 0; i < seconds * 1000 / 16; i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
  }

  void phone(WidgetTester t, {double wide = 360}) {
    t.view
      ..physicalSize = Size(wide, 700)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  Future<Uint8List> picture(WidgetTester t) async {
    final image = (paper.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImageSync();
    return (await t.runAsync(() => image.toByteData()))!.buffer.asUint8List();
  }

  int apart(Uint8List a, Uint8List b) {
    var n = 0;
    for (var i = 0; i < a.length; i += 4) {
      if (a[i] != b[i] || a[i + 1] != b[i + 1] || a[i + 2] != b[i + 2]) n++;
    }
    return n;
  }

  Finder drawn(Type control) => find.descendant(of: find.byType(control), matching: find.byType(CustomPaint)).first;

  test('each place gives them what they take', () {
    for (final (name, place) in const [('hoard', Place.delete), ('sage', Place.matching), ('raven', Place.sendOff)]) {
      final c = controls['pixel.$name']!;
      expect(c.places, [place]);
      expect(c.takes(place.data), isTrue);
      expect(const MotionLook().at(place), c);
    }
  });

  testWidgets('long words find their lines', (t) async {
    await letters(t);
    expect(wrapped('', 11, 80), isEmpty);
    expect(wrapped('Sync', 11, 80), ['Sync']);
    for (final (text, most) in const [('Gedrückt halten, um zwölf Bücher zu löschen', 3), ('Donaudampfschifffahrtsgesellschaft', 2), ('Di mú láti pa ìwé méjìlá rẹ́ báyìí', 2), ('長押しで十二冊を削除します', 2)]) {
      final lines = wrapped(text, 11, 70, most: most);
      expect(lines.length, lessThanOrEqualTo(most));
      for (final l in lines) {
        expect(wordWidth(l, 11), lessThanOrEqualTo(70), reason: l);
      }
    }
    expect(wrapped('one two three four five six seven', 11, 60, most: 2).last, endsWith('…'));
  });

  group('hoard', () {
    const books = ['Moby Dick', 'Dracula', 'Emma', 'Ulysses', 'Middlemarch', 'The Time Machine', 'Walden'];
    HoldData burn(VoidCallback? done, {double seconds = 1, Work work = Work.idle, List<String> items = books, String label = 'Hold to delete'}) => HoldData(label, done, seconds: seconds, items: items, done: 'Deleted', work: work);
    Offset button(WidgetTester t) => t.getBottomLeft(drawn(PixelHoard)) + const Offset(150, -45);

    testWidgets('deletes in the frame in which the hold is over, and only then', (t) async {
      phone(t);
      var gone = 0;
      await t.pumpWidget(frame(PixelHoard(burn(() => gone++))));
      final g = await t.startGesture(button(t));
      await run(t, .95);
      expect(gone, 0);
      await run(t, .2);
      expect(gone, 1);
      await run(t, 1.5);
      expect(gone, 1);
      await g.up();
      await rest(t);
      expect(gone, 1);
    });

    testWidgets('let go early, nothing is lost and the paper is whole again', (t) async {
      phone(t);
      var gone = 0;
      await t.pumpWidget(frame(PixelHoard(burn(() => gone++))));
      await t.runAsync(ArtBook.settled);
      await rest(t);
      final before = await picture(t);
      final g = await t.startGesture(button(t));
      await run(t, .8);
      final burning = await picture(t);
      expect(apart(before, burning), greaterThan(before.length ~/ 4 ~/ 8));
      await g.up();
      await rest(t);
      expect(gone, 0);
      expect(apart(before, await picture(t)), 0);
      await t.tapAt(button(t));
      await rest(t);
      expect(gone, 0);
    });

    testWidgets('ten holds are ten answers, and a tap on burned paper brings nothing back', (t) async {
      phone(t);
      var gone = 0;
      await t.pumpWidget(frame(PixelHoard(burn(() => gone++, seconds: .2))));
      for (var i = 1; i <= 10; i++) {
        final g = await t.startGesture(button(t));
        await run(t, .28);
        expect(gone, i);
        await g.up();
        await t.pump(const Duration(milliseconds: 16));
      }
      await t.runAsync(ArtBook.settled);
      await rest(t);
      final burned = await picture(t);
      await t.tapAt(button(t));
      await rest(t);
      expect(gone, 10);
      expect(apart(burned, await picture(t)), 0);
    });

    testWidgets('keys hold it, and a screen reader starts and stops it', (t) async {
      phone(t);
      final handle = t.ensureSemantics();
      var gone = 0;
      await t.pumpWidget(frame(PixelHoard(burn(() => gone++))));
      final node = find.bySemanticsLabel('Hold to delete');
      expect(t.getSemantics(node), isSemantics(label: 'Hold to delete', isButton: true, isEnabled: true, isFocusable: true, hasTapAction: true, hasLongPressAction: true));
      expect(find.bySemanticsLabel(books.join(', ')), findsOneWidget);
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.sendKeyDownEvent(LogicalKeyboardKey.space);
      await run(t, .5);
      await t.sendKeyUpEvent(LogicalKeyboardKey.space);
      await run(t, 1);
      expect(gone, 0);
      await t.sendKeyDownEvent(LogicalKeyboardKey.enter);
      await run(t, 1.1);
      await t.sendKeyUpEvent(LogicalKeyboardKey.enter);
      expect(gone, 1);
      await run(t, .6);
      expect(find.bySemanticsLabel('Deleted'), findsOneWidget);
      final id = t.getSemantics(find.bySemanticsLabel('Deleted')).id, owner = t.getSemantics(find.bySemanticsLabel('Deleted')).owner!;
      // Twice as slow, because it goes on alone.
      owner.performAction(id, SemanticsAction.tap);
      await run(t, 1);
      owner.performAction(t.getSemantics(node).id, SemanticsAction.tap);
      await run(t, 2);
      expect(gone, 1);
      owner.performAction(id, SemanticsAction.tap);
      await run(t, 2.2);
      expect(gone, 2);
      await rest(t);
      handle.dispose();
    });

    testWidgets('with less motion it still has to be held, and nothing flies', (t) async {
      phone(t);
      var gone = 0;
      await t.pumpWidget(frame(PixelHoard(burn(() => gone++)), less: true));
      final g = await t.startGesture(button(t));
      await run(t, .9);
      expect(gone, 0);
      await run(t, .2);
      expect(gone, 1);
      expect(stage.pieces, 0);
      await g.up();
      await t.pump(const Duration(milliseconds: 16));
      await t.pump(const Duration(milliseconds: 16));
      expect(stage.running, isFalse);
    });

    testWidgets('waits for the work, gives the paper back when it fails, and takes a new list', (t) async {
      phone(t);
      final handle = t.ensureSemantics();
      var work = Work.idle;
      var items = books;
      late StateSetter set;
      await t.pumpWidget(frame(StatefulBuilder(builder: (context, s) {
        set = s;
        return PixelHoard(burn(() => s(() => work = Work.writing), seconds: 0, work: work, items: items));
      })));
      await t.runAsync(ArtBook.settled);
      await rest(t);
      final before = await picture(t);
      await t.tapAt(button(t));
      expect(work, Work.writing);
      await run(t, 1);
      expect(find.bySemanticsLabel('Deleted'), findsNothing);
      set(() => work = Work.failed);
      await rest(t);
      expect(apart(before, await picture(t)), 0);
      set(() => work = Work.idle);
      await t.pump();
      await t.tapAt(button(t));
      set(() => work = Work.done);
      await run(t, 1);
      expect(find.bySemanticsLabel('Deleted'), findsOneWidget);
      set(() => items = ['Walden']);
      await t.pump();
      expect(find.bySemanticsLabel('Hold to delete'), findsOneWidget);
      await rest(t);
      handle.dispose();
    });

    testWidgets('fits long words, large text, no list, no use, and keeps its box', (t) async {
      for (final wide in const [230.0, 360.0, 900.0]) {
        phone(t, wide: wide);
        for (final text in const [1.0, 1.6]) {
          for (final items in [books, const <String>[], const ['Die unendliche Geschichte und noch viel mehr, dritter Band']]) {
            await t.pumpWidget(frame(PixelHoard(burn(() {}, items: items, label: 'Gedrückt halten, um siebenundzwanzig Bücher zu löschen')), text: text, colors: A4Colors.day));
            final box = t.getRect(drawn(PixelHoard));
            expect(box.width, lessThanOrEqualTo(wide));
            final g = await t.startGesture(button(t));
            await run(t, .4);
            expect(t.getRect(drawn(PixelHoard)), box);
            await g.up();
            await rest(t);
            expect(t.takeException(), isNull);
          }
        }
      }
      await t.pumpWidget(frame(PixelHoard(burn(null))));
      await t.tapAt(button(t));
      await rest(t);
    });
  });

  group('sage', () {
    testWidgets('does what is done, says it, and sits still when no more news come', (t) async {
      phone(t);
      await letters(t);
      final handle = t.ensureSemantics();
      var data = const WorkData(Work.idle, 'Ready');
      late StateSetter set;
      await t.pumpWidget(frame(StatefulBuilder(builder: (context, s) {
        set = s;
        return PixelSage(data);
      })));
      await t.runAsync(ArtBook.settled);
      await rest(t);
      final box = t.getSize(find.byType(PixelSage)), seen = [await picture(t)];
      for (final w in Work.values.skip(1)) {
        for (final part in [null, if (w == Work.thinking || w == Work.writing) .41]) {
          set(() => data = WorkData(w, 'Now ${w.name}', part: part));
          await t.pump();
          expect(t.getSemantics(find.bySemanticsLabel('Now ${w.name}')).value, part == null ? '' : '41%', reason: w.name);
          await t.pump(const Duration(milliseconds: 16));
          expect(stage.running, isTrue);
          await rest(t);
          final now = await picture(t);
          for (final old in seen) {
            expect(apart(old, now), greaterThan(400), reason: w.name);
          }
          seen.add(now);
          expect(t.getSize(find.byType(PixelSage)), box);
        }
      }
      handle.dispose();
    });

    testWidgets('goes on while there is news', (t) async {
      phone(t);
      var part = 0.0;
      late StateSetter set;
      await t.pumpWidget(frame(StatefulBuilder(builder: (context, s) {
        set = s;
        return PixelSage(WorkData(Work.writing, 'Writing', part: part));
      })));
      for (var i = 0; i < 5; i++) {
        await run(t, 6);
        expect(stage.running, isTrue);
        set(() => part += .1);
      }
      await rest(t);
    });

    testWidgets('can be pressed when it asks, ten times', (t) async {
      phone(t);
      final handle = t.ensureSemantics();
      var n = 0;
      await t.pumpWidget(frame(PixelSage(WorkData(Work.asking, 'Which book?', onTap: () => n++))));
      expect(t.getSize(find.byType(Touch)).height, greaterThanOrEqualTo(44));
      for (var i = 1; i <= 10; i++) {
        await t.tap(find.byType(PixelSage));
        expect(n, i);
        await t.pump(const Duration(milliseconds: 30));
      }
      expect(t.getSemantics(find.bySemanticsLabel('Which book?')), isSemantics(isButton: true, hasTapAction: true));
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(n, 11);
      await rest(t);
      handle.dispose();
    });

    testWidgets('with less motion each scene stands there at once', (t) async {
      phone(t);
      for (final w in Work.values) {
        await t.pumpWidget(frame(PixelSage(WorkData(w, 'Now', part: .5)), less: true));
        await t.pump(const Duration(milliseconds: 16));
        await t.pump(const Duration(milliseconds: 16));
        expect(stage.running, isFalse, reason: w.name);
        expect(stage.pieces, 0);
      }
    });

    testWidgets('fits long words, large text and little room', (t) async {
      for (final wide in const [240.0, 360.0, 900.0]) {
        phone(t, wide: wide);
        for (final text in const [1.0, 1.6]) {
          await t.pumpWidget(frame(PixelSage(const WorkData(Work.reading, 'Die Wörter des siebzehnten Kapitels werden mit dem Buch abgeglichen', part: .999)), text: text, colors: A4Colors.day));
          await t.pump(const Duration(milliseconds: 16));
          expect(t.takeException(), isNull);
          expect(t.getSize(drawn(PixelSage)).width, lessThanOrEqualTo(wide));
        }
      }
      await rest(t);
    });
  });

  group('raven', () {
    Widget send(VoidCallback? go, {Work work = Work.idle, String label = 'Sync now'}) => PixelRaven(HoldData(label, go, seconds: 0, done: 'Synced', work: work, role: FxRole.read));

    testWidgets('sends in the frame of the tap, ten times in a row', (t) async {
      phone(t);
      final handle = t.ensureSemantics();
      var n = 0;
      await t.pumpWidget(frame(send(() => n++)));
      final box = t.getRect(find.byType(Touch));
      for (var i = 1; i <= 10; i++) {
        await t.tap(find.byType(PixelRaven));
        expect(n, i);
        await t.pump(const Duration(milliseconds: 60));
        expect(t.getRect(find.byType(Touch)), box);
      }
      await run(t, 2.8);
      expect(t.getSemantics(find.byType(Touch)), isSemantics(label: 'Synced', isLiveRegion: true));
      // Then he flies home, and all is as it was.
      await rest(t);
      expect(t.getSemantics(find.byType(Touch)), isSemantics(label: 'Sync now', isButton: true, hasTapAction: true, isLiveRegion: false));
      expect(n, 10);
      handle.dispose();
    });

    testWidgets('follows the real work: he waits, arrives, or brings the letter back', (t) async {
      phone(t);
      await letters(t);
      final handle = t.ensureSemantics();
      var work = Work.idle;
      late StateSetter set;
      await t.pumpWidget(frame(StatefulBuilder(builder: (context, s) {
        set = s;
        return send(() => s(() => work = Work.writing), work: work);
      })));
      await t.runAsync(ArtBook.settled);
      await rest(t);
      final home = await picture(t);
      await t.tap(find.byType(PixelRaven));
      expect(work, Work.writing);
      await run(t, 8);
      expect(find.bySemanticsLabel('Synced'), findsNothing);
      set(() => work = Work.failed);
      await rest(t);
      expect(find.bySemanticsLabel('Sync now'), findsOneWidget);
      // On the branch again, with a mark over him.
      expect(apart(home, await picture(t)), inInclusiveRange(60, 4000));
      await t.tap(find.byType(PixelRaven));
      await run(t, 1);
      set(() => work = Work.done);
      await run(t, 2.4);
      expect(find.bySemanticsLabel('Synced'), findsOneWidget);
      await rest(t);
      expect(find.bySemanticsLabel('Synced'), findsOneWidget);
      set(() => work = Work.idle);
      await t.pump();
      await rest(t);
      expect(apart(home, await picture(t)), 0);
      handle.dispose();
    });

    testWidgets('works by keyboard, and with less motion says at once that it is sent', (t) async {
      phone(t);
      var n = 0;
      await t.pumpWidget(frame(send(() => n++)));
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(n, 1);
      await rest(t);
      final handle = t.ensureSemantics();
      await t.pumpWidget(frame(send(() => n++), less: true));
      await t.tap(find.byType(PixelRaven));
      expect(n, 2);
      await t.pump();
      await t.pump(const Duration(milliseconds: 16));
      expect(find.bySemanticsLabel('Synced'), findsOneWidget);
      expect(stage.pieces, 0);
      expect(stage.running, isFalse);
      handle.dispose();
    });

    testWidgets('fits long words, large text and little room, and can be off', (t) async {
      for (final wide in const [240.0, 360.0, 900.0]) {
        phone(t, wide: wide);
        for (final text in const [1.0, 1.6]) {
          await t.pumpWidget(frame(send(() {}, label: 'Alle Notizen dieses Buches jetzt exportieren'), text: text, colors: A4Colors.day));
          final s = t.getSize(find.byType(Touch));
          expect(s.width, lessThanOrEqualTo(wide));
          expect(s.height, greaterThanOrEqualTo(44));
          await t.tap(find.byType(PixelRaven));
          await rest(t);
          expect(t.takeException(), isNull);
        }
      }
      await t.pumpWidget(frame(send(null)));
      await t.tap(find.byType(PixelRaven));
      await rest(t);
    });
  });
}
